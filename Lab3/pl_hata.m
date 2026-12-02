function pl = pl_hata(d2d, fMHz, hBS, hUT, env)
%PL_HATA  Формула (11), расстояние d2d в м, частота в МГц.
if fMHz <= 1500
    A = 69.55; B = 26.16; cM = 0;
else
    A = 46.3; B = 33.9;
    cM = 0;
    if strcmpi(env,'dense'), cM = 3; end
end
a = (1.1*log10(fMHz)-0.7)*hUT - (1.56*log10(fMHz)-0.8);
pl = A + B*log10(fMHz) - 13.82*log10(hBS) - a + ...
     (44.9 - 6.55*log10(hBS))*log10(d2d/1000) + cM;
if strcmpi(env,'suburban')
    pl = pl - 2*log10(fMHz/28)^2 - 5.4;
elseif strcmpi(env,'rural')
    pl = pl - 4.78*log10(fMHz)^2 + 18.33*log10(fMHz) - 40.94;
elseif ~strcmpi(env,'dense') && ~strcmpi(env,'urban')
    error('Класс должен быть dense, urban, suburban либо rural.');
end
end
