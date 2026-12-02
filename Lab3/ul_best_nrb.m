function [best, hw] = ul_best_nrb(L, rate, im, tol)
%UL_BEST_NRB  Минимальное число RB в пределах tol дБ от лучшего бюджета.
if nargin < 4 || isempty(tol), tol = 0.5; end
hw = NaN(1,L.nRB);
for n = 1:L.nRB
    b = link_budget(L, 'UL', rate, n, im);
    if b.feasible
        hw(n) = b.hw;
    end
end
if ~any(isfinite(hw))
    error('Требуемая скорость UL недостижима при имеющейся полосе.');
end
imax = max(hw(isfinite(hw)));
nBest = find(hw >= imax-tol, 1, 'first');
best = link_budget(L, 'UL', rate, nBest, im);
end
