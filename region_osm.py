"""Анализ региона по данным OpenStreetMap для ЛР3.

Что делает:
  1) находит границу города (Nominatim) и считает его площадь;
  2) накладывает сетку квадратов (по умолчанию 500 × 500 м);
  3) по контурам зданий OSM считает в каждом квадрате долю застройки BCR,
     средневзвешенную этажность и коэффициент плотности застройки FAR = BCR·этажность;
  4) относит квадрат к одному из четырех классов местности (критерии - в методичке);
  5) сохраняет таблицу квадратов (CSV, GeoJSON - для MATLAB и QGIS), сводку по классам
     и интерактивную карту (HTML).

Запуск (Python 3.10+):
  python -m venv .venv
  Windows:      .venv\\Scripts\\pip install osmnx folium
                .venv\\Scripts\\python region_osm.py "Казань, Россия"
  macOS/Linux:  .venv/bin/pip install osmnx folium
                .venv/bin/python region_osm.py "Казань, Россия" --cell 250 --out kazan

Проверьте строку «Граница» в начале вывода: если найден не город, а область
(например, для "Кострома, Россия"), уточните запрос: "городской округ Кострома".

Скачивание зданий большого города занимает от нескольких минут до получаса: данные
кешируются в папке cache/, повторный запуск быстрый. Если сервер Overpass перегружен,
укажите зеркало: --overpass https://overpass.private.coffee/api
"""
import argparse
import json
import math
import time
from pathlib import Path

import numpy as np
import osmnx as ox
import pandas as pd
from shapely.geometry import box

OVERPASS = ['https://overpass-api.de/api', 'https://overpass.private.coffee/api',
            'https://overpass.kumi.systems/api']
NAMES = {1: 'плотная городская', 2: 'городская', 3: 'пригородная', 4: 'открытая'}
COLORS = {1: '#b2182b', 2: '#ef8a62', 3: '#fddbc7', 4: '#d1e5f0'}
# этажность по умолчанию, если тег building:levels не заполнен
DEFAULT_LEVELS = {'house': 1.5, 'detached': 1.5, 'semidetached_house': 2, 'bungalow': 1, 'cabin': 1,
                  'garage': 1, 'garages': 1, 'shed': 1, 'hut': 1, 'farm_auxiliary': 1, 'barn': 1,
                  'greenhouse': 1, 'industrial': 2, 'warehouse': 2, 'retail': 2, 'service': 1,
                  'apartments': 9, 'residential': 5, 'dormitory': 5, 'office': 6, 'commercial': 3,
                  'university': 4, 'school': 3, 'kindergarten': 2, 'hospital': 5}


def classify(bcr, floors):
    """Тот же алгоритм, что classify_cell.m."""
    far = bcr * floors
    cls = np.full(len(bcr), 4)
    cls[bcr >= 0.03] = 3
    cls[(far >= 0.5) & (floors >= 4)] = 2
    cls[(far >= 1.2) | (bcr >= 0.30)] = 1
    return cls



