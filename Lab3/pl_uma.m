function pl = pl_uma(d2d, fc, hBS, hUT)
%PL_UMA  TR 38.901 UMa NLOS, табл. 7 (дистанция в метрах, fc в ГГц).
c = 3e8;
d3d = hypot(d2d, hBS-hUT);
dBP = 4*(hBS-1)*(hUT-1)*fc*1e9/c;
los1 = 28 + 22*log10(d3d) + 20*log10(fc);
los2 = 28 + 40*log10(d3d) + 20*log10(fc) - ...
       9*log10(dBP^2 + (hBS-hUT)^2);
los = los1;
los(d2d > dBP) = los2(d2d > dBP);
nlos = 13.54 + 39.08*log10(d3d) + 20*log10(fc) - 0.6*(hUT-1.5);
pl = max(los, nlos);
end
