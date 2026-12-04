"""Координатный расчёт многослойной сети для части 8."""

import argparse
import csv
import json
from pathlib import Path

import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import maximum_flow
from scipy.spatial import cKDTree
from scipy.spatial.distance import cdist


ROOT = Path(__file__).resolve().parents[1]
LAYERS = ("LTE B8", "LTE B7", "NR n41")
CLASSES = ("Плотная", "Городская", "Пригородная", "Открытая")
KB_PER_MB = 1000


def load_grid(path, traffic):
    grid = np.genfromtxt(path, delimiter=",", names=True)
    cell_class = grid["cls"].astype(int) - 1
    area = grid["area_km2"]
    floor_area = area * grid["far"]
    class_population = np.rint(
        traffic["population"] * np.bincount(cell_class, floor_area, minlength=4)
        / floor_area.sum()
    )
    class_population[class_population.argmax()] += (
        traffic["population"] - class_population.sum()
    )
    population = np.zeros(len(grid))
    for k in range(4):
        in_class = cell_class == k
        if floor_area[in_class].sum():
            population[in_class] = (
                floor_area[in_class] * class_population[k] / floor_area[in_class].sum()
            )
    lat, lon = grid["lat"], grid["lon"]
    x = (lon - lon.mean()) * 111320 * np.cos(np.deg2rad(lat.mean()))
    y = (lat - lat.mean()) * 111320
    distance = cdist(np.column_stack((x, y)), np.column_stack((x, y)))
    xy = np.column_stack((x, y))
    return lat, lon, cell_class, area, population, distance, xy


def receiver_samples(xy, cell_class):
    # Центр и четыре внутренние точки квадрата 500 x 500 м.
    offsets = np.array(((0, 0), (-180, -180), (-180, 180),
                        (180, -180), (180, 180)))
    return (np.repeat(xy, len(offsets), axis=0) +
            np.tile(offsets, (len(xy), 1)),
            np.repeat(cell_class, len(offsets)))


def sample_reach(xy, samples, sample_class, radii):
    # Разреженная матрица: кандидат БС -> контрольная точка.
    tree = cKDTree(xy)
    rows, cols = [], []
    for k in range(len(CLASSES)):
        points = np.flatnonzero(sample_class == k)
        neighbors = tree.query_ball_point(samples[points], float(radii[k]))
        for point, sites in zip(points, neighbors):
            rows.extend(sites)
            cols.extend([int(point)] * len(sites))
    return csr_matrix((np.ones(len(rows), dtype=bool), (rows, cols)),
                      shape=(len(xy), len(samples)))


def offered_traffic(population, traffic, years):
    active = population * traffic["operator_subscribers"] / traffic["country_population"]
    per_user = (traffic["monthly_gb"] * (1 + traffic["growth"]) ** years
                * 8e9 * traffic["busy_share"] * traffic["dl_share"]
                / (traffic["days"] * 3600))
    return np.rint(active * per_user / KB_PER_MB).astype(np.int64)


def place_b8(reach, radii, cell_class, area, population):
    # Покрываем не только центры квадратов, но и внутренние контрольные точки.
    area_by_class = np.bincount(cell_class, area, minlength=4)
    site_area = 9 * np.sqrt(3) / 8 * radii ** 2 / 1e6
    quotas = np.ceil(area_by_class / site_area).astype(int)
    weights = area / area.sum()
    if population.sum():
        weights = weights + population / population.sum()
    weights = np.repeat(weights / 5, 5)
    covered = np.zeros(reach.shape[1], dtype=bool)
    installed = np.zeros(len(area), dtype=bool)

    def add_site(eligible):
        score = reach @ (weights * ~covered)
        score = np.where(eligible & ~installed, score, -1.0)
        i = int(np.argmax(score))
        if score[i] <= 0:
            return False
        installed[i] = True
        covered[reach.indices[reach.indptr[i]:reach.indptr[i+1]]] = True
        return True

    for k, count in enumerate(quotas):
        eligible = cell_class == k
        for _ in range(min(count, int(eligible.sum()))):
            if not add_site(eligible):
                break

    initial_count = int(installed.sum())
    covered_by_cell = covered.reshape(-1, 5).mean(axis=1)
    initial_area_pct = float(100 * np.dot(area, covered_by_cell) / area.sum())
    initial_population_pct = float(
        100 * np.dot(population, covered_by_cell) / population.sum()
    ) if population.sum() else 0.0

    while not covered.all():
        if not add_site(np.ones(len(area), dtype=bool)):
            raise ValueError("Есть контрольные точки, недостижимые ни с одной площадки.")
    return installed, initial_count, initial_area_pct, initial_population_pct

