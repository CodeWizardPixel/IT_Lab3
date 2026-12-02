function [Rdl, Rul] = peak_rate_lte(nRB, layersDL, fdl, ful)
%PEAK_RATE_LTE  TBS TS 36.213, табл. 7.1.7.2.1-1, Мбит/с.
%   Строки lte_tbs.csv соответствуют I_TBS=0..26, столбцы N_PRB=1..110.
persistent tbs
if isempty(tbs)
    tbs = readmatrix(fullfile(fileparts(mfilename('fullpath')),'lte_tbs.csv'));
end
if nRB < 1 || nRB > size(tbs,2) || nRB ~= round(nRB)
    error('Число RB LTE должно быть целым от 1 до 110.');
end
% 1000 субкадров в секунду, поэтому бит/субкадр / 1000 = Мбит/с.
Rdl = tbs(26+1, nRB)*layersDL*fdl/1000;
Rul = tbs(21+1, nRB)*ful/1000;
end
