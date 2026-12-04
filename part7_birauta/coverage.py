"""Расчёт и построение карт для жилого района Бироута."""

import argparse
import base64
import ctypes as ct
import gzip
import json
from pathlib import Path
from urllib.parse import quote
from xml.etree import ElementTree as ET
import zlib

import matplotlib.pyplot as plt
from matplotlib.collections import LineCollection, PolyCollection
from matplotlib.colors import ListedColormap
import numpy as np
from scipy.ndimage import map_coordinates
from scipy.spatial.distance import cdist


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent


def rma(d, fc, hbs, hue):
    height, width = 10, 20
    z = np.hypot(d, hbs-hue)
    bp = 2*np.pi*hbs*hue*fc*1e9/3e8

    def los(a):
        return (20*np.log10(40*np.pi*a*fc/3) + min(.03*height**1.72,10)*np.log10(a)
                - min(.044*height**1.72,14.77) + .002*np.log10(height)*a)

    pl_los = np.where(d > bp, los(np.hypot(bp,hbs-hue))+40*np.log10(z/bp), los(z))
    pl_nlos = (161.04 - 7.1*np.log10(width) + 7.5*np.log10(height)
               - (24.37-3.7*(height/hbs)**2)*np.log10(hbs)
               + (43.42-3.1*np.log10(hbs))*(np.log10(z)-3)
               + 20*np.log10(fc) - (3.2*np.log10(11.75*hue)**2-4.97))
    return np.maximum(pl_los, pl_nlos)


def close_in(d, fc, hbs, hue):
    # Эквивалент ветви UMa NLOS при hUE = 1,5 м, как в методичке.
    return 13.54 + 20*np.log10(fc) + 39.08*np.log10(np.hypot(d, hbs-hue))


def itm_model(dem_file, library, sites, points, distances, fc, hbs, hue, lat0, lon0):
    with gzip.open(dem_file, "rb") as file:
        raw = np.frombuffer(file.read(), dtype=">i2")
    side = int(np.sqrt(raw.size))
    dem = raw.reshape(side, side).astype(float)
    dem[dem <= -32768] = np.nan
    if not (28 <= lat0 < 29 and 83 <= lon0 < 84):
        raise ValueError("Для Бироуты требуется тайл N28E083.")

    def elevation(xy):
        lon = lon0 + xy[:, 0]/(111320*np.cos(np.deg2rad(lat0)))
        lat = lat0 + xy[:, 1]/111320
        indices = np.vstack(((29-lat)*(side-1), (lon-83)*(side-1)))
        return map_coordinates(dem, indices, order=1, mode="nearest")

    native = ct.CDLL(str(library.resolve())).ITM_P2P_TLS
    double_ptr = ct.POINTER(ct.c_double)
    native.argtypes = [ct.c_double,ct.c_double,double_ptr,ct.c_int,ct.c_double,ct.c_double,
                       ct.c_int,ct.c_double,ct.c_double,ct.c_int,ct.c_double,ct.c_double,
                       ct.c_double,double_ptr,ct.POINTER(ct.c_long)]
    native.restype = ct.c_int
    loss = np.empty_like(distances)
    warnings_count = 0
    for j, site in enumerate(sites):
        for i, point in enumerate(points):
            d = distances[i, j]
            intervals = max(4, int(np.ceil(d/30)))
            terrain = elevation(np.linspace(site, point, intervals+1))
            if not np.all(np.isfinite(terrain)):
                raise ValueError("Профиль содержит пропуски высот.")
            profile = np.r_[intervals, max(d, 1)/intervals, terrain]
            result, flags = ct.c_double(), ct.c_long()
            error = native(hbs, hue, profile.ctypes.data_as(double_ptr), 2, 301,
                           1000*fc, 1, 15, .005, 3, 50, 50, 50,
                           ct.byref(result), ct.byref(flags))
            if error not in (0, 1):
                raise ValueError(f"ITM: код {error}, профиль {d:.1f} м.")
            warnings_count += bool(flags.value)
            loss[i, j] = result.value
    z = elevation(points)
    return loss, warnings_count, [float(z.min()), float(z.max())]


def dl_fields(loss, attenuation, p_rb, gain, beam, noise, load):
    rx = (p_rb + gain + attenuation - loss[:, :, None]).reshape(len(loss), -1)
    best = rx.max(axis=1)
    interference = load*((10**(rx/10)).sum(axis=1)-10**(best/10))
    power = best + beam
    return power, power - 10*np.log10(np.maximum(interference, 0) + noise), rx == best[:, None]


