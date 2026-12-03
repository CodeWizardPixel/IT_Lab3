%% ЛР3. Радиочастотное планирование LTE и 5G NR - главный скрипт
% Выполняйте по секциям (Ctrl+Enter). Функции лежат в этой же папке.
% Сначала добейтесь, чтобы test_example выдавал OK, затем введите параметры своего варианта.

%% 0. Проверка функций на сквозном примере
test_example                      % все строки должны быть OK

%% 1. Паспорт слоя (заполните по спецификациям 3GPP, табл. «Источники параметров»)
L = struct();
plotDir = fileparts(mfilename('fullpath'));
if isempty(plotDir), plotDir = pwd; end
L.tech     = 'NR';
L.duplex   = 'TDD';
L.fDL      = 2.600;
L.fUL      = 2.600;
L.bw       = 80;
L.scs      = 30;
L.nRB      = 217;
L.pattern  = 'DDDSU';
L.slotFormat = 32;
L.nTx      = 64;
L.nElem    = 128;
L.pBS      = 44 + 10*log10(L.bw/20);   % AAU: TR 37.910; пассивная панель: 46 + 10lg(B/10)
L.pUE = 23; L.nUErx = 4; L.nfBS = 5; L.nfUE = 7; L.lossBS = 3; L.lossUE = 1;   % nUErx: 2 для LTE, 4 для NR
L.thrMaxDL = 7.4063; L.thrMaxUL = 5.5547;   % NR: TS 38.214, табл. 5.1.3.1-2 / 5.1.3.1-1; LTE: 4.4 / 2.0 (TR 36.942, табл. A.1)

V = struct('rDL', 25e6, 'rUL', 1e6, 'pEdge', 0.90, 'etaDL', 0.50, 'etaUL', 0.40, 'pHL', [0.30 0.10]);   % из табл. вариантов

[fdl, ful] = frame_fraction(L);
fprintf('Доли кадра: DL %.3f, UL %.3f\n', fdl, ful);
nLayers = min(L.nTx, L.nUErx);    % число слоев DL: не больше антенн станции и терминала
if strcmp(L.tech, 'NR')
    fprintf('Пик DL %.0f Мбит/с (%d слоя, 256QAM), пик UL %.1f Мбит/с\n', ...
            peak_rate_nr(L.nRB, L.scs, nLayers, 8, fdl, 'DL'), nLayers, peak_rate_nr(L.nRB, L.scs, 1, 6, ful, 'UL'));
else
    [pDL, pUL] = peak_rate_lte(L.nRB, nLayers, fdl, ful);
    fprintf('Пик DL %.1f Мбит/с (%d слоя, 64QAM), пик UL %.1f Мбит/с\n', pDL, nLayers, pUL);
end
if strcmp(L.tech, 'NR') && exist('nrTBS', 'file') == 2      % проверка размера блока (5G Toolbox)
    tbs = nrTBS("256QAM", nLayers, L.nRB, 12*14 - 12, 948/1024);
    fprintf('nrTBS: %d бит на слот -> %.0f Мбит/с при непрерывной передаче\n', tbs, tbs*2^log2(L.scs/15)*1e3/1e6);
end

%% 2. Бюджет канала связи
imDL = -10*log10(1 - V.etaDL); imUL = -10*log10(1 - V.etaUL);
dl = link_budget(L, 'DL', V.rDL, L.nRB, imDL);
[ul, hwUL] = ul_best_nrb(L, V.rUL, imUL);
fprintf('DL: SE %.3f, SINR %.2f дБ, бюджет %.2f дБ\n', dl.se, dl.sinr, dl.hw);
fprintf('UL: N_RB %d, SE %.3f, SINR %.2f дБ, бюджет %.2f дБ\n', ul.nRB, ul.se, ul.sinr, ul.hw);

fig1 = figure('Name', 'График 1', 'Visible', 'on');
yyaxis left;  plot(1:L.nRB, hwUL, 'LineWidth', 1.2); hold on;
plot(ul.nRB, ul.hw, 'o'); yline(max(hwUL) - 0.5, '--'); ylabel('Аппаратный бюджет UL, дБ');
s = zeros(1, L.nRB);
for n = 1:L.nRB, b = link_budget(L, 'UL', V.rUL, n, imUL); s(n) = b.sinr; end
yyaxis right; plot(1:L.nRB, s); ylabel('Требуемое SINR, дБ');
xlabel('N_{RB}'); grid on;
drawnow;
gca.Toolbar.Visible = 'off';
exportgraphics(fig1, fullfile(plotDir, 'grafik_1.png'), 'Resolution', 300);

% 2.2 Балансировка: скорость DL, при которой бюджеты DL и UL равны
rMaxDL = L.thrMaxDL * L.nRB * 12 * L.scs * 1e3 * fdl * ...
         (1 - overhead(L.tech, 'DL'));
rBal = fzero(@(rate) dl_budget_gap(rate, L, imDL, ul.hw), ...
             [V.rDL, rMaxDL]);
fprintf('Сбалансированная скорость DL на краю: %.1f Мбит/с\n', rBal/1e6);

%% 2.3 Канальное моделирование (5G Toolbox / LTE Toolbox), методичка п. 2.3
% NR:  openExample('5g/NewRadioPDSCHThroughputExample')
%      openExample('5g/NewRadioPUSCHThroughputExample')
% LTE: lteThroughputAnalyzer
%      openExample('lte/PDSCHThroughputConformanceExample')
%      openExample('lte/PUSCHConformanceExample')
% Пороги SNR90 по графику 2.6 отчета роли C (не новый прогон моделирования).
% TDL-C, 300 нс, 5 Гц, 10 кадров; DL: 217 RB, 4x4; UL: 70 RB, 1x8.
snrSimDL = 1.00;       % PDSCH
snrSimUL = -4.55;      % PUSCH, CP-OFDM
snrSimUL_DFT = -4.10;  % PUSCH, DFT-s-OFDM

