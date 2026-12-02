function g = sector_gain(phi, theta, tilt, gmax)
%SECTOR_GAIN  3D-диаграмма сектора TR 36.814 Table A.2.1.1-2 (дБи):
%   phi3dB = 70 град, Am = 25 дБ, theta3dB = 10 град, SLAv = 20 дБ.
ah = -min(12*(phi/70).^2, 25);
av = -min(12*((theta - tilt)/10).^2, 20);
g = gmax - min(-(ah + av), 25);
end
