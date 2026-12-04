"""Фигуры части 8 в формате Draw.io и SVG для экспорта в PNG."""

import argparse
import base64
import csv
import json
import math
from pathlib import Path
from urllib.parse import quote
from xml.etree import ElementTree as ET
import zlib


ROOT = Path(__file__).resolve().parents[1]
FONT = "Times New Roman"
DARK = "#20292d"
COLORS = ("#526778", "#b56120", "#007d70")
FILL = ("#bdb4d5", "#d9c7aa", "#dce4d1", "#ebeeec")


def element(node, tag, **attrs):
    return ET.SubElement(node, tag, {k.replace("_", "-"): str(v) for k, v in attrs.items()})


class Drawing:
    def __init__(self, width, height):
        self.svg = ET.Element("svg", xmlns="http://www.w3.org/2000/svg",
                              width=str(width), height=str(height))
        wrapper = ET.Element("mxfile", host="app.diagrams.net")
        self.diagram = element(wrapper, "diagram", name="Часть 8")
        graph = ET.SubElement(self.diagram, "mxGraphModel", grid="0", page="1",
                              pageWidth=str(width), pageHeight=str(height))
        self.root = element(graph, "root")
        element(self.root, "mxCell", id=0)
        element(self.root, "mxCell", id=1, parent=0)
        self.wrapper = wrapper
        self.rect(0, 0, width, height, "#ffffff")

    def cell(self, x, y, w, h, style, value=""):
        cell = element(self.root, "mxCell", id=len(self.root), parent=1,
                       vertex=1, value=value, style=style)
        geometry = element(cell, "mxGeometry", x=x, y=y, width=w, height=h)
        geometry.set("as", "geometry")

    def rect(self, x, y, w, h, color):
        element(self.svg, "rect", x=x, y=y, width=w, height=h, fill=color)
        self.cell(x, y, w, h, f"rounded=0;fillColor={color};strokeColor=none;")

    def circle(self, x, y, radius, color):
        element(self.svg, "circle", cx=x, cy=y, r=radius, fill=color,
                stroke="#ffffff", stroke_width=0.55)
        self.cell(x-radius, y-radius, 2*radius, 2*radius,
                  f"ellipse;fillColor={color};strokeColor=#ffffff;strokeWidth=0.55;")

    def label(self, x, y, value, size=17, *, width=230, bold=False):
        text = element(self.svg, "text", x=x, y=y, font_family=FONT, font_size=size,
                       fill=DARK, font_weight="bold" if bold else "normal")
        text.text = value
        self.cell(x, y-size-1, width, size+5,
                  f"text;align=left;verticalAlign=middle;spacing=0;whiteSpace=wrap;"
                  f"fontSize={size};fontFamily={FONT};fontColor={DARK};"
                  f"fontStyle={1 if bold else 0};", value)

    def background(self, source, x, y, w, h):
        image_bytes = ET.tostring(source, encoding="utf-8")
        b64 = base64.b64encode(image_bytes).decode("ascii")
        group = element(self.svg, "g", transform=f"translate({x} {y})")
        group.extend(source)
        self.cell(x, y, w, h,
                  f"shape=image;image=data:image/svg+xml,{b64};locked=1;imageAspect=0;")

    def write(self, directory, name):
        graph = self.diagram[0]
        xml = ET.tostring(graph, encoding="unicode")
        encoded = quote(xml, safe="~!*'()").encode("ascii")
        compressor = zlib.compressobj(level=9, wbits=-15)
        compressed = compressor.compress(encoded) + compressor.flush()
        self.diagram.remove(graph)
        self.diagram.text = base64.b64encode(compressed).decode("ascii")
        ET.ElementTree(self.wrapper).write(directory / f"{name}.drawio", encoding="utf-8")
        ET.ElementTree(self.svg).write(directory / f"{name}.svg", encoding="utf-8")


