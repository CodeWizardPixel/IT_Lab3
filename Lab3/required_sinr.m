function snr = required_sinr(se, link)
%REQUIRED_SINR  Требуемое SINR, дБ, для спектральной эффективности se (бит/с/Гц).
%   Модель «усеченного Шеннона» TR 36.942 Annex A.1, Table A.1:
%   SE = kappa*log2(1+SINR), kappa = 0.6 (DL) / 0.4 (UL), SINR_min = -10 дБ.
% TODO: обратная усеченная формула Шеннона, ф-ла (4) методички.
%       kappa = 0.6 (DL) / 0.4 (UL); не ниже -10 дБ.
error('Функция required_sinr еще не написана');
end