if strcmpi(L.tech, 'NR') && strcmpi(L.duplex, 'TDD') && ...
        L.nRB == 217 && L.scs == 30 && abs(L.fDL - 2.6) < 1e-6
    snr90 = [snrSimDL snrSimUL snrSimUL_DFT];
    sinrCalc = [dl.sinr ul.sinr ul.sinr];
    hwCalc = [dl.hw ul.hw ul.hw];
    hw90 = hwCalc + sinrCalc - snr90;

    classes90 = morph_classes();
    urban90 = classes90(2);
    marginDL90 = margin_mix(L.fDL, V.pHL(2), urban90.sf, ...
                           V.pEdge, urban90.indoor);
    marginUL90 = margin_mix(L.fUL, V.pHL(2), urban90.sf, ...
                           V.pEdge, urban90.indoor);
    mapl90 = hw90 - [marginDL90 marginUL90 marginUL90];
    radius90 = [cell_range(urban90, mapl90(1), L.fDL), ...
                cell_range(urban90, mapl90(2), L.fUL), ...
                cell_range(urban90, mapl90(3), L.fUL)];

    channel90 = {'DL PDSCH', 'UL PUSCH CP-OFDM', ...
                 'UL PUSCH DFT-s-OFDM'};
    fprintf('Проверка 2.3 по порогам SNR90 из отчета:\n');
    for k = 1:numel(snr90)
        fprintf('%s: SNR90 %.2f дБ; бюджет %.2f дБ; МДП %.2f дБ; радиус UMa NLOS %.0f м\n', ...
                channel90{k}, snr90(k), hw90(k), mapl90(k), radius90(k));
    end
else
    fprintf('Пороги SNR90 роли C не применяются к текущей конфигурации слоя.\n');
end

%% 4. Радиус соты и плотность сайтов по классам
C = morph_classes(); pHL = [V.pHL 0 0];
res = table('Size', [4 6], 'VariableTypes', repmat("double", 1, 6), ...
            'VariableNames', {'margin', 'maplDL', 'maplUL', 'R', 'ISD', 'sitesPerKm2'}, ...
            'RowNames', {C.name});
for k = 1:4
    m = margin_mix(L.fUL, pHL(k), C(k).sf, V.pEdge, C(k).indoor);
    mapl = [dl.hw, ul.hw] - m;
    [~, lim] = min(mapl); f = [L.fDL L.fUL];
    R = cell_range(C(k), min(mapl), f(lim));
    res{k, :} = [m, mapl, R, 1.5*R, 1e6/site_area(R)];
end
disp(res)

% Проверка своей модели функцией nrPathLoss (5G Toolbox)
if exist('nrPathLoss', 'file') == 2
    d = logspace(log10(50), log10(5000), 60);
    cfg = nrPathLossConfig; cfg.Scenario = 'UMa';
    bs = [0; 0; 30]; ue = [d; zeros(size(d)); 1.5*ones(size(d))];
    plRef = nrPathLoss(cfg, L.fDL*1e9, false, bs, ue);
    fig4 = figure('Name', 'График 4', 'Visible', 'on'); semilogx(d, pl_uma(d, L.fDL, 30, 1.5), d, plRef, '--');
    legend('pl\_uma', 'nrPathLoss'); xlabel('d_{2D}, м'); ylabel('Потери, дБ'); grid on;
    drawnow;
    exportgraphics(fig4, fullfile(plotDir, 'grafik_4.png'), 'Resolution', 300);
else
    fprintf('График 4 пропущен: функция nrPathLoss недоступна (нужен 5G Toolbox).\n');
end

%% 5. Системное моделирование (класс «городская»)
p = struct('isd', res.ISD(2), 'fc', L.fDL, 'pBS', L.pBS, ...
           'gInt', 8 + 10*log10(L.nElem/L.nTx), ...
           'bf', 10*log10(L.nTx/2), 'nRB', L.nRB, ...
           'scs', L.scs, 'nfUE', L.nfUE, 'hBS', C(2).hBS, ...
           'indoor', 0.8, 'pHL', V.pHL(2), 'sf', C(2).sf, ...
           'load', V.etaDL, 'layers', nLayers, ...
           'thrMax', L.thrMaxDL, 'nUE', 4000, 'seed', 1);

[sinrDL, se, c] = sim_dl(p);
p.load = 1;
[sinrF, seF, cF] = sim_dl(p);
assert(isequal(c,cF), 'Сравниваемые реализации не совпадают.');

medianSINR = median(sinrDL(c));
medianSINRFull = median(sinrF(cF));
meanSE = mean(se(c));
meanSEFull = mean(seF(cF));
p5SE = quantile5(se(c));
p5SEFull = quantile5(seF(cF));

belowSINR = 100*mean(sinrDL(c) < dl.sinr);
belowSINRFull = 100*mean(sinrF(cF) < dl.sinr);
marginSim = median(sinrDL(c) - sinrF(c));
marginAnalytic = -10*log10(1 - V.etaDL);

fprintf('\n5. Системное моделирование, %d абонентов\n', p.nUE);
fprintf('Нагрузка %.0f%%: медиана SINR %.2f дБ; средняя SE %.2f; 5%%-SE %.2f\n', ...
        100*V.etaDL, medianSINR, meanSE, p5SE);
fprintf('Полная нагрузка: медиана SINR %.2f дБ; средняя SE %.2f; 5%%-SE %.2f\n', ...
        medianSINRFull, meanSEFull, p5SEFull);
fprintf('SINR < %.2f дБ: %.2f%% (нагрузка варианта), %.2f%% (полная)\n', ...
        dl.sinr, belowSINR, belowSINRFull);
fprintf('Ожидаемая доля на краю соты: %.1f%% (не то же, что все абоненты)\n', ...
        100*(1-V.pEdge));
fprintf('Запас на помехи: модель %.2f дБ, формула (7) %.2f дБ\n', ...
        marginSim, marginAnalytic);