def serve_demand(installed, coverage, capacity, demand):
    # Максимальный поток: площадка слоя → достижимая ячейка → спрос.
    layer, site = np.nonzero(installed)
    n_installations = len(layer)
    n_cells = len(demand)
    first_cell = 1 + n_installations
    sink = first_cell + n_cells
    antenna_node = 1 + np.arange(n_installations)
    cell_node = first_cell + np.arange(n_cells)
    can_serve = coverage[layer, site] & (demand > 0)
    source_installation, destination_cell = np.nonzero(can_serve)
    row = np.r_[np.zeros(n_installations, dtype=int),
                antenna_node[source_installation], cell_node]
    col = np.r_[antenna_node, cell_node[destination_cell],
                np.full(n_cells, sink, dtype=int)]
    value = np.r_[capacity[layer],
                  np.minimum(capacity[layer[source_installation]], demand[destination_cell]),
                  demand]
    graph = csr_matrix((value, (row, col)), shape=(sink + 1, sink + 1))
    result = maximum_flow(graph, 0, sink)
    served = result.flow[cell_node, sink].toarray().ravel()
    assert served.sum() == result.flow_value
    return served


def add_capacity(installed, coverage, capacity, demand):
    original = installed
    installed = installed.copy()
    b7_reach = csr_matrix(coverage[1])
    n41_reach = csr_matrix(coverage[2])
    served = serve_demand(installed, coverage, capacity, demand)

    # B7 добавляем на существующих B8, только если растёт обслуженный трафик.
    rejected_b7 = np.zeros(installed.shape[1], dtype=bool)
    while True:
        remaining = b7_reach @ (demand - served)
        eligible = (installed[0] & ~installed[1] & ~rejected_b7
                    & (remaining <= capacity[1]))
        score = np.where(eligible, np.minimum(remaining, capacity[1]), 0)
        if not score.any():
            break
        index = int(np.argmax(score))
        installed[1, index] = True
        next_served = serve_demand(installed, coverage, capacity, demand)
        if next_served.sum() <= served.sum():
            installed[1, index] = False
            rejected_b7[index] = True
        else:
            served = next_served

    # n41: сперва действующие площадки; не оставляем бесполезные установки.
    rejected_n41 = np.zeros(installed.shape[1], dtype=bool)
    while np.any(served < demand):
        score = np.minimum(n41_reach @ (demand - served), capacity[2])
        score[installed[2] | rejected_n41] = 0
        existing = score * installed.any(axis=0)
        if existing.any():
            score = existing
        if not score.any():
            break
        index = int(np.argmax(score))
        installed[2, index] = True
        next_served = serve_demand(installed, coverage, capacity, demand)
        if next_served.sum() <= served.sum():
            installed[2, index] = False
            rejected_n41[index] = True
        else:
            served = next_served

    # Убираем новые установки, если спрос остаётся обслуженным без них.
    # Сначала проверяем n41 на отдельных площадках, затем совмещённые.
    if np.array_equal(served, demand):
        separate_n41 = ~installed[:2].any(axis=0) & installed[2] & ~original[2]
        shared_n41 = installed[2] & ~original[2] & ~separate_n41
        new_b7 = installed[1] & ~original[1]
        for layer, sites in ((2, separate_n41), (2, shared_n41), (1, new_b7)):
            for site in np.flatnonzero(sites)[::-1]:
                installed[layer, site] = False
                if not np.array_equal(serve_demand(installed, coverage, capacity, demand),
                                      demand):
                    installed[layer, site] = True
    return installed, served


