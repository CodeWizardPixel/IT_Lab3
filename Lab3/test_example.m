function test_example()
%TEST_EXAMPLE  Проверка функций на сквозном примере методички (NR n40, Ярославль).
%   Запуск: test_example (из папки Lab3). Каждая функция проверяется отдельно:
%   OK - совпадает с примером; !! - число не совпало; ПРОПУСК - функция (или та,
%   которую она вызывает) еще не написана; ОШИБКА - функция падает.
%   Пишите функции в порядке строк теста. Значения примера - в ref_example.json.
ref = jsondecode(fileread('ref_example.json'));
L = struct('tech','NR', 'duplex','TDD', 'pattern','DDSUU', 'slotFormat',32, ...
           'scs',30, 'nRB',133, 'pBS',44 + 10*log10(50/20), 'nElem',64, 'nUErx',4, ...
           'pUE',23, 'nfBS',5, 'nfUE',7, 'lossBS',3, 'lossUE',1, 'thrMaxDL',7.4063, 'thrMaxUL',5.5547);
fUL = 2.35;
im = -10*log10(1 - 0.5);
cnt = [0 0 0 0];                                   % OK, !!, ПРОПУСК, ОШИБКА
names = {'dense', 'urban', 'suburban', 'rural'}; pHL = [0.25 0.05 0 0];

cnt = check(cnt, 'frame_fraction: доли DL, UL', @() ff(L), [ref.fdl ref.ful], 0.001);
cnt = check(cnt, 'bs_gain: усиление БС, дБи', @() bs_gain(L.nElem), ref.g, 0.01);
cnt = check(cnt, 'overhead: NR DL/UL, LTE DL/UL', ...
            @() [overhead('NR','DL') overhead('NR','UL') overhead('LTE','DL') overhead('LTE','UL')], ref.oh(:)', 0.001);
cnt = check(cnt, 'required_sinr: SE 0,5 DL/UL; SE 0', ...
            @() [required_sinr(0.5,'DL') required_sinr(0.5,'UL') required_sinr(0.001,'DL')], ref.sinr_req(:)', 0.01);
cnt = check(cnt, 'link_budget DL: SE, SINR, бюджет', @() lb(L, 'DL', 10e6, L.nRB, im), [ref.dl.se ref.dl.sinr ref.dl.hw], 0.01);
cnt = check(cnt, 'ul_best_nrb: N_RB, SINR, бюджет', @() ub(L, 512e3, im), [ref.ul.n_rb ref.ul.sinr ref.ul.hw], 0.01);
cnt = check(cnt, 'o2i_loss low: потери, СКО', @() o2(fUL, 'low'), ref.o2i.low(:)', 0.01);
cnt = check(cnt, 'o2i_loss high: потери, СКО', @() o2(fUL, 'high'), ref.o2i.high(:)', 0.01);
cnt = check(cnt, 'o2i_loss car: потери, СКО', @() o2(fUL, 'car'), ref.o2i.car(:)', 0.01);
cnt = check(cnt, 'pl_uma: 50 м и 500 м, дБ', @() pl_uma([50 500], 2.35, 30, 1.5), ref.uma(:)', 0.01);
cnt = check(cnt, 'pl_rma: 0,8 ГГц, 2 км, дБ', @() pl_rma(2000, 0.8, 35, 1.5, 10, 20), ref.rma, 0.01);
cnt = check(cnt, 'pl_hata: 900 МГц, 1 км, дБ', @() pl_hata(1000, 900, 30, 1.5, 'urban'), ref.hata, 0.01);
C = morph_classes();
for k = 1:4
    r = ref.cls.(names{k});
    cnt = check(cnt, ['margin_mix: ' names{k} ', дБ'], @() margin_mix(fUL, pHL(k), C(k).sf, 0.80, C(k).indoor), r.UL_margin, 0.01);
    cnt = check(cnt, ['cell_range: ' names{k} ', м'], @() cr(C(k), r.UL, fUL), r.R, 0.5);
end
cnt = check(cnt, 'peak_rate_nr: DL, UL, Мбит/с', ...
            @() [peak_rate_nr(133, 30, 4, 8, ref.fdl, 'DL') peak_rate_nr(133, 30, 1, 6, ref.ful, 'UL')], [ref.peak_dl ref.peak_ul], 0.01);
cnt = check(cnt, 'peak_rate_lte: DL, UL, Мбит/с', @() prl(), ref.lte(:)', 0.01);
fprintf('sim_dl: Монте-Карло, 4000 абонентов (до минуты)...\n');
cnt = check(cnt, 'sim_dl: средняя SE, допуск 5 %', @() mc(L, ref), ref.mc.se_avg, ref.mc.tol_rel*ref.mc.se_avg);

fprintf('\nИтого: OK %d, не совпало %d, не написано %d, с ошибкой %d.\n', cnt);
if cnt(1) == sum(cnt)
    fprintf('Все проверки пройдены - можно переходить к своему варианту.\n');
end
end

% ---------- проверка одной строки
function cnt = check(cnt, name, f, expected, tol)
try
    got = f();
    ok = numel(got) == numel(expected) && all(abs(got(:) - expected(:)) <= tol);
    if ok, tag = 'OK'; cnt(1) = cnt(1) + 1; else, tag = '!!'; cnt(2) = cnt(2) + 1; end
    fprintf('%-2s  %-36s получено %s, пример %s\n', tag, name, fmt(got), fmt(expected));
catch e
    if ~isempty(strfind(e.message, 'еще не написана'))
        cnt(3) = cnt(3) + 1;
        fprintf('--  %-36s ПРОПУСК: %s\n', name, e.message);
    else
        cnt(4) = cnt(4) + 1;
        fprintf('!!  %-36s ОШИБКА: %s\n', name, e.message);
    end
end
end

function s = fmt(x)
s = strtrim(sprintf('%.3f ', x));
end

% ---------- обертки для функций с несколькими выходами
function v = ff(L)
[a, b] = frame_fraction(L); v = [a b];
end

function v = lb(L, link, rate, nRB, im)
b = link_budget(L, link, rate, nRB, im); v = [b.se b.sinr b.hw];
end

function v = ub(L, rate, im)
b = ul_best_nrb(L, rate, im); v = [b.nRB b.sinr b.hw];
end

function v = o2(fc, model)
[a, b] = o2i_loss(fc, model); v = [a b];
end

function v = cr(c, mapl, fc)
v = cell_range(c, mapl, fc);
end

function v = prl()
[a, b] = peak_rate_lte(100, 2, 1, 1); v = [a b];
end

function v = mc(L, ref)
% параметры Монте-Карло сквозного примера (класс «городская», 16T16R / 64 элемента)
p = struct('isd', ref.cls.urban.isd, 'fc', 2.35, 'pBS', L.pBS, 'gInt', 8 + 10*log10(64/16), ...
           'bf', 10*log10(16/2), 'nRB', L.nRB, 'scs', L.scs, 'nfUE', L.nfUE, 'hBS', 30, ...
           'indoor', 0.8, 'pHL', 0.05, 'sf', 6, 'load', 0.5, 'layers', 4, ...
           'thrMax', L.thrMaxDL, 'nUE', 4000, 'seed', 1);
[~, se, c] = sim_dl(p);
v = mean(se(c));
end