fig5 = figure('Name', 'График 5', 'Visible', 'on');
subplot(1,2,1);
cdfplot_(sinrDL(c)); hold on;
cdfplot_(sinrF(cF));
xlabel('SINR, дБ');
legend('Нагрузка варианта', 'Полная нагрузка', 'Location', 'best');

subplot(1,2,2);
cdfplot_(se(c)); hold on;
cdfplot_(seF(cF));
xlabel('SE, бит/с/Гц');
legend('Нагрузка варианта', 'Полная нагрузка', 'Location', 'best');
drawnow;
exportgraphics(fig5, fullfile(plotDir, 'grafik_5.png'), 'Resolution', 300);

% Таблица 10 методички: NR 32T MU-MIMO (DL 11-13), IMT-2020 (DL 7.8).
% Для UL используем консервативный ориентир LTE 1x4 (1.103 бит/с/Гц).
% Это сравнение, а не измеренная скорость 5G NR UL.
% SU-MIMO учтено в sim_dl, MU-MIMO не моделируется: K_MU = 1.
K_MU = 1;
seULRef = 1.103;
w = L.nRB*12*L.scs*1e3;
capCell = meanSE*w*fdl*(1-overhead(L.tech,'DL'))*K_MU/1e6;
capCellFull = meanSEFull*w*fdl*(1-overhead(L.tech,'DL'))*K_MU/1e6;
capCellUL = seULRef*w*ful*(1-overhead(L.tech,'UL'))/1e6;

fprintf('Сравнение: SE DL при полной нагрузке %.2f; NR 32T 11-13 бит/с/Гц\n', ...
        meanSEFull);
fprintf('Пропускная способность соты DL: %.1f (полная %.1f) Мбит/с\n', ...
        capCell, capCellFull);
fprintf('Пропускная способность сайта DL: %.1f (полная %.1f) Мбит/с\n', ...
        3*capCell, 3*capCellFull);
fprintf('Оценка UL по таблице 10 (SE %.3f): сота %.1f, сайт %.1f Мбит/с\n', ...
        seULRef, capCellUL, 3*capCellUL);

%% 6. Модель трафика и емкость сети
% Площади и население по сетке region_osm.py, табл. 17 методички.
gridFile = fullfile(plotDir,'..','pokhara_grid.csv');
if ~isfile(gridFile)
    error('Не найден pokhara_grid.csv в корне репозитория. Сначала выполните region_osm.py.');
end
gridTable = readtable(gridFile);
assert(all(ismember({'area_km2','far','bcr','floors','cls'}, ...
    gridTable.Properties.VariableNames)),'Неверные столбцы pokhara_grid.csv.');
assert(all(ismember(gridTable.cls,1:4)) && all(isfinite(gridTable.far)) && ...
    all(gridTable.area_km2 > 0),'Некорректные данные сетки OSM.');
areaKm2 = accumarray(gridTable.cls,gridTable.area_km2,[4 1],@sum,0)';
floorAreaKm2 = accumarray(gridTable.cls, ...
    gridTable.area_km2.*gridTable.far,[4 1],@sum,0)';
assert(abs(sum(areaKm2)-464.05) < 0.1,'Не совпадает площадь границы Покхары.');
assert(sum(floorAreaKm2)>0,'Не найдена застройка для оценки населения.');
populationTotal = 513504;
population = round(populationTotal*floorAreaKm2/sum(floorAreaKm2));
[~,imax] = max(floorAreaKm2);
population(imax) = population(imax) + populationTotal - sum(population);
fprintf('OSM: %d квадратов, площадь %.2f км^2, классы %s км^2\n', ...
    height(gridTable),sum(areaKm2),mat2str(round(areaKm2*100)/100));
fprintf('Население по площади этажей: %s, всего %d\n', ...
    mat2str(population),sum(population));

% NTA, сентябрь 2026: 4G Ncell / 4G страны / население страны.
nNcell4G = 12143991;
nNepal4G = 26858267;
nNepalPop = 29164578;
operatorShare = nNcell4G/nNepal4G;
penetration = nNepal4G/nNepalPop;
activeK = population*operatorShare*penetration;

% Потребление в Непале по данным ITU (2026), прогноз Ericsson для
% региона Индия/Непал/Бутан. Доли ЧНН и DL из разд. 1.13 методички.
vMonth = 17.6;           % ГБ/мес на абонента в 2026 г.
growth = 0.11;           % ежегодный рост трафика на абонента
kBusy = 0.08;            % доля суточного трафика в ЧНН
kDL = 0.90;
days = 30;
u = 0.70;                % допустимая загрузка сети
vMonth5 = vMonth*(1+growth)^5;

rAb = vMonth*8e9*kBusy*kDL/(days*3600)/1e6;  % Мбит/с
rAb5 = rAb*(1+growth)^5;
demandK = activeK*rAb;
demandK5 = activeK*rAb5;
densityK = zeros(1,4);
densityK(areaKm2>0) = demandK(areaKm2>0)./areaKm2(areaKm2>0);

subscribersByClass = round(activeK);
[~,imax] = max(activeK);
subscribersByClass(imax) = subscribersByClass(imax) + round(sum(activeK)) - sum(subscribersByClass);
trafficTable = table({C.name}', areaKm2', population', subscribersByClass', ...
    demandK', densityK', ...
    'VariableNames', {'Class','AreaKm2','Population','Subscribers', ...
                      'LoadDL_Mbps','LoadDL_MbpsPerKm2'});
disp(trafficTable)
fprintf('Абонентов оператора: %.0f; в ЧНН %.4f Мбит/с на абонента\n', ...
        sum(activeK), rAb);
fprintf('Трафик DL: %.1f Мбит/с в 2026 г., %.1f Мбит/с в 2031 г.\n', ...
        sum(demandK), sum(demandK5));
fprintf('Месячный трафик: %.2f -> %.2f ГБ за 5 лет\n', vMonth, vMonth5);

