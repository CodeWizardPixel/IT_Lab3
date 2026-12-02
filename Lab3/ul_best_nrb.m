function [best, hw] = ul_best_nrb(L, rate, im, tol)
%UL_BEST_NRB  Выбор числа RB в восходящем канале: наименьшее N_RB, при котором
%   аппаратный бюджет не более чем на tol дБ хуже максимального.
% TODO: перебрать N_RB = 1..L.nRB, посчитать бюджет UL, отбросить недостижимые
%       (b.feasible = false), выбрать наименьшее N_RB с hw >= max(hw) - tol.
%       Вернуть best (структура link_budget) и вектор hw.
error('Функция ul_best_nrb еще не написана');
end