def site_map(geo, sites, result, directory):
    def polygons(geometry):
        coords = geometry["coordinates"]
        return [coords] if geometry["type"] == "Polygon" else coords

    features = [(FILL[f["properties"]["cls"] - 1], poly)
                for f in geo["features"] if f["geometry"]
                for poly in polygons(f["geometry"])]
    coordinates = [pt for _, poly in features for ring in poly for pt in ring]
    lon_min, lat_min = map(min, zip(*coordinates))
    lon_max, lat_max = map(max, zip(*coordinates))
    cos_lat = math.cos(math.radians((lat_min + lat_max) / 2))
    scale = min(445 / ((lon_max - lon_min) * cos_lat), 480 / (lat_max - lat_min))

    def project(lon, lat):
        return ((lon - lon_min) * cos_lat * scale, (lat_max - lat) * scale)

    width, height = project(lon_max, lat_min)
    background = ET.Element("svg", xmlns="http://www.w3.org/2000/svg",
                            width=str(width), height=str(height))
    paths = {color: [] for color in FILL}
    for color, poly in features:
        for ring in poly:
            points = [project(*coord) for coord in ring]
            paths[color].append("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points) + "Z")
    for color, rings in paths.items():
        element(background, "path", d="".join(rings), fill=color,
                fill_rule="evenodd", stroke=color, stroke_width=0.65)

    sheet = Drawing(1000, 574)
    for year, panel in (("2026", 22), ("2031", 522)):
        sheet.label(panel, 28, f'{year} г. ({result[year]["physical_sites"]})', 22, bold=True)
        origin = panel + (445 - width) / 2
        sheet.background(background, origin, 43, width, height)
        for index, key in enumerate(("b8", "b7", "n41")):
            for site in sites:
                if site[f"{key}_{year}"] == "1":
                    x, y = project(float(site["lon"]), float(site["lat"]))
                    sheet.circle(origin+x+(-2, 0, 2)[index], 43+y, 2.85, COLORS[index])
        bar = 5000 / 111320 * scale
        sheet.rect(panel+12, 513, bar, 2, DARK)
        sheet.label(panel+12, 507, "5 км", 14)

    for index, layer in enumerate(("LTE B8", "LTE B7", "NR n41")):
        x = 278 + 150 * index
        sheet.circle(x, 547, 4.5, COLORS[index])
        sheet.label(x+13, 554, layer, 19)
    sheet.write(directory, "grafik_8_sites")


def sensitivity_chart(result, directory):
    points = {row["case"]: row["physical_sites"] for row in result["sensitivity"]}
    base = points["base"]
    groups = [
        ("Доля зданий high-loss", ("wall_low", "wall_high")),
        ("Покрытие на краю", ("coverage_low", "coverage_high")),
        ("Нагрузка соседних сот", ("load_low", "load_high")),
        ("Скорость UL", ("ul_low", "ul_high")),
        ("Класс мощности 2", ("class2",)),
        ("Меньше элементов антенны", ("antenna",)),
    ]
    groups.sort(key=lambda group: max(abs(points[k]-base) for k in group[1]), reverse=True)
    maximum = max(abs(value-base) for value in points.values())
    step = max(10, math.ceil(maximum/40) * 10)
    limit = math.ceil(maximum/step) * step
    axis, span = 616, 275
    sheet = Drawing(948, 415)
    for tick in range(-limit, limit+1, step):
        x = axis + span * tick / limit
        sheet.rect(x, 49, 1, 287, DARK if tick == 0 else "#d7dede")
        sheet.label(x-12, 360, f"{tick:+d}" if tick else "0", 15)
    for i, (name, keys) in enumerate(groups):
        y = 62 + i * 46
        sheet.label(16, y+14, name, 19, width=320)
        for j, key in enumerate(keys):
            change = points[key] - base
            x = axis + span * change / limit
            top = y + 13*j
            if change:
                sheet.rect(min(axis,x), top, abs(x-axis), 10,
                           COLORS[2] if change < 0 else COLORS[1])
            label = f"{change:+d}" if change else "0"
            sheet.label(x+(5 if change>=0 else -35), top+10, label, 14, width=34)
    sheet.label(412, 393, f"Изменение числа площадок   (база: {base})", 19, width=485)
    sheet.write(directory, "grafik_8_tornado")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--geo", type=Path, default=ROOT / "pokhara_grid.geojson")
    parser.add_argument("--results", type=Path, default=ROOT / "part8" / "results")
    args = parser.parse_args()
    result = json.loads((args.results / "summary.json").read_text(encoding="utf-8"))
    geo = json.loads(args.geo.read_text(encoding="utf-8"))
    with (args.results / "sites.csv").open(encoding="utf-8") as file:
        sites = list(csv.DictReader(file))
    site_map(geo, sites, result, args.results)
    sensitivity_chart(result, args.results)


if __name__ == "__main__":
    main()