% Два LTE-слоя варианта 9: для A используется SE из раздела 5 отчета,
% для B до получения результатов исполнителя - оценка по табл. 10.
LA = L;
LA.tech = 'LTE'; LA.duplex = 'FDD';
LA.fDL = 0.9425; LA.fUL = 0.8975; LA.bw = 10;
LA.scs = 15; LA.nRB = 50; LA.nTx = 4; LA.nElem = 32;
LA.nUErx = 2; LA.pBS = 46 + 10*log10(LA.bw/10);
LA.thrMaxDL = 4.4; LA.thrMaxUL = 2.0;

LB = LA;
LB.fDL = 2.655; LB.fUL = 2.535; LB.bw = 15;
LB.nRB = 75; LB.pBS = 46 + 10*log10(LB.bw/10);

layer = {LA, LB, L};
layerName = {'A LTE B8'; 'B LTE B7'; 'C NR n41'};
rDLlayer = [3e6 6e6 V.rDL];
rULlayer = [512e3 512e3 V.rUL];

% LTE B8: SE = 3.48 из отчета; LTE B7: оценка 1.69 по табл. 10.
% NR n41: результат моделирования в разделе 5.
seDL = [3.48 1.69 meanSE];
capDL = zeros(3,1);
Ncover = zeros(3,4);
for j = 1:3
    Lj = layer{j};
    [fd, ~] = frame_fraction(Lj);
    capDL(j) = seDL(j)*Lj.nRB*12*Lj.scs*1e3*fd* ...
               (1-overhead(Lj.tech,'DL'))/1e6;
    if j == 3
        Ncover(j,:) = ceil(areaKm2.*res.sitesPerKm2');
    else
        bjDL = link_budget(Lj,'DL',rDLlayer(j),Lj.nRB,imDL);
        bjUL = ul_best_nrb(Lj,rULlayer(j),imUL);
        for k = 1:4
            if areaKm2(k) == 0
                continue;
            end
            mDL = margin_mix(Lj.fDL,pHL(k),C(k).sf,V.pEdge,C(k).indoor);
            mUL = margin_mix(Lj.fUL,pHL(k),C(k).sf,V.pEdge,C(k).indoor);
            maplDL = bjDL.hw-mDL;
            maplUL = bjUL.hw-mUL;
            if maplDL <= maplUL
                fLimit = Lj.fDL; mapl = maplDL;
            else
                fLimit = Lj.fUL; mapl = maplUL;
            end
            Rlayer = cell_range(C(k),mapl,fLimit);
            Ncover(j,k) = ceil(areaKm2(k)*1e6/site_area(Rlayer));
        end
    end
end

Ncapacity = ceil(demandK./(u*3*capDL));
Ncapacity5 = ceil(demandK5./(u*3*capDL));
Ntotal = max(Ncover,Ncapacity);
Ntotal5 = max(Ncover,Ncapacity5);
vSwitch = nan(3,4);
yearsSwitch = nan(3,4);
for j = 1:3
    for k = 1:4
        if demandK(k) > 0
            vSwitch(j,k) = vMonth*u*3*capDL(j)*Ncover(j,k)/demandK(k);
            yearsSwitch(j,k) = max(0,log(vSwitch(j,k)/vMonth)/log(1+growth));
        end
    end
end

role = repelem(string(layerName),4);
cls = repmat(string({C.name})',3,1);
coverageSites = reshape(Ncover',[],1);
capacitySites = reshape(Ncapacity',[],1);
capacitySites5 = reshape(Ncapacity5',[],1);
neededSites = reshape(Ntotal',[],1);
neededSites5 = reshape(Ntotal5',[],1);
switchGB = reshape(vSwitch',[],1);
switchYears = reshape(yearsSwitch',[],1);
capacityTable = table(role,cls,coverageSites,capacitySites,neededSites, ...
    capacitySites5,neededSites5,switchGB,switchYears, ...
    'VariableNames',{'Layer','Class','ByCoverage','ByCapacity2026', ...
    'Total2026','ByCapacity2031','Total2031', ...
    'SwitchGBperMonth','SwitchYears'});
disp(capacityTable)
fprintf('Пропускная способность соты DL A/B/C, Мбит/с: %.1f / %.1f / %.1f\n',capDL);
fprintf('Число сайтов A/B/C по покрытию: %s\n',mat2str(sum(Ncover,2)'));
fprintf('Число сайтов A/B/C по емкости (2026): %s\n',mat2str(sum(Ncapacity,2)'));
fprintf('Итог A/B/C (2026): %s, прогноз 2031: %s\n', ...
        mat2str(sum(Ntotal,2)'),mat2str(sum(Ntotal5,2)'));
fprintf('Слой A: SE DL = 3.48 из отчета; слой B: предварительная SE = 1.69, нужны результаты роли B.\n');

%% 7.1 Карта SINR DL по собственной модели (график 6)
% Поэтапная проверка штатного Site Viewer.
runSiteViewerCoverage = true;
nativeOnlyTest = true;      % остановиться перед Longley-Rice и трассировкой OSM
nativeSiteRings = 1;       % 1: 7 сайтов; 2: 19 сайтов; 3: 37 сайтов
nativeShowCoverage = false; % сначала SINR, затем включить coverage
nativeBasemap = 'darkwater'; % локальная подложка; затем можно 'openstreetmap'
nativeMapRange = 450;      % дальность расчёта от каждого сектора, м
nativeResolution = 150;    % разрешение штатной карты, м

% Покхара, Zero KM: квадрат 2 x 2 км, площадь 4 км^2.
lat0 = 28.212840;
lon0 = 83.975398;
isd = res.ISD(2);
hBS = C(2).hBS;
xy = hex_sites(isd,3);
mapStep = 40;              % шаг 20-50 м по методичке
xBounds = [-1000 1000];
yBounds = [-1000 1000];
xMap = xBounds(1):mapStep:xBounds(2);
yMap = yBounds(1):mapStep:yBounds(2);
[gx,gy] = meshgrid(xMap,yMap);
fprintf('Площадь района %.2f км^2, шаг X %.1f м, Y %.1f м, сайтов %d\n', ...
    diff(xBounds)*diff(yBounds)/1e6,xMap(2)-xMap(1),yMap(2)-yMap(1),size(xy,1));
tilt = atand((hBS-1.5)/(0.7*isd/sqrt(3)));
rx = -inf(numel(gx),3*size(xy,1));
j = 0;
pRB = L.pBS-10*log10(L.nRB);
for site = 1:size(xy,1)
    d = hypot(gx(:)-xy(site,1),gy(:)-xy(site,2));
    az = atan2d(gy(:)-xy(site,2),gx(:)-xy(site,1));
    th = atand((hBS-1.5)./max(d,10));
    for azSector = [30 150 270]
        j = j+1;
        rx(:,j) = pRB+sector_gain(mod(az-azSector+180,360)-180, ...
            th,tilt,p.gInt)-pl_uma(d,L.fDL,hBS,1.5);
    end
end
[best,~] = max(rx,[],2);
rxMw = 10.^(rx/10);
signalMw = 10.^(best/10);
interferenceMw = V.etaDL*(sum(rxMw,2)-signalMw);
noiseMw = 10^((-174+L.nfUE+10*log10(12*L.scs*1e3))/10);
sinrMap = best+p.bf-10*log10(max(interferenceMw,0)+noiseMw);
powerMap = best+p.bf;
lat = lat0+gy(:)/111320;
lon = lon0+gx(:)./(111320*cosd(lat0));
powerLimits = [-125 -45];
sinrLimits = [-5 25];

fig6power = figure('Name','Мощность DL UMa','Visible','on');
ax6power = geoaxes(fig6power);
try, geobasemap(ax6power,'streets'); catch, geobasemap(ax6power,'none'); end
geoscatter(ax6power,lat,lon,8,powerMap,'filled','MarkerFaceAlpha',0.55);
hold(ax6power,'on');
geoscatter(ax6power,lat0+xy(:,2)/111320, ...
    lon0+xy(:,1)/(111320*cosd(lat0)),40,'k','^','filled');
geolimits(ax6power,[min(lat) max(lat)],[min(lon) max(lon)]);
clim(ax6power,powerLimits);
colorbar(ax6power);
ax6power.Toolbar.Visible = 'off';
title(ax6power,'Мощность лучшего сектора DL, дБм/RB');
drawnow;
exportgraphics(fig6power,fullfile(plotDir,'grafik_6_power.png'),'Resolution',300);

fig6 = figure('Name','График 6','Visible','on');
map6 = geoaxes(fig6);
try
    geobasemap(map6,'streets');
catch
    geobasemap(map6,'none');
end
geoscatter(map6,lat,lon,8,sinrMap,'filled','MarkerFaceAlpha',0.55);
hold(map6,'on');
geoscatter(map6,lat0+xy(:,2)/111320, ...
    lon0+xy(:,1)/(111320*cosd(lat0)),40,'k','^','filled');
geolimits(map6,[min(lat) max(lat)],[min(lon) max(lon)]);
clim(map6,sinrLimits);
colorbar(map6);
map6.Toolbar.Visible = 'off';
title(map6,'SINR DL, дБ');
drawnow;
exportgraphics(fig6,fullfile(plotDir,'grafik_6.png'),'Resolution',300);
fprintf('График 6: %d сайтов, %d точек; SINR медиана %.2f дБ; выше порога %.1f %%\n', ...
    size(xy,1),numel(sinrMap),median(sinrMap),100*mean(sinrMap>=dl.sinr));

%% 7.2 Карта SINR DL по модели close-in (график 7)
% Аппроксимация UMa NLOS на расстояниях 100 и 1000 м.
d1 = 100;
d2 = 1000;
hUE = 1.5;
d3d1 = hypot(d1,hBS-hUE);
d3d2 = hypot(d2,hBS-hUE);
pl1 = pl_uma(d1,L.fDL,hBS,hUE);
pl2 = pl_uma(d2,L.fDL,hBS,hUE);
alpha = (pl2-pl1)/(10*log10(d3d2/d3d1));
fspl1m = 20*log10(4*pi*L.fDL*1e9/3e8);
d0 = 10^((pl1-fspl1m-10*alpha*log10(d3d1))/(20-10*alpha));
fprintf('Модель close-in: alpha = %.4f, d0 = %.2f м\n',alpha,d0);

% Вычисление SINR без дополнительных антенных библиотек.
rxCI = zeros(numel(gx),3*size(xy,1));
j = 0;
for site = 1:size(xy,1)
    dx = gx(:)-xy(site,1);
    dy = gy(:)-xy(site,2);
    dist = hypot(dx,dy);
    dist3d = hypot(dist,hBS-hUE);
    az = atan2d(dy,dx);
    theta = atand((hBS-hUE)./max(dist,10));
    plCI = fspl1m+20*log10(d0)+10*alpha*log10(dist3d/d0);
    for azSector = [30 150 270]
        j = j+1;
        phi = mod(az-azSector+180,360)-180;
        rxCI(:,j) = pRB+sector_gain(phi,theta,tilt,p.gInt)-plCI;
    end
end
[bestCI,~] = max(rxCI,[],2);
rxMwCI = 10.^(rxCI/10);
signalMwCI = 10.^(bestCI/10);
interferenceMwCI = V.etaDL*(sum(rxMwCI,2)-signalMwCI);
sinrMapCI = bestCI+p.bf-10*log10(max(interferenceMwCI,0)+noiseMw);
powerMapCI = bestCI+p.bf;

fig7power = figure('Name','Мощность DL close-in','Visible','on');
ax7power = geoaxes(fig7power);
try, geobasemap(ax7power,'streets'); catch, geobasemap(ax7power,'none'); end
geoscatter(ax7power,lat,lon,8,powerMapCI,'filled','MarkerFaceAlpha',0.55);
hold(ax7power,'on');
geoscatter(ax7power,lat0+xy(:,2)/111320, ...
    lon0+xy(:,1)/(111320*cosd(lat0)),40,'k','^','filled');
geolimits(ax7power,[min(lat) max(lat)],[min(lon) max(lon)]);
clim(ax7power,powerLimits);
colorbar(ax7power);
ax7power.Toolbar.Visible = 'off';
title(ax7power,'Мощность лучшего сектора DL, close-in, дБм/RB');
drawnow;
exportgraphics(fig7power,fullfile(plotDir,'grafik_7_power.png'),'Resolution',300);

fig7 = figure('Name','График 7','Visible','on');
ax7 = geoaxes(fig7);
try
    geobasemap(ax7,'streets');
catch
    geobasemap(ax7,'none');
end
geoscatter(ax7,lat,lon,8,sinrMapCI,'filled','MarkerFaceAlpha',0.55);
hold(ax7,'on');
lats = lat0+xy(:,2)/111320;
lons = lon0+xy(:,1)/(111320*cosd(lat0));
geoscatter(ax7,lats,lons,40,'k','^','filled');
geolimits(ax7,[min(lat) max(lat)],[min(lon) max(lon)]);
clim(ax7,sinrLimits);
colorbar(ax7);
ax7.Toolbar.Visible = 'off';
title(ax7,'SINR DL, close-in, дБ');
drawnow;
exportgraphics(fig7,fullfile(plotDir,'grafik_7.png'),'Resolution',300);
fprintf('График 7: %d сайтов, %d точек; медиана SINR %.2f дБ; выше порога %.1f %%\n', ...
    size(xy,1),numel(sinrMapCI),median(sinrMapCI),100*mean(sinrMapCI>=dl.sinr));

% При данных высотах UMa NLOS совпадает с формулой close-in.
% Сравнение проводится для одинаковых точек, мощности и диаграмм секторов.
fprintf('Разница UMa NLOS и close-in: макс. |P_rx| %.6g дБ, макс. |SINR| %.6g дБ\n', ...
    max(abs(rx(:)-rxCI(:))), max(abs(sinrMap(:)-sinrMapCI(:))));

% PNG уже сохранены: закрываем географические окна перед тяжёлым Site Viewer.
if runSiteViewerCoverage
    close(fig6power);
    close(fig6);
    close(fig7power);
    close(fig7);
end

% Штатный sinr рассчитывает помехи от всех передатчиков, без нагрузки 50 %.
% Для количественного сравнения при 50 % используются карты своей модели.
lats = lat0+xy(:,2)/111320;
lons = lon0+xy(:,1)/(111320*cosd(lat0));
if runSiteViewerCoverage && ~isempty(which('txsite')) && ...
        ~isempty(which('siteviewer')) && ...
        ~isempty(which('phased.URA')) && ~isempty(which('coverage')) && ...
        ~isempty(which('sinr')) && ~isempty(which('propagationModel'))
    try
        assert(ismember(nativeSiteRings,[1 2 3]), ...
            'nativeSiteRings должен быть 1, 2 или 3.');
        nativeXY = hex_sites(isd,nativeSiteRings);
        nativeLats = lat0+nativeXY(:,2)/111320;
        nativeLons = lon0+nativeXY(:,1)/(111320*cosd(lat0));
        lambda = 3e8/(L.fDL*1e9);
        antennaSector = phased.URA('Size',[8 8], ...
            'ElementSpacing',[lambda/2 lambda/2]);
        nSites = size(nativeXY,1);
        sectorAngles = [repmat([30 150 -90],1,nSites); ...
            -tilt*ones(1,3*nSites)];
        txsSector = txsite('Latitude',repelem(nativeLats(:)',3), ...
            'Longitude',repelem(nativeLons(:)',3), ...
            'AntennaHeight',hBS,'Antenna',antennaSector, ...
            'AntennaAngle',sectorAngles, ...
            'TransmitterFrequency',L.fDL*1e9, ...
            'TransmitterPower',10^((pRB-30)/10));
        pmCI = propagationModel('close-in','ReferenceDistance',d0, ...
            'PathLossExponent',alpha,'Sigma',1e-6);
        fprintf('Штатный Site Viewer: %d сайтов, %d секторов, шаг %.0f м, радиус %.0f м.\n', ...
            nSites,numel(txsSector),nativeResolution,nativeMapRange);
        viewerSinr = siteviewer('Basemap',nativeBasemap,'Terrain','none');
        show(txsSector(1),'Map',viewerSinr);
        fprintf('Запуск штатного sinr (помехи 100%%)...\n');
        sinr(txsSector,pmCI,'Map',viewerSinr, ...
            'ReceiverNoisePower',10*log10(noiseMw), ...
            'ReceiverAntennaHeight',hUE, ...
            'MaxRange',nativeMapRange,'Resolution',nativeResolution);
        fprintf('Штатный sinr рассчитан успешно.\n');
        if nativeShowCoverage
            viewerPower = siteviewer('Basemap',nativeBasemap,'Terrain','none');
            show(txsSector(1),'Map',viewerPower);
            fprintf('Запуск штатного coverage...\n');
            coverage(txsSector,pmCI,'Map',viewerPower, ...
                'SignalStrengths',-120:10:-40, ...
                'ReceiverAntennaHeight',hUE, ...
                'MaxRange',nativeMapRange,'Resolution',nativeResolution);
            fprintf('Штатный coverage рассчитан успешно.\n');
        end
    catch ME
        fprintf('Site Viewer: %s\n',getReport(ME,'basic','hyperlinks','off'));
    end
elseif ~runSiteViewerCoverage
    fprintf('Штатное моделирование Site Viewer отключено.\n');
else
    fprintf('Site Viewer пропущен: отсутствует необходимый пакет MATLAB.\n');
end

if nativeOnlyTest
    fprintf('Проверка Site Viewer завершена; Longley-Rice и трассировка OSM не запускались.\n');
    return;
end

%% 7.3 Карта по модели Лонгли-Райса с учетом рельефа
% Геоданные MathWorks GMTED2010 требуют подключения к интернету.
% Диапазон расстояний модели 1-2000 км; для данного квартала она
% используется только как качественная проверка влияния рельефа.
if ~isempty(which('txsite')) && ~isempty(which('propagationModel'))
    try
        % Всегда создаём станции текущей сети, не используем старые txs.
        txs = txsite('Latitude',lats(:)','Longitude',lons(:)', ...
            'AntennaHeight',hBS,'TransmitterFrequency',L.fDL*1e9, ...
            'TransmitterPower',10^((L.pBS-30)/10));
        assert(numel(txs) == size(xy,1), 'Число сайтов не совпадает с сеткой.');
        rxs = rxsite('Latitude',lat(:)','Longitude',lon(:)', ...
            'AntennaHeight',hUE);
        pmLR = propagationModel('longley-rice');
        rxLR = -inf(size(rx));
        j = 0;
        for site = 1:numel(txs)
            plL = pathloss(pmLR,rxs,txs(site),'Map','gmted2010');
            if iscell(plL)
                plL = cellfun(@(v) min([v(:); Inf]),plL(:));
            end
            plL = plL(:);
            d = hypot(gx(:)-xy(site,1),gy(:)-xy(site,2));
            az = atan2d(gy(:)-xy(site,2),gx(:)-xy(site,1));
            th = atand((hBS-hUE)./max(d,10));
            for azSector = [30 150 270]
                j = j+1;
                phi = mod(az-azSector+180,360)-180;
                rxLR(:,j) = pRB+sector_gain(phi,th,tilt,p.gInt)-plL;
            end
        end
        [bestLR,~] = max(rxLR,[],2);
        powerMapLR = bestLR+p.bf;
        signalLR = 10.^(bestLR/10);
        interferenceLR = V.etaDL*(sum(10.^(rxLR/10),2)-signalLR);
        sinrLR = bestLR+p.bf-10*log10(max(interferenceLR,0)+noiseMw);
        okLR = isfinite(sinrLR);
        if any(okLR)
            figLRpower = figure('Name','Мощность DL Лонгли-Райс','Visible','on');
            axLRpower = geoaxes(figLRpower);
            geoscatter(axLRpower,lat(okLR),lon(okLR),8,powerMapLR(okLR),'filled');
            hold(axLRpower,'on');
            geoscatter(axLRpower,lats,lons,40,'k','^','filled');
            try, geobasemap(axLRpower,'streets'); catch, geobasemap(axLRpower,'none'); end
            geolimits(axLRpower,[min(lat) max(lat)],[min(lon) max(lon)]);
            clim(axLRpower,powerLimits);
            colorbar(axLRpower);
            axLRpower.Toolbar.Visible = 'off';
            title(axLRpower,'Мощность лучшего сектора DL, Лонгли-Райс, дБм/RB');
            drawnow;
            exportgraphics(figLRpower, ...
                fullfile(plotDir,'grafik_7_longley_rice_power.png'),'Resolution',300);

            figLR = figure('Name','Лонгли-Райс','Visible','on');
            axLR = geoaxes(figLR);
            geoscatter(axLR,lat(okLR),lon(okLR),8,sinrLR(okLR),'filled');
            hold(axLR,'on');
            geoscatter(axLR,lats,lons,40,'k','^','filled');
            try, geobasemap(axLR,'streets'); catch, geobasemap(axLR,'none'); end
            geolimits(axLR,[min(lat) max(lat)],[min(lon) max(lon)]);
            clim(axLR,sinrLimits);
            colorbar(axLR);
            axLR.Toolbar.Visible = 'off';
            title(axLR,'SINR DL, Лонгли-Райс, дБ');
            drawnow;
            exportgraphics(figLR,fullfile(plotDir,'grafik_7_longley_rice.png'),'Resolution',300);
            fprintf('Лонгли-Райс: %d точек; медиана SINR %.2f дБ; медиана изменения относительно UMa %.2f дБ\n', ...
                nnz(okLR),median(sinrLR(okLR)),median(sinrLR(okLR)-sinrMap(okLR)));

            fprintf('Лонгли-Райс: штатный pathloss, рельеф GMTED2010, помехи 50%%.\n');
        else
            fprintf('Лонгли-Райс: нет точек с рассчитанным SINR.\n');
        end
    catch ME
        fprintf('Лонгли-Райс не рассчитан: %s\n',ME.message);
    end
else
    fprintf('Лонгли-Райс пропущен: недоступен RF Propagation Toolbox / Antenna Toolbox.\n');
end

%% 7.4 Трассировка лучей по зданиям OSM для роли C
osmFile = fullfile(plotDir,'pokhara_quarter.osm');
if ~isfile(osmFile)
    osmAtRoot = fullfile(plotDir,'..','pokhara_quarter.osm');
    if isfile(osmAtRoot)
        osmFile = osmAtRoot;
    end
end
if isfile(osmFile)
    try
        export_osm_3d(osmFile,lat0,lon0,plotDir);
    catch ME
        fprintf('3D-модель OSM не построена: %s\n',ME.message);
    end
end
if isfile(osmFile) && ~isempty(which('txsite')) && ...
        ~isempty(which('siteviewer')) && ~isempty(which('propagationModel'))
    try
        rtViewer = siteviewer('Basemap','openstreetmap', ...
            'Buildings',osmFile,'Terrain','none');
        pmRT = propagationModel('raytracing','MaxNumReflections',2);
        [xq,yq] = meshgrid(-120:20:120);
        latQ = lat0+yq(:)/111320;
        lonQ = lon0+xq(:)/(111320*cosd(lat0));
        rxQ = rxsite('Latitude',latQ','Longitude',lonQ', ...
            'AntennaHeight',hUE);
        [~,siteQ] = min(hypot(xy(:,1),xy(:,2)));
        txs = txsite('Latitude',lats(:)','Longitude',lons(:)', ...
            'AntennaHeight',hBS,'TransmitterFrequency',L.fDL*1e9);
        assert(numel(txs) == size(xy,1), 'Число сайтов не совпадает с сеткой.');
        plRT = pathloss(pmRT,rxQ,txs(siteQ),'Map',rtViewer);
        if iscell(plRT)
            plRT = cellfun(@(v) min([v(:); Inf]),plRT(:));
        end
        plRT = plRT(:);
        dQ = hypot(xq(:)-xy(siteQ,1),yq(:)-xy(siteQ,2));
        plUMaQ = pl_uma(dQ,L.fDL,hBS,hUE);
        goodQ = isfinite(plRT);
        if any(goodQ)
            figRT = figure('Name','Трассировка лучей','Visible','on');
            axRT = geoaxes(figRT);
            geoscatter(axRT,latQ(goodQ),lonQ(goodQ),20, ...
                plRT(goodQ)-plUMaQ(goodQ),'filled');
            hold(axRT,'on');
            geoscatter(axRT,txs(siteQ).Latitude,txs(siteQ).Longitude, ...
                80,'k','^','filled');
            try, geobasemap(axRT,'streets'); catch, geobasemap(axRT,'none'); end
            colorbar(axRT);
            axRT.Toolbar.Visible = 'off';
            title(axRT,'Разность потерь: лучи минус UMa NLOS, дБ');
            drawnow;
            exportgraphics(figRT,fullfile(plotDir,'grafik_7_raytracing.png'),'Resolution',300);
            fprintf('Трассировка OSM: %d из %d точек; медиана разности потерь %.2f дБ\n', ...
                nnz(goodQ),numel(goodQ),median(plRT(goodQ)-plUMaQ(goodQ)));
        else
            fprintf('Трассировка OSM: лучи до выбранных точек не найдены.\n');
        end
    catch ME
        fprintf('Трассировка OSM не выполнена: %s\n',ME.message);
    end
else
    if ~isfile(osmFile)
        fprintf('Трассировка OSM пропущена: файл не найден: %s\n',osmFile);
        fprintf('Поместите pokhara_quarter.osm в папку Lab3 или в корень репозитория.\n');
    else
        fprintf('Трассировка OSM пропущена: проверьте доступность txsite, siteviewer и propagationModel.\n');
    end
end

%% вспомогательные функции
function export_osm_3d(osmFile,lat0,lon0,plotDir)
% Высоты из OSM (height, building:levels), при отсутствии данных 9 м.
doc = xmlread(osmFile);
nodes = doc.getElementsByTagName('node');
coords = containers.Map('KeyType','char','ValueType','any');
for i = 0:nodes.getLength-1
    node = nodes.item(i);
    la = str2double(char(node.getAttribute('lat')));
    lo = str2double(char(node.getAttribute('lon')));
    coords(char(node.getAttribute('id'))) = ...
        [(lo-lon0)*111320*cosd(lat0),(la-lat0)*111320];
end
ways = doc.getElementsByTagName('way');
fig = figure('Name','3D OSM Zero KM','Visible','on');
ax = axes(fig);
hold(ax,'on');
nBuildings = 0;
maxHeight = 0;
for i = 0:ways.getLength-1
    way = ways.item(i);
    tags = way.getElementsByTagName('tag');
    building = false;
    height = NaN;
    levels = NaN;
    for j = 0:tags.getLength-1
        tag = tags.item(j);
        key = char(tag.getAttribute('k'));
        val = char(tag.getAttribute('v'));
        if strcmp(key,'building')
            building = ~strcmp(val,'no');
        elseif strcmp(key,'height') || strcmp(key,'building:levels')
            number = regexp(val,'\d+(\.\d+)?','match','once');
            if ~isempty(number)
                if strcmp(key,'height')
                    height = str2double(number);
                else
                    levels = str2double(number);
                end
            end
        end
    end
    if ~building, continue; end
    refs = way.getElementsByTagName('nd');
    points = zeros(refs.getLength,2);
    count = 0;
    for j = 0:refs.getLength-1
        ref = char(refs.item(j).getAttribute('ref'));
        if isKey(coords,ref)
            count = count+1;
            points(count,:) = coords(ref);
        end
    end
    if count < 4, continue; end
    points = points(1:count,:);
    if all(points(1,:) == points(end,:)), points(end,:) = []; end
    if size(points,1) < 3 || ~any(all(abs(points) <= 150,2))
        continue;
    end
    if ~isfinite(height), height = 3*levels; end
    if ~isfinite(height) || height <= 0, height = 9; end
    height = min(height,100);
    x = points(:,1)';
    y = points(:,2)';
    fill3(ax,x,y,height*ones(size(x)),[0.8 0.8 0.8]);
    x = [x x(1)]; y = [y y(1)];
    for j = 1:numel(x)-1
        fill3(ax,[x(j) x(j+1) x(j+1) x(j)], ...
            [y(j) y(j+1) y(j+1) y(j)], ...
            [0 0 height height],[0.8 0.8 0.8]);
    end
    maxHeight = max(maxHeight,height);
    nBuildings = nBuildings+1;
end
if nBuildings == 0
    close(fig);
    error('В OSM нет зданий в выбранном квартале.');
end
axis(ax,'equal');
xlim(ax,[-150 150]); ylim(ax,[-150 150]);
zlim(ax,[0 max(30,maxHeight)]);
view(ax,35,30);
xlabel(ax,'Восток, м'); ylabel(ax,'Север, м'); zlabel(ax,'Высота, м');
title(ax,'3D-модель зданий OSM, Zero KM');
drawnow;
exportgraphics(fig,fullfile(plotDir,'grafik_7_osm_3d.png'),'Resolution',300);
fprintf('3D-модель OSM: %d зданий, файл grafik_7_osm_3d.png\n',nBuildings);
end

function gap = dl_budget_gap(rate, L, imDL, hwUL)
b = link_budget(L, 'DL', rate, L.nRB, imDL);
gap = b.hw - hwUL;
end

function cdfplot_(x)
x = sort(x(:)); plot(x, (1:numel(x))/numel(x), 'LineWidth', 1.2); grid on; ylabel('Доля абонентов');
end
