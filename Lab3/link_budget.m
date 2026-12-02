function b = link_budget(L, link, rate, nRB, im)
%LINK_BUDGET  Бюджет канала связи в форме TR 37.910 Annex C.2, пункты (1)-(23).
%   L    - паспорт слоя (структура, см. lab3_main), rate - скорость на краю, бит/с,
%   nRB  - число ресурсных блоков, im - запас на помехи, дБ.
% TODO: пункты бюджета по табл. «Структура бюджета канала связи»:
%   b.se (ф-ла 6), b.maxSE, b.feasible, b.sinr (ф-ла 4), b.eirp, b.noise,
%   b.sens, b.hw (пункт 23), b.nRB. Для DL - антенны и шум терминала, для UL - станции.
error('Функция link_budget еще не написана');
end