def summarize(installed, coverage, capacity, nominal, demand, served, area,
              population, cell_class, xy, samples, sample_class, radii):
    physical = installed.any(axis=0)
    reached = np.array([coverage[j, mask].any(axis=0)
                        for j, mask in enumerate(installed)])
    layer_counts = installed.sum(axis=1)
    by_layer = []
    for j, layer in enumerate(LAYERS):
        if installed[j].any():
            distances, _ = cKDTree(xy[installed[j]]).query(samples)
            sample_covered = distances <= radii[j, sample_class]
        else:
            sample_covered = np.zeros(len(samples), dtype=bool)
        fraction = sample_covered.reshape(-1, 5).mean(axis=1)
        sampled_area_pct = float(100 * np.dot(area, fraction) / area.sum())
        sampled_population_pct = (
            float(100 * np.dot(population, fraction) / population.sum())
            if population.sum() else 0.0
        )
        by_layer.append({
            "layer": layer,
            "sampled_area_pct": sampled_area_pct,
            "sampled_population_pct": sampled_population_pct, "installations": int(layer_counts[j]),
            "sectors": int(3 * layer_counts[j]),
            "area_km2": float(area[reached[j]].sum()),
            "area_pct": float(100 * area[reached[j]].sum() / area.sum()),
            "population_pct": float(100 * population[reached[j]].sum() / population.sum()),
            "nominal_mbps": float(layer_counts[j] * nominal[j]),
        })
    by_class = []
    for k, name in enumerate(CLASSES):
        mask = cell_class == k
        by_class.append({
            "class": name, "physical_sites": int(physical[mask].sum()),
            "installations": installed[:, mask].sum(axis=1).tolist(),
            "demand_mbps": float(demand[mask].sum() / KB_PER_MB),
            "served_mbps": float(served[mask].sum() / KB_PER_MB),
        })
    return {
        "physical_sites": int(physical.sum()), "installations": int(layer_counts.sum()),
        "sectors": int(3 * layer_counts.sum()), "by_layer": by_layer, "by_class": by_class,
        "nominal_mbps": float(layer_counts @ nominal),
        "usable_mbps": float(layer_counts @ capacity / KB_PER_MB),
        "demand_mbps": float(demand.sum() / KB_PER_MB),
        "served_mbps": float(served.sum() / KB_PER_MB),
    }


def calculate(inputs, grid_path):
    traffic = inputs["traffic"]
    lat, lon, cell_class, area, population, distance, xy = load_grid(grid_path, traffic)
    samples, sample_class = receiver_samples(xy, cell_class)
    nominal = np.array(inputs["site_capacity_mbps"])
    capacity = np.floor(nominal * traffic["utilization"] * KB_PER_MB).astype(np.int64)
    demand = offered_traffic(population, traffic, 0)
    demand5 = offered_traffic(population, traffic, 5)
    sensitivity = []
    for scenario in inputs["scenarios"]:
        radii = np.array(scenario["radius_m"])
        coverage = distance <= radii[:, None, cell_class]
        reach = sample_reach(xy, samples, sample_class, radii[0])
        base, initial_b8, initial_area, initial_population = place_b8(
            reach, radii[0], cell_class, area, population
        )
        installed = np.zeros((len(LAYERS), len(area)), dtype=bool)
        installed[0] = base
        plan, served = add_capacity(installed, coverage, capacity, demand)
        current = summarize(plan, coverage, capacity, nominal, demand, served,
                            area, population, cell_class, xy, samples, sample_class, radii)
        sensitivity.append({
            "case": scenario["name"], "physical_sites": current["physical_sites"],
            "b8_sites": int(base.sum()), "installations": current["installations"],
            "served_mbps": current["served_mbps"], "radius_m": radii.tolist(),
        })
        if scenario["name"] == "base":
            base_plan = plan
            future, served5 = add_capacity(plan, coverage, capacity, demand5)
            assert np.all(future | ~plan), "Установки базового года должны сохраниться."
            summary = {
                "grid_area_km2": float(area.sum()), "grid_cells": len(area),
                "sample_points": len(samples),
                "initial_b8_sites": initial_b8, "initial_b8_area_pct": initial_area,
                "initial_b8_population_pct": initial_population,
                "site_capacity_mbps": nominal.tolist(),
                "2026": current,
                "2031": summarize(future, coverage, capacity, nominal, demand5, served5,
                                  area, population, cell_class, xy, samples, sample_class, radii),
            }
    summary["sensitivity"] = sensitivity
    sites = []
    for i in np.flatnonzero(future.any(axis=0)):
        sites.append([i + 1, lat[i], lon[i], CLASSES[cell_class[i]],
                      *base_plan[:, i].astype(int), *future[:, i].astype(int)])
    return summary, sites


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--grid", type=Path, default=ROOT / "pokhara_grid.csv")
    parser.add_argument("--inputs", type=Path, default=ROOT / "part8" / "radio_inputs.json")
    parser.add_argument("--output", type=Path, default=ROOT / "part8" / "results")
    args = parser.parse_args()
    inputs = json.loads(args.inputs.read_text(encoding="utf-8"))
    summary, sites = calculate(inputs, args.grid)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    with (args.output / "sites.csv").open("w", newline="", encoding="utf-8") as file:
        writer = csv.writer(file, lineterminator="\n")
        writer.writerow(["cell", "lat", "lon", "class", "b8_2026", "b7_2026", "n41_2026",
                         "b8_2031", "b7_2031", "n41_2031"])
        writer.writerows(sites)
    for year in ("2026", "2031"):
        result = summary[year]
        print(f'{year}: {result["physical_sites"]} площадок, '
              f'{result["served_mbps"]:.2f} из {result["demand_mbps"]:.2f} Мбит/с в ЧНН')


if __name__ == "__main__":
    main()
