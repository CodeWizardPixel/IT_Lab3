function summary = lab3_part7(L, V)
%LAB3_PART7 Расчёт покрытия NR n41 в районе Бироута в MATLAB.
if nargin == 0
    [L, V] = pokhara_nr_parameters();
end
assert(nargin ~= 1, 'Передайте оба набора параметров L и V.');
folder = fileparts(mfilename('fullpath'));
partFolder = fullfile(folder, '..', 'part7_birauta');
out = fullfile(partFolder, 'matlab_results');
if ~isfolder(out), mkdir(out); end
district = jsondecode(fileread(fullfile(folder, 'birauta.json')));
lat0 = district.latitude;
lon0 = district.longitude;
k = district.terrain_class;
step = district.step_m;
halfWidth = district.half_width_m;
hUE = district.receiver_height_m;

C = morph_classes();
c = C(k);
hBS = c.hBS;
pHL = [V.pHL 0 0];
dl = link_budget(L, 'DL', V.rDL, L.nRB, -10*log10(1-V.etaDL));
ul = ul_best_nrb(L, V.rUL, -10*log10(1-V.etaUL));
marginDL = margin_mix(L.fDL, pHL(k), c.sf, V.pEdge, c.indoor);
marginUL = margin_mix(L.fUL, pHL(k), c.sf, V.pEdge, c.indoor);
maplUL = ul.hw - marginUL;
radius = min(cell_range(c, dl.hw-marginDL, L.fDL), cell_range(c, maplUL, L.fUL));
isd = 1.5*radius;
xy = hex_sites(isd, 1);
siteLat = lat0 + xy(:,2)/111320;
siteLon = lon0 + xy(:,1)/(111320*cosd(lat0));
boxLat = lat0 + [-halfWidth halfWidth]/111320;
boxLon = lon0 + [-halfWidth halfWidth]/(111320*cosd(lat0));
tilt = atand((hBS-hUE)/(0.7*isd/sqrt(3)));
azimuths = [30 150 270];
powerLimits = [-125 -45];
sinrLimits = [-5 25];

%% 7.1 Собственная модель RMa NLOS
grid = -halfWidth+step/2:step:halfWidth-step/2;
[x, y] = meshgrid(grid);
lat = lat0 + y(:)/111320;
lon = lon0 + x(:)/(111320*cosd(lat0));
rx = zeros(numel(x), numel(azimuths)*size(xy,1));
ulMargin = rx;
pRB = L.pBS-10*log10(L.nRB);
gInt = 8+10*log10(L.nElem/L.nTx);
beamGain = 10*log10(L.nTx/2);
for site = 1:size(xy,1)
    dx = x(:)-xy(site,1);
    dy = y(:)-xy(site,2);
    d = max(hypot(dx,dy),10);
    az = atan2d(dy,dx);
    th = atand((hBS-hUE)./d);
    g = sector_gain(mod(az-azimuths+180,360)-180, th, tilt, 0);
    columns = (site-1)*numel(azimuths)+(1:numel(azimuths));
    rx(:,columns) = pRB+gInt+g-path_loss(c,d,L.fDL);
    ulMargin(:,columns) = maplUL+g-path_loss(c,d,L.fUL);