def draw(directory, layers, sites, lim, filename, fields):
    n = len(fields)
    fig, axes = plt.subplots(1, n, figsize=(5*n, 4.65), layout="constrained")
    axes = np.atleast_1d(axes)
    for ax, (field, title, scale, colors) in zip(axes, fields):
        ax.set_facecolor("#f6f3eb")
        ax.add_collection(PolyCollection(layers["building"], facecolors="#b6a79b",
                                         edgecolors="none", alpha=.28, zorder=1))
        ax.add_collection(LineCollection(layers["highway"], colors="#e6ded1",
                                         linewidths=.38, zorder=1))
        ax.add_collection(LineCollection(layers["waterway"], colors="#73a8bc",
                                         linewidths=.9, zorder=2))
        im = ax.imshow(field, origin="lower", extent=[-lim, lim, -lim, lim],
                       interpolation="nearest", alpha=.76, vmin=scale[0], vmax=scale[1],
                       cmap=colors, zorder=3)
        ax.scatter(sites[:,0], sites[:,1], marker="^", c="#1b2227", edgecolor="white",
                   linewidth=.7, s=48, zorder=4)
        ax.set(xlim=(-lim,lim), ylim=(-lim,lim), xticks=[-1000,-500,0,500,1000],
               yticks=[-1000,-500,0,500,1000], xlabel="Восток, м", ylabel="Север, м")
        ax.set_title(title, fontsize=11)
        bar = fig.colorbar(im, ax=ax, shrink=.84, pad=.025)
        if isinstance(colors, ListedColormap):
            bar.set_ticks([0,1,2],labels=["Вне связи","Только DL","DL и UL"])
        ax.text(.01,.012,"© участники OpenStreetMap",transform=ax.transAxes,
                fontsize=6.5,color="#303030",zorder=5,bbox={"fc":"white","ec":"none","alpha":.8})
    fig.savefig(directory / f"{filename}.png", dpi=170)
    plt.close(fig)


