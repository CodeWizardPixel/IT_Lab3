# Часть 7. Моделирование Бироуты в MATLAB

Жилой участок 2 × 2 км в Покхаре (28,1924° с. ш., 83,97174° в. д.). Центр в пригородной ячейке № 811. Конфигурация участка хранится в `Lab3/birauta.json`. Радиус и расстояние между площадками определяются по бюджету для пригородного класса.

В MATLAB из корня репозитория выполните:

```matlab
addpath('Lab3');
summary = lab3_part7;
```

Можно также выполнить секцию 7 из `Lab3/lab3_main.m` после задания параметров слоя. Первый этап рассчитывает RMa NLOS, SINR нисходящего канала и запас восходящего канала на обслуживающем секторе. Следующие этапы строят карты close-in и Longley–Rice штатными функциями `coverage` и `sinr` и рассчитывают трассировку лучей в Site Viewer по файлу `birauta_quarter.osm`. Для этих этапов нужны установленные Communications Toolbox, Antenna Toolbox и Phased Array System Toolbox, а также доступ к подложке и рельефу Site Viewer.

Результаты сохраняются в `part7_birauta/matlab_results`:

- `rma_power.png`, `rma_sinr.png`, `rma_service.png` и `coverage_grid.csv`;
- карты и CSV с префиксами `close_in_` и `longley_rice_`;
- `ray_minus_uma.png` и `quarter_paths.csv` с потерями по трём моделям;
- `summary.json` с версией MATLAB, площадью по DL, площадью двусторонней связи и результатами трассировки.

Поле `status` в `summary.json` показывает последний завершённый этап. Полный прогон имеет статус `complete`. После выполнения пришлите папку `matlab_results`, чтобы вставить графики и числа в отчёт.

Контуры зданий подготовлены из выгрузки OpenStreetMap в этом репозитории. Данные © участники OpenStreetMap, ODbL.
