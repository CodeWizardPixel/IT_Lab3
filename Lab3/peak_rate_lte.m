function [Rdl, Rul] = peak_rate_lte(nRB, layersDL, fdl, ful)
%PEAK_RATE_LTE  Пиковые скорости, Мбит/с, по таблице TBS TS 36.213 Table 7.1.7.2.1-1:
%   DL - I_TBS = 26 (64QAM) на слой, UL - I_TBS = 21 (16QAM, категория 4), один слой.
%   Если установлен LTE Toolbox, используется lteTBS, иначе таблица lte_tbs.csv.
% TODO: TBS по TS 36.213 табл. 7.1.7.2.1-1: lteTBS (LTE Toolbox) или lte_tbs.csv
%       (строки - I_TBS 0..26, столбцы - N_PRB 1..110).
error('Функция peak_rate_lte еще не написана');
end