end
[best, serving] = max(rx,[],2);
chosen = sub2ind(size(rx),(1:numel(best))',serving);
ulServing = ulMargin(chosen);
power = best+beamGain;
noiseDBm = -174+L.nfUE+10*log10(12*L.scs*1e3);
interference = V.etaDL*(sum(10.^(rx/10),2)-10.^(best/10));
sinrDL = power-10*log10(max(interference,0)+10^(noiseDBm/10));
dlOK = sinrDL >= dl.sinr;
both = dlOK & (ulServing >= 0);
pointArea = step^2/1e6;
service = double(dlOK)+double(both);

writetable(table(lat,lon,power,sinrDL,ulServing,dlOK,both, ...
    'VariableNames',{'Latitude','Longitude','PowerDBmPerRB','SinrDLDB', ...
                     'ULMarginDB','DLCovered','BothCovered'}), fullfile(out,'coverage_grid.csv'));
plotMap(lat,lon,power,siteLat,siteLon,boxLat,boxLon,powerLimits, ...
        'Мощность DL, дБм/RB',fullfile(out,'rma_power.png'));
plotMap(lat,lon,sinrDL,siteLat,siteLon,boxLat,boxLon,sinrLimits, ...
        'SINR DL, дБ',fullfile(out,'rma_sinr.png'));
plotMap(lat,lon,service,siteLat,siteLon,boxLat,boxLon,[-.5 2.5], ...
        'Двустороннее покрытие',fullfile(out,'rma_service.png'), ...
        {'Вне связи','Только DL','DL и UL'});

summary = struct('matlabRelease',version('-release'),'status','rma', ...
    'sites',size(xy,1),'gridPoints',numel(x),'districtAreaKm2',pointArea*numel(x), ...
    'isdM',isd,'radiusM',radius,'sinrThresholdDLdB',dl.sinr,'maplULdB',maplUL, ...
    'dlPoints',nnz(dlOK),'bothPoints',nnz(both), ...
    'dlAreaKm2',pointArea*nnz(dlOK),'bothAreaKm2',pointArea*nnz(both), ...
    'dlPercent',100*mean(dlOK),'bothPercent',100*mean(both));
writelines(jsonencode(summary,'PrettyPrint',true),fullfile(out,'summary.json'));
fprintf('DL %.3f км^2 (%.2f %%); DL и UL %.3f км^2 (%.2f %%).\n', ...
        summary.dlAreaKm2,summary.dlPercent,summary.bothAreaKm2,summary.bothPercent);

%% 7.2 Close-in по UMa NLOS
d = [100 2000];
slant = hypot(d,hBS-hUE);
pl = pl_uma(d,L.fDL,hBS,hUE);
alpha = diff(pl)/(10*log10(slant(2)/slant(1)));
fspl1m = 20*log10(4*pi*L.fDL*1e9/3e8);
d0 = 10^((pl(1)-fspl1m-10*alpha*log10(slant(1)))/(20-10*alpha));
pmCI = propagationModel('close-in','ReferenceDistance',d0, ...
                        'PathLossExponent',alpha,'Sigma',1e-6);
az = -180:180;
el = -90:90;
[AZ, EL] = meshgrid(az,el);
ant = phased.CustomAntennaElement('AzimuthAngles',az,'ElevationAngles',el, ...
    'MagnitudePattern',sector_gain(AZ,-EL,tilt,0));
txs = txsite('Latitude',repelem(siteLat',numel(azimuths)), ...
             'Longitude',repelem(siteLon',numel(azimuths)), ...
             'AntennaHeight',hBS,'Antenna',ant, ...
             'AntennaAngle',repmat(azimuths,1,numel(siteLat)), ...
             'TransmitterFrequency',L.fDL*1e9,'TransmitterPower',10^((pRB-30)/10));
options = {'ReceiverGain',10*log10(L.nUErx/2),'ReceiverAntennaHeight',hUE, ...
           'MaxRange',ceil((sqrt(2)*halfWidth+isd)/step)*step,'Resolution',step};
siteViewerMaps(txs,pmCI,'none','Close-in','close_in',options,noiseDBm, ...
               siteLat,siteLon,boxLat,boxLon,powerLimits,sinrLimits,out);
summary.closeInExponent = alpha;
summary.closeInReferenceM = d0;
summary.status = 'close_in';
writelines(jsonencode(summary,'PrettyPrint',true),fullfile(out,'summary.json'));

%% 7.3 Longley-Rice с рельефом GMTED2010
pmLR = propagationModel('longley-rice');
lrViewer = siteViewerMaps(txs,pmLR,'gmted2010','Longley-Rice','longley_rice', ...
    options,noiseDBm,siteLat,siteLon,boxLat,boxLon,powerLimits,sinrLimits,out);
summary.status = 'longley_rice';
writelines(jsonencode(summary,'PrettyPrint',true),fullfile(out,'summary.json'));

%% 7.4 Трассировка лучей по контурам зданий Бироуты
osmFile = fullfile(partFolder,'birauta_quarter.osm');
assert(isfile(osmFile),'Не найден файл контуров зданий birauta_quarter.osm.');
rtViewer = siteviewer('Name','Бироута: трассировка лучей','Basemap','openstreetmap', ...
                      'Buildings',osmFile,'Terrain','none');
pmRT = propagationModel('raytracing','MaxNumReflections',2);
[xq,yq] = meshgrid(-120:20:120);
dq = hypot(xq(:),yq(:));
latQ = lat0+yq(:)/111320;
lonQ = lon0+xq(:)/(111320*cosd(lat0));
valid = dq > 0;
receivers = rxsite('Latitude',latQ(valid)','Longitude',lonQ(valid)','AntennaHeight',hUE);
transmitter = txsite('Latitude',lat0,'Longitude',lon0,'AntennaHeight',hBS, ...
                     'TransmitterFrequency',L.fDL*1e9);
losses = pathloss(pmRT,receivers,transmitter,'Map',rtViewer);
if iscell(losses)
    losses = cellfun(@(v) min([reshape(v(isfinite(v)),[],1); Inf]),losses);
end
plRT = nan(size(dq));
plRT(valid) = losses(:);
plUMa = pl_uma(dq,L.fDL,hBS,hUE);
plLR = nan(size(dq));
terrainLoss = pathloss(pmLR,receivers,transmitter,'Map',lrViewer);
plLR(valid) = terrainLoss(:);
found = isfinite(plRT);
delta = plRT - plUMa;
writetable(table(latQ,lonQ,dq,plUMa,plLR,plRT,found,delta, ...
    'VariableNames',{'Latitude','Longitude','DistanceM','UMaDB','LongleyRiceDB', ...
                     'RayTracingDB','RayFound','RayMinusUMaDB'}), ...
    fullfile(out,'quarter_paths.csv'));
halfQ = 130;
plotMap(latQ,lonQ,delta,lat0,lon0,lat0+[-halfQ halfQ]/111320, ...
        lon0+[-halfQ halfQ]/(111320*cosd(lat0)),[-45 10], ...
        'Трассировка минус UMa NLOS, дБ',fullfile(out,'ray_minus_uma.png'));
show(transmitter,'Map',rtViewer);
if any(found)
    raytrace(transmitter,receivers(find(found(valid),1)),pmRT,'Map',rtViewer);
end
summary.rayTestPoints = nnz(valid);
summary.rayFoundPoints = nnz(found);
summary.rayMinusUMaMedianDB = median(delta(found));
summary.rayMinusLongleyRiceMedianDB = median(plRT(found)-plLR(found),'omitnan');
summary.status = 'complete';
writelines(jsonencode(summary,'PrettyPrint',true),fullfile(out,'summary.json'));
fprintf('Результаты MATLAB: %s\n',out);
end


function powerViewer = siteViewerMaps(txs, model, terrain, label, prefix, options, noiseDBm, ...
                                    siteLat, siteLon, boxLat, boxLon, powerLimits, sinrLimits, out)
powerViewer = siteviewer('Name',[label ' - мощность'],'Basemap','openstreetmap','Terrain',terrain);
pdPower = coverage(txs,model,'Map',powerViewer,options{:});
contour(pdPower,'Map',powerViewer,'Type','power','ColorLimits',powerLimits);
show(txs,'Map',powerViewer);
[power, lat, lon] = getDataVariable(pdPower,'Power');
plotMap(lat,lon,power,siteLat,siteLon,boxLat,boxLon,powerLimits, ...
        [label ': мощность DL, дБм/RB'],fullfile(out,[prefix '_power.png']));
writetable(table(lat,lon,power,'VariableNames',{'Latitude','Longitude','PowerDBmPerRB'}), ...
           fullfile(out,[prefix '_power.csv']));

sinrViewer = siteviewer('Name',[label ' - SINR'],'Basemap','openstreetmap','Terrain',terrain);
pdSinr = sinr(txs,model,'Map',sinrViewer,'ReceiverNoisePower',noiseDBm,options{:});
contour(pdSinr,'Map',sinrViewer,'Type','sinr','ColorLimits',sinrLimits);
show(txs,'Map',sinrViewer);
[sinrDB, lat, lon] = getDataVariable(pdSinr,'SINR');
plotMap(lat,lon,sinrDB,siteLat,siteLon,boxLat,boxLon,sinrLimits, ...
        [label ': SINR DL, дБ'],fullfile(out,[prefix '_sinr.png']));
writetable(table(lat,lon,sinrDB,'VariableNames',{'Latitude','Longitude','SinrDLDB'}), ...
           fullfile(out,[prefix '_sinr.csv']));
end


function plotMap(lat,lon,values,siteLat,siteLon,boxLat,boxLon,scale,label,file,classes)
fig = figure('Name',label,'Color','white');
ax = geoaxes(fig);
try
    geobasemap(ax,'streets');
catch
    geobasemap(ax,'none');
end
geoscatter(ax,lat(:),lon(:),11,values(:),'filled');
hold(ax,'on');
geoscatter(ax,siteLat,siteLon,40,'k','^','filled');
geolimits(ax,boxLat,boxLon);
clim(ax,scale);
cb = colorbar(ax);
if nargin == 11
    colormap(ax,[.87 .85 .82; .43 .67 .78; .15 .47 .32]);
    cb.Ticks = 0:2;
    cb.TickLabels = classes;
end
title(ax,label);
drawnow;
exportgraphics(fig,file,'Resolution',250);
end
