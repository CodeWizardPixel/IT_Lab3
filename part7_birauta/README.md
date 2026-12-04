# Часть 7. Жилой район Бироута

Квадрат 2 × 2 км в Покхаре (28,1924° с. ш., 83,97174° в. д.). Центр в пригородной ячейке № 811. Конфигурация участка хранится в `Lab3/birauta.json`. Радиус и ISD берутся из бюджета для пригородного класса. На картах показаны 7 трёхсекторных площадок.

Секция 7 файла `Lab3/lab3_main.m` использует эту конфигурацию для карты по модели RMa NLOS, карт close-in и Longley–Rice в Site Viewer и трассировки по файлу `birauta_quarter.osm`. Для защиты аудит цифр и независимое воспроизведение карт доступны в Python. Для Longley–Rice используется библиотека [NTIA ITM](https://github.com/NTIA/itm), рельеф взят из тайла SRTM N28E083.

```sh
python -m pip install numpy scipy matplotlib shapely
python part7_birauta/extract_osm.py planet_83.799_28.229_ebc1f837.osm.xz
curl -fL https://s3.amazonaws.com/elevation-tiles-prod/skadi/N28/N28E083.hgt.gz -o /tmp/N28E083.hgt.gz
git clone https://github.com/NTIA/itm.git /tmp/birauta-itm
sed -i 's|\.\.\\include\\|../include/|g' /tmp/birauta-itm/src/*.cpp
sed -i 's/__declspec(dllexport)//g' /tmp/birauta-itm/include/itm.h
g++ -std=c++11 -O2 -shared -fPIC /tmp/birauta-itm/src/*.cpp -o /tmp/birauta-itm.so
python part7_birauta/coverage.py --dem /tmp/N28E083.hgt.gz --itm /tmp/birauta-itm.so
python part7_birauta/quarter.py
```

Для двустороннего покрытия проверяются DL SINR и запас UL к максимально допустимым потерям на том же секторе с учётом диаграммы антенны. Каждая точка представляет квадрат 40 × 40 м. Longley–Rice приведён для сравнения моделей. Трассы короче 1 км выходят за рекомендуемый диапазон NTIA ITM. Упрощённая лучевая проверка в Python учитывает прямой луч, одно отражение от фасада и высоты зданий. Секции Site Viewer можно выполнить в MATLAB для штатных карт и лучевой модели с двумя отражениями.
