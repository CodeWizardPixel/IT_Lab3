function [fdl, ful] = frame_fraction(L)
%FRAME_FRACTION  Доли ресурса DL и UL с учетом дуплекса.
%   LTE TDD: L.cfg - конфигурация UL/DL (TS 36.211 Table 4.2-2),
%            L.ssf - конфигурация спецсубкадра (TS 36.211 Table 4.2-1).
%   NR TDD:  L.pattern - шаблон слотов, например 'DDDSU',
%            L.slotFormat - формат S-слота (TS 38.213 Table 11.1.1-1).
%   Защитный интервал (GP/F) не относится ни к DL, ни к UL.
% TODO: для FDD обе доли равны 1.
% TODO: LTE TDD - подсчет D, S, U по TS 36.211 табл. 4.2-2; DwPTS по табл. 4.2-1.
% TODO: NR TDD - подсчет слотов шаблона и символов S-слота (TS 38.213 табл. 11.1.1-1).
%       Формула (1) методички; GP/F не входит ни в DL, ни в UL.
error('Функция frame_fraction еще не написана');
end
