%% ЛР3. Радиочастотное планирование LTE и 5G NR - главный скрипт
% Выполняйте по секциям (Ctrl+Enter). Функции лежат в этой же папке.
% Сначала добейтесь, чтобы test_example выдавал OK, затем введите параметры своего варианта.

%% 0. Проверка функций на сквозном примере
test_example                      % все строки должны быть OK

%% 1. Паспорт слоя (заполните по спецификациям 3GPP, табл. «Источники параметров»)
plotDir = fileparts(mfilename('fullpath'));
if isempty(plotDir), plotDir = pwd; end
[L, V] = pokhara_nr_parameters();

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

%% 7. Покрытие 5G NR n41 в районе Бироута
lab3_part7(L, V);

%% 8. Сводный многослойный план Покхары
% После секций 1, 2, 4, 5 и 6. Python 3 с NumPy и SciPy.
part8Dir = fullfile(plotDir, '..', 'part8');
resultsDir = fullfile(part8Dir, 'results');
if ~isfolder(resultsDir), mkdir(resultsDir); end
traffic = struct('population', populationTotal, 'operator_subscribers', nNcell4G, ...
                 'country_population', nNepalPop, 'monthly_gb', vMonth, ...
                 'growth', growth, 'busy_share', kBusy, 'dl_share', kDL, ...
                 'days', days, 'utilization', u);
inputFile = fullfile(resultsDir, 'radio_inputs.json');
part8_radio_inputs(inputFile, layer, rDLlayer, rULlayer, V, C, capDL, traffic);
pythonCommand = 'python3';
if ispc, pythonCommand = 'python'; end
command = sprintf('%s "%s" --inputs "%s" --output "%s"', ...
    pythonCommand, fullfile(part8Dir, 'plan.py'), inputFile, resultsDir);
[status, output] = system(command);
fprintf('%s', output);
assert(status == 0, 'Расчёт части 8 завершился ошибкой.');

%% вспомогательные функции
function gap = dl_budget_gap(rate, L, imDL, hwUL)
b = link_budget(L, 'DL', rate, L.nRB, imDL);
gap = b.hw - hwUL;
end

function cdfplot_(x)
x = sort(x(:)); plot(x, (1:numel(x))/numel(x), 'LineWidth', 1.2); grid on; ylabel('Доля абонентов');
end
