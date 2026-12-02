function snr = required_sinr(se, link)
%REQUIRED_SINR  Обратная усеченная формула Шеннона (4), дБ.
if strcmpi(link,'DL'), kappa = 0.6;
elseif strcmpi(link,'UL'), kappa = 0.4;
else, error('Направление должно быть DL или UL.'); end
snr = max(10*log10(2.^(se./kappa) - 1), -10);
end
