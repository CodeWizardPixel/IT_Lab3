function [m, muL, muH] = margin_mix(fc, pHL, sf, pEdge, indoor)
%MARGIN_MIX  Суммарный запас «проникновение + затенение», дБ: квантиль pEdge
%   распределения потерь, где с вероятностью pHL здание high-loss, иначе low-loss.
%   Затенение N(0, sf) и разброс проникновения N(0, sigmaP) независимы.
% TODO: уравнение (10) методички; решать fzero.
%       Phi(x) = 0.5*erfc(-x/sqrt(2)); для indoor = false - автомобиль, квантиль через erfcinv.
error('Функция margin_mix еще не написана');
end