def drawio_mask(directory, mask, sites, step, limit):
    wrapper = ET.Element("mxfile", host="app.diagrams.net")
    page = ET.SubElement(wrapper,"diagram",name="Бироута")
    graph = ET.Element("mxGraphModel",grid="0",page="1",pageWidth="680",pageHeight="640")
    root = ET.SubElement(graph,"root")
    ET.SubElement(root,"mxCell",id="0")
    ET.SubElement(root,"mxCell",id="1",parent="0")

    def item(x,y,w,h,style,value=""):
        cell = ET.SubElement(root,"mxCell",id=str(len(root)),parent="1",vertex="1",
                             style=style,value=value)
        ET.SubElement(cell,"mxGeometry",{"x":str(x),"y":str(y),"width":str(w),
                                        "height":str(h),"as":"geometry"})

    scale = .26
    header = "text;align=left;verticalAlign=middle;fontFamily=Times New Roman;fontSize=18;"
    item(25,12,580,26,header,"Бироута. Покрытие 5G NR n41")
    colors = ("#dedad0","#6faac6","#267852")
    for row,line in enumerate(mask):
        begin = 0
        while begin < len(line):
            end = begin+1
            while end < len(line) and line[end] == line[begin]:
                end += 1
            item(25+begin*step*scale,47+(len(mask)-row-1)*step*scale,
                 (end-begin)*step*scale,step*scale,
                 f"fillColor={colors[line[begin]]};strokeColor=none;")
            begin = end
    for x,y in sites:
        item(25+(x+limit)*scale-4,47+(limit-y)*scale-4,8,8,
             "triangle;direction=north;fillColor=#1b2227;strokeColor=#ffffff;")
    for i,(color,label) in enumerate(zip(colors,("Вне связи","Только DL","DL и UL"))):
        item(25+i*159,583,16,16,f"fillColor={color};strokeColor=none;")
        item(46+i*159,580,138,22,header,label)
    item(25,622,500*scale,2,"fillColor=#1b2227;strokeColor=none;")
    item(30+500*scale,611,95,22,header,"500 м")
    content = quote(ET.tostring(graph,encoding="unicode"),safe="~!*'()").encode("ascii")
    compressor = zlib.compressobj(level=9,wbits=-15)
    page.text = base64.b64encode(compressor.compress(content)+compressor.flush()).decode()
    ET.ElementTree(wrapper).write(directory/"birauta_coverage.drawio",encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dem", required=True, type=Path)
    parser.add_argument("--itm", required=True, type=Path)
    parser.add_argument("--out", default=HERE / "results", type=Path)
    args = parser.parse_args()
    district = json.loads((ROOT / "Lab3/birauta.json").read_text())
    base = json.loads((ROOT / "part8/radio_inputs.json").read_text())["scenarios"][0]
    layers = json.loads((HERE / "basemap.json").read_text())
    fc, hbs, hue = 2.6, 35, district["receiver_height_m"]
    step, lim = district["step_m"], district["half_width_m"]
    radius = base["radius_m"][2][district["terrain_class"]-1]
    mapl_ul = float(rma(radius,fc,hbs,hue))
    isd = 1.5*radius
    sites = isd*np.array([(0,0)] + [(q+r/2,r*np.sqrt(3)/2)
                                    for q in range(-1,2) for r in range(-1,2)
                                    if max(abs(q),abs(r),abs(q+r)) == 1])
    coords = np.arange(-lim+step/2,lim,step)
    x, y = np.meshgrid(coords, coords)
    pts = np.column_stack((x.ravel(),y.ravel()))
    distance = cdist(pts,sites)
    delta = pts[:,None,:] - sites[None,:,:]
    az = np.degrees(np.arctan2(delta[:,:,1],delta[:,:,0]))
    phi = (az[:,:,None]-np.array([30,150,270])+180)%360-180
    tilt = np.degrees(np.arctan((hbs-hue)/(.7*isd/np.sqrt(3))))
    theta = np.degrees(np.arctan((hbs-hue)/np.maximum(distance,10)))-tilt
    attenuation = -np.minimum(np.minimum(12*(phi/70)**2,25)
                              + np.minimum(12*(theta[:,:,None]/10)**2,20),25)

    nrb, scs = 217, 30000
    p_rb = 44 + 10*np.log10(80/20) - 10*np.log10(nrb)
    gain, beam = 8+10*np.log10(128/64), 10*np.log10(64/2)
    noise = 10**((-174+7+10*np.log10(12*scs))/10)
    se_dl = 25e6/(nrb*12*scs*(52/70)*(1-.14))
    threshold = max(10*np.log10(2**(se_dl/.6)-1),-10)
    load = .5
    losses = rma(np.maximum(distance,10),fc,hbs,hue)
    power, sinr, serving = dl_fields(losses,attenuation,p_rb,gain,beam,noise,load)
    dl_ok = sinr >= threshold
    ul_ok = ((mapl_ul+attenuation-losses[:,:,None]).reshape(len(pts),-1)>=0)
    both = dl_ok & (ul_ok & serving).any(axis=1)

    args.out.mkdir(parents=True, exist_ok=True)
    p_scale, s_scale = (-110,-45), (-5,25)

    def plot_data(values, title, scale, color):
        return values.reshape(x.shape), title, scale, color

    draw(args.out,layers,sites,lim,"rma_power",
         [plot_data(power,"RMa NLOS. Мощность DL, дБм/RB",p_scale,"viridis")])
    mask = dl_ok.astype(int)+both.astype(int)
    draw(args.out,layers,sites,lim,"rma_service",
         [plot_data(sinr,"RMa NLOS. SINR DL, дБ",s_scale,"turbo"),
          plot_data(mask,"Выполнение порогов связи",(-.5,2.5),
                    ListedColormap(["#dedad0","#6faac6","#267852"]))])
    drawio_mask(args.out,mask.reshape(x.shape),sites,step,lim)

    itm_loss, warnings, elevation = itm_model(args.dem,args.itm,sites,pts,distance,fc,
                                              hbs,hue,district["latitude"],
                                              district["longitude"])
    ci_loss = close_in(distance,fc,hbs,hue)
    for name, title, path in (("close_in","Close-in",ci_loss),("longley_rice","Longley–Rice",itm_loss)):
        alt_power, alt_sinr, _ = dl_fields(path,attenuation,p_rb,gain,beam,noise,load)
        draw(args.out,layers,sites,lim,name,
             [plot_data(alt_power,f"{title}. Мощность DL, дБм/RB",p_scale,"viridis"),
              plot_data(alt_sinr,f"{title}. SINR DL, дБ",s_scale,"turbo")])

    stats = {
        "district": district, "sites": len(sites), "grid_count": len(pts),
        "radius_m": radius, "isd_m": isd, "mapl_ul_db": mapl_ul,
        "dl_threshold_db": threshold, "dl_points": int(dl_ok.sum()),
        "both_points": int(both.sum()), "area_km2": (2*lim)**2/1e6,
        "dl_area_km2": float(dl_ok.sum()*step**2/1e6),
        "both_area_km2": float(both.sum()*step**2/1e6),
        "median_dl_sinr_db": float(np.median(sinr)),
        "elevations_m": elevation, "itm_warned_paths": warnings,
        "itm_paths": distance.size, "itm_shorter_than_1km": int((distance<1000).sum()),
        "itm_minus_close_in_median_db": float(np.median(itm_loss-ci_loss)),
        "itm_minus_close_in_median_long_paths_db": float(
            np.median((itm_loss-ci_loss)[distance>=1000])),
    }
    (args.out / "summary.json").write_text(json.dumps(stats,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps(stats,ensure_ascii=False))


if __name__ == "__main__":
    main()
