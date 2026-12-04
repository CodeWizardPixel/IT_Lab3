"""Подложка района и контуры зданий для Site Viewer из выгрузки OSM."""

import argparse
import json
import lzma
from math import cos, radians
from pathlib import Path
from xml.etree import ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("osm_xz", type=Path)
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parent)
    args = parser.parse_args()
    district = json.loads((ROOT / "Lab3/birauta.json").read_text())
    lat0, lon0 = district["latitude"], district["longitude"]
    meters_y = 111320
    meters_x = meters_y * cos(radians(lat0))
    margin = district["half_width_m"] + 200
    kinds = ("building", "highway", "waterway")
    layers = {k: [] for k in kinds}
    nodes = {}
    quarter_ways = []

    with lzma.open(args.osm_xz, "rb") as source:
        stream = ET.iterparse(source, events=("start", "end"))
        _, root = next(stream)
        for event, obj in stream:
            if event != "end":
                continue
            if obj.tag == "node":
                lat, lon = float(obj.get("lat")), float(obj.get("lon"))
                x, y = (lon-lon0)*meters_x, (lat-lat0)*meters_y
                if max(abs(x), abs(y)) <= margin:
                    nodes[obj.get("id")] = (round(x, 2), round(y, 2), lat, lon)
                root.clear()
            elif obj.tag == "way":
                tags = {t.get("k"): t.get("v") for t in obj.findall("tag")}
                kinds_here = [k for k in kinds if k in tags]
                if kinds_here:
                    refs = [nd.get("ref") for nd in obj.findall("nd")]
                    local = [nodes.get(ref) for ref in refs]
                    if "building" in tags and all(local) and len(local) > 3 and refs[0] == refs[-1]:
                        xy = [n[:2] for n in local]
                        layers["building"].append(xy)
                        xv, yv = zip(*xy)
                        if min(xv) < 225 and max(xv) > -225 and min(yv) < 225 and max(yv) > -225:
                            quarter_ways.append((obj.get("id"), refs, tags))
                    for kind in ("highway", "waterway"):
                        if kind not in tags:
                            continue
                        segments = []
                        for item in local + [None]:
                            if item is not None:
                                segments.append(item[:2])
                            else:
                                if len(segments) > 1:
                                    layers[kind].append(segments)
                                segments = []
                root.clear()
            elif obj.tag == "relation":
                root.clear()

    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "basemap.json").write_text(json.dumps(layers, separators=(",", ":"))+"\n")
    osm = ET.Element("osm", version="0.6", generator="extract_osm.py",
                     attribution="© OpenStreetMap contributors",
                     license="https://opendatacommons.org/licenses/odbl/")
    all_refs = sorted({ref for _, refs, _ in quarter_ways for ref in refs}, key=int)
    for ref in all_refs:
        _, _, lat, lon = nodes[ref]
        ET.SubElement(osm, "node", id=ref, lat=str(lat), lon=str(lon))
    for number, refs, tags in quarter_ways:
        way = ET.SubElement(osm, "way", id=number)
        for ref in refs:
            ET.SubElement(way, "nd", ref=ref)
        for key in ("building", "building:levels", "height", "roof:height"):
            if key in tags:
                ET.SubElement(way, "tag", k=key, v=tags[key])
    ET.ElementTree(osm).write(args.out / "birauta_quarter.osm", encoding="utf-8", xml_declaration=True)
    print(f"Контуров зданий на подложке: {len(layers['building'])}; в квартале: {len(quarter_ways)}.")


if __name__ == "__main__":
    main()
