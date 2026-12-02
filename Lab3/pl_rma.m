function pl = pl_rma(d2d, fc, hBS, hUT, h, W)
%PL_RMA  TR 38.901 RMa NLOS, табл. 7 (fc в ГГц, длины в метрах).
c = 3e8;
d3d = hypot(d2d, hBS-hUT);
dBP = 2*pi*hBS*hUT*fc*1e9/c;
los1 = @(d) 20*log10(40*pi*d*fc/3) + ...
        min(0.03*h^1.72,10).*log10(d) - min(0.044*h^1.72,14.77) + ...
        0.002*log10(h)*d;
los = los1(d3d);
idx = d2d > dBP;
if any(idx(:))
    atBP = los1(hypot(dBP, hBS-hUT));
    los(idx) = atBP + 40*log10(d3d(idx)/dBP);
end
nlos = 161.04 - 7.1*log10(W) + 7.5*log10(h) - ...
       (24.37-3.7*(h/hBS)^2)*log10(hBS) + ...
       (43.42-3.1*log10(hBS))*(log10(d3d)-3) + ...
       20*log10(fc) - (3.2*(log10(11.75*hUT))^2-4.97);
pl = max(los,nlos);
end