def graph3(out, grid_path=None):
    """График 3: классы местности по ячейкам OSM, без повторного скачивания."""
    import base64
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    import matplotlib.patches as mpatches
    import geopandas as gpd
    import xml.etree.ElementTree as ET

    path = Path(grid_path) if grid_path else Path(f'{out}_grid.geojson')
    geo = gpd.read_file(path).to_crs('EPSG:32644')
    # У Покхары долгота около 84° E (зона UTM 44N).
    shades = {1: '#222222', 2: '#777777', 3: '#bbbbbb', 4: '#f1f1f1'}
    labels = {1: 'Плотная городская', 2: 'Городская',
              3: 'Пригородная', 4: 'Открытая'}
    fig, ax = plt.subplots(figsize=(8, 8))
    for k in (4, 3, 2, 1):
        part = geo[geo['cls'] == k]
        if not part.empty:
            part.plot(ax=ax, color=shades[k], edgecolor='none', linewidth=0, zorder=5-k)
    boundary = geo.geometry.union_all().boundary
    gpd.GeoSeries([boundary], crs=geo.crs).plot(ax=ax, color='black', linewidth=0.8, zorder=6)
    ax.set_aspect('equal')
    ax.axis('off')
    ax.legend(handles=[mpatches.Patch(facecolor=shades[k], edgecolor='black', label=labels[k])
                       for k in (1, 2, 3, 4)], loc='lower center',
              bbox_to_anchor=(0.5, -0.02), ncol=2, frameon=False, fontsize=11)
    fig.tight_layout(pad=0.5)
    png = f'{out}_graph3.png'
    svg = f'{out}_graph3.svg'
    fig.savefig(png, dpi=250, bbox_inches='tight', facecolor='white')
    with plt.rc_context({'svg.fonttype': 'none'}):
        fig.savefig(svg, bbox_inches='tight', facecolor='white')
    plt.close(fig)

    # Редактируемый контейнер draw.io с векторной картой.
    xml = ET.Element('mxfile', host='app.diagrams.net', type='device')
    diagram = ET.SubElement(xml, 'diagram', id='graph3', name='График 3')
    model = ET.SubElement(diagram, 'mxGraphModel', grid='1', page='1',
                          pageWidth='1200', pageHeight='1200')
    root = ET.SubElement(model, 'root')
    ET.SubElement(root, 'mxCell', id='0')
    ET.SubElement(root, 'mxCell', id='1', parent='0')
    data = base64.b64encode(Path(svg).read_bytes()).decode('ascii')
    shape = ET.SubElement(root, 'mxCell', id='graph3svg', vertex='1', parent='1',
                          style=('shape=image;image=data:image/svg+xml,'
                                 + data + ';aspect=fixed;'))
    ET.SubElement(shape, 'mxGeometry', attrib={
        'x': '30', 'y': '30', 'width': '1120', 'height': '1120', 'as': 'geometry'})
    ET.ElementTree(xml).write(f'{out}_graph3.drawio', encoding='utf-8',
                              xml_declaration=True)
    print(f'График 3: {png}, {svg}, {out}_graph3.drawio', flush=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('place', nargs='?', help='название города для Nominatim, например "Казань, Россия"')
    ap.add_argument('--cell', type=float, default=500, help='размер квадрата сетки, м')
    ap.add_argument('--relation', type=int, default=None, help='OSM relation ID административной границы, например 6104486 для Покхары')
    ap.add_argument('--out', default=None, help='префикс выходных файлов')
    ap.add_argument('--overpass', default=None, help='адрес зеркала Overpass API')
    ap.add_argument('--osm', default=None, help='файл выгрузки OSM (.osm/.osm.bz2) вместо запросов к Overpass')
    ap.add_argument('--tile', type=float, default=25, help='площадь одного запроса к Overpass, км²')
    ap.add_argument('--timeout', type=int, default=600, help='таймаут одного запроса, с')
    ap.add_argument('--user-agent', default='IT-Lab3-RegionOSM/1.0 (+https://github.com/CodeWizardPixel/IT_Lab3)',
                    help='идентификатор приложения в HTTP User-Agent')
    ap.add_argument('--max-area', type=float, default=3000,
                    help='наибольшая допустимая площадь границы, км² (защита от выбора области вместо города)')
    ap.add_argument('--from-grid', default=None, help='готовый GeoJSON, без запросов к OSM')
    a = ap.parse_args()
    if a.from_grid:
        graph3(a.out or Path(a.from_grid).stem.replace('_grid', ''), a.from_grid)
        return
    if not a.place:
        ap.error('Укажите город или --from-grid')
    ox.settings.use_cache = True
    ox.settings.http_user_agent = a.user_agent
    ox.settings.log_console = True
    ox.settings.cache_folder = 'cache'
    ox.settings.requests_timeout = a.timeout
    out = a.out or a.place.split(',')[0].strip().lower().replace(' ', '_')

    city = (ox.geocode_to_gdf(f'R{a.relation}', by_osmid=True) if a.relation
            else ox.geocode_to_gdf(a.place))
    crs = city.estimate_utm_crs()
    city_m = city.to_crs(crs)
    poly = city_m.geometry.iloc[0]
    print(f'Граница: {city.iloc[0]["display_name"]}\nПлощадь по границе OSM: {poly.area / 1e6:.1f} км²', flush=True)
    if poly.area / 1e6 < 50:
        raise SystemExit('Найдена слишком малая территория: ожидается административная граница города, а не отдельное здание. Укажите --relation.')
    if poly.area / 1e6 > a.max_area:
        raise SystemExit(f'Найденная граница ({poly.area / 1e6:.0f} км²) похожа на область или регион, а не на город.\n'
                         f'Уточните запрос, например "городской округ Кострома" или "Казань, Татарстан, Россия",\n'
                         f'и проверьте строку «Граница» выше. Если город действительно больше {a.max_area:.0f} км², '
                         f'добавьте ключ --max-area.')

    if a.osm:
        print('Читаю контуры зданий из файла', a.osm)
        b = ox.features_from_xml(a.osm, polygon=city.geometry.iloc[0], tags={'building': True})
    else:
        b = download_buildings(a, city)
    finish(a, b, city, crs, poly, out)


def download_buildings(a, city):
    print('Скачиваю контуры зданий (плитками, с повторами при ошибках сервера)…', flush=True)
    ox.settings.max_query_area_size = a.tile * 1e6        # крупный город делится на запросы по tile км²
    print(f'Overpass: площадь запроса до {a.tile:g} км², таймаут {a.timeout} с', flush=True)
    servers = ([a.overpass] if a.overpass else []) + [s for s in OVERPASS if s != a.overpass]
    b = None
    for attempt in range(8):
        ox.settings.overpass_url = servers[attempt % len(servers)]
        try:
            b = ox.features_from_polygon(city.geometry.iloc[0], {'building': True})
            break
        except Exception as e:                            # перегрузка, обрыв SSL, таймаут
            wait = 30 * (attempt + 1)
            print(f'  сервер {ox.settings.overpass_url}: {type(e).__name__}; повтор через {wait} с')
            time.sleep(wait)
    if b is None:
        raise SystemExit('Не удалось скачать здания: попробуйте позже, укажите файл выгрузки (--osm) '
                         'или выполните классификацию в QGIS')
    return b


def finish(a, b, city, crs, poly, out):
    b = b[b.geom_type.isin(['Polygon', 'MultiPolygon'])].to_crs(crs)
    lv = pd.to_numeric(b.get('building:levels', pd.Series(index=b.index, dtype=float)), errors='coerce')
    filled = lv.notna().mean()
    lv = lv.fillna(b['building'].map(DEFAULT_LEVELS)).fillna(2).clip(1, 60)
    b = b.assign(levels=lv.values, area=b.area.values)
    print(f'Зданий: {len(b)}, этажность заполнена у {filled * 100:.0f} %')

    # сетка квадратов внутри границы
    x0, y0, x1, y1 = poly.bounds
    cells = []
    for x in np.arange(x0, x1, a.cell):
        for y in np.arange(y0, y1, a.cell):
            c = box(x, y, x + a.cell, y + a.cell)
            if c.intersects(poly):
                cells.append(c.intersection(poly))
    import geopandas as gpd
    grid = gpd.GeoDataFrame(geometry=cells, crs=crs)
    grid['cell_area'] = grid.area
    pts = b.copy()
    pts['geometry'] = b.geometry.representative_point()
    j = gpd.sjoin(pts[['geometry', 'area', 'levels']], grid[['geometry']], predicate='within')
    agg = j.groupby('index_right').apply(lambda g: pd.Series({
        'built': g['area'].sum(), 'floors': (g['area'] * g['levels']).sum() / g['area'].sum()}))
    grid = grid.join(agg)
    grid['built'] = grid['built'].fillna(0)
    grid['floors'] = grid['floors'].fillna(0)
    grid['bcr'] = (grid['built'] / grid['cell_area']).clip(0, 1)
    grid['far'] = grid['bcr'] * grid['floors']
    grid['cls'] = classify(grid['bcr'].values, grid['floors'].values)

    # Поправки после визуальной проверки пяти квадратов, табл. 18 отчета.
    if a.relation == 6104486 and a.cell == 500:
        corrections = {905: (0.2906, 0.2958, 0.6082),
                       906: (0.2957, 0.3008, 0.6012),
                       941: (0.0294, 0.0357, 0.0686),
                       1097: (0.0287, 0.0382, 0.0765),
                       1439: (0.0296, 0.0350, 0.0701)}
        for number, (before, bcr, far) in corrections.items():
            idx = number - 1
            if idx >= len(grid) or abs(grid.at[idx, 'bcr'] - before) > 0.002:
                raise ValueError(f'Ячейка {number}: исходная сетка OSM изменилась, проверьте поправку.')
            grid.at[idx, 'bcr'] = bcr
            grid.at[idx, 'far'] = far
            grid.at[idx, 'floors'] = far / bcr
            grid.at[idx, 'built'] = bcr * grid.at[idx, 'cell_area']
            grid.at[idx, 'cls'] = int(classify(np.array([bcr]), np.array([far / bcr]))[0])
        print('Учтены ручные поправки пяти ячеек по таблице 18.')

    summary = grid.groupby('cls')['cell_area'].sum() / 1e6
    total = summary.sum()
    if summary.get(2, 0) == 0:
        candidates = ((grid['far'] >= 0.5) & (grid['floors'] < 4) & (grid['bcr'] < 0.30)).sum()
        print(f'Проверка классов: городских ячеек нет; '
              f'{candidates} ячеек имеют FAR >= 0.5, но этажность < 4.')
        print('Это соответствует табл. 9; для проверки реальной этажности нужны снимки и building:levels.')
    print('\nКласс местности            площадь, км²   доля')
    for k in (1, 2, 3, 4):
        s = summary.get(k, 0.0)
        print(f'{k}. {NAMES[k]:22s} {s:10.1f}   {s / total * 100:5.1f} %')
    print(f'   итого                  {total:10.1f}')

    geo = grid.to_crs(4326)
    cen = grid.geometry.centroid.to_crs(4326)
    pd.DataFrame({'lat': cen.y, 'lon': cen.x, 'area_km2': grid['cell_area'] / 1e6, 'bcr': grid['bcr'],
                  'floors': grid['floors'], 'far': grid['far'], 'cls': grid['cls']}).to_csv(f'{out}_grid.csv', index=False)
    geo[['bcr', 'floors', 'far', 'cls', 'geometry']].to_file(f'{out}_grid.geojson', driver='GeoJSON')
    json.dump({NAMES[k]: round(float(summary.get(k, 0.0)), 2) for k in (1, 2, 3, 4)} | {'итого': round(float(total), 2)},
              open(f'{out}_classes.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)

    import folium
    m = folium.Map(location=[cen.y.mean(), cen.x.mean()], zoom_start=11, tiles='OpenStreetMap')
    folium.GeoJson(geo[['cls', 'bcr', 'floors', 'geometry']].assign(
        name=geo['cls'].map(NAMES), bcr=(geo['bcr'] * 100).round(1), floors=geo['floors'].round(1)).to_json(),
        style_function=lambda f: {'fillColor': COLORS[f['properties']['cls']], 'color': 'none', 'fillOpacity': 0.55},
        tooltip=folium.GeoJsonTooltip(['name', 'bcr', 'floors'], aliases=['Класс', 'BCR, %', 'Этажность'])).add_to(m)
    m.save(f'{out}_map.html')
    graph3(out)
    print(f'\nФайлы: {out}_grid.csv, {out}_grid.geojson, {out}_classes.json, {out}_map.html')


if __name__ == '__main__':
    main()
