"""Проверка прямого луча и одного отражения от фасадов Бироуты."""

import json
from xml.etree import ElementTree as ET

import matplotlib.pyplot as plt
import numpy as np
from shapely import get_coordinates
from shapely.geometry import LineString, Polygon
from shapely.geometry.polygon import orient
from shapely.strtree import STRtree

from coverage import HERE, ROOT, close_in


def main():
    district = json.loads((ROOT / "Lab3/birauta.json").read_text())
    lat0, lon0 = district["latitude"], district["longitude"]
    sx, sy = 111320*np.cos(np.deg2rad(lat0)), 111320
    osm = ET.parse(HERE / "birauta_quarter.osm").getroot()
    nodes = {n.get("id"): ((float(n.get("lon"))-lon0)*sx,
                          (float(n.get("lat"))-lat0)*sy) for n in osm.findall("node")}
    footprints, heights, edges, edge_heights = [], [], [], []
    for way in osm.findall("way"):
        tags = {t.get("k"):t.get("v") for t in way.findall("tag")}
        poly = orient(Polygon([nodes[n.get("ref")] for n in way.findall("nd")]))
        if not poly.is_valid or poly.area <= 1:
            continue
        try:
            levels = float(tags.get("building:levels", "2"))
            height = float(tags.get("height", str(3*levels)).split()[0])
        except ValueError:
            height = 6.
        heights.append(max(height, 2.5))
        footprints.append(poly)
        edge_xy = np.asarray(poly.exterior.coords)
        for a,b in zip(edge_xy[:-1],edge_xy[1:]):
            if np.linalg.norm(b-a) > .3:
                edges.append((a,b))
                edge_heights.append(heights[-1])

    tree = STRtree(footprints)
    starts, ends = np.array(edges).transpose(1,0,2)
    tangents = ends - starts
    normals = np.column_stack((tangents[:,1],-tangents[:,0]))
    normals /= np.linalg.norm(normals,axis=1)[:,None]
    tx = np.array([0.,0.])
    ht, hr = 35, district["receiver_height_m"]
    tx_side = (-starts*normals).sum(axis=1)

    def clear(a, b, za, zb):
        direction = b-a
        line = LineString([a+direction*1e-5,b-direction*1e-5])
        for i in tree.query(line,predicate="intersects"):
            points = get_coordinates(line.intersection(footprints[i]))
            fraction = (points-a) @ direction / (direction @ direction)
            if np.any(za+fraction*(zb-za) <= heights[i]):
                return False
        return True

    def trace(rx):
        d = np.linalg.norm(rx)
        if d < .1 or clear(tx,rx,ht,hr):
            return np.hypot(d,ht-hr), 0
        # Отражаем приёмник относительно вертикальной плоскости фасада.
        sides = ((rx-starts)*normals).sum(axis=1)
        denom = tx_side+sides
        t = np.divide(tx_side,denom,out=np.zeros_like(denom),where=denom != 0)
        mirrored = rx-2*sides[:,None]*normals
        points = t[:,None]*mirrored
        wall_fraction = ((points-starts)*tangents).sum(axis=1)/(tangents**2).sum(axis=1)
        z = ht + t*(hr-ht)
        possible = np.flatnonzero((tx_side>0) & (sides>0) & (wall_fraction>0)
                                  & (wall_fraction<1) & (z<=edge_heights))
        length = np.hypot(np.linalg.norm(mirrored,axis=1),ht-hr)
        for i in possible[np.argsort(length[possible])]:
            if clear(tx,points[i],ht,z[i]) and clear(points[i],rx,z[i],hr):
                return length[i], 6
        return np.nan, 0

    x,y = np.meshgrid(np.arange(-120,121,20),np.arange(-120,121,20))
    receivers = np.column_stack((x.ravel(),y.ravel()))
    distance, attenuation = np.array([trace(rx) for rx in receivers]).T
    loss = 20*np.log10(4*np.pi*2.6e9*distance/3e8)+attenuation
    uma = close_in(np.linalg.norm(receivers,axis=1),2.6,ht,hr)
    keep = np.isfinite(loss)
    output = HERE/"results"
    fig,ax = plt.subplots(figsize=(5.4,4.7),layout="constrained")
    for poly in footprints:
        ax.fill(*poly.exterior.xy,color="#ded9ce",linewidth=0,zorder=1)
    ax.scatter(*receivers[~keep].T,facecolors="none",edgecolor="#64686c",s=13,zorder=2)
    dots = ax.scatter(*receivers[keep].T,c=(loss-uma)[keep],cmap="coolwarm",
                      vmin=-45,vmax=5,s=24,zorder=3)
    ax.scatter(0,0,marker="^",color="#141c20",edgecolor="white",s=70,zorder=4)
    ax.set(aspect="equal",xlim=(-127,127),ylim=(-127,127),xlabel="Восток, м",ylabel="Север, м")
    fig.colorbar(dots,ax=ax,label="Лучевая модель минус UMa NLOS, дБ",shrink=.86)
    fig.savefig(output/"ray_check.png",dpi=170)
    plt.close(fig)
    stats = {"points":len(loss),"direct":int((keep & (attenuation==0)).sum()),
             "reflected":int((keep & (attenuation>0)).sum()),
             "no_path":int((~keep).sum()),"median_difference_db":float(np.median((loss-uma)[keep]))}
    (output/"ray_summary.json").write_text(json.dumps(stats,indent=2)+"\n")
    print(stats)


if __name__=="__main__":
    main()
