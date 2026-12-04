function part8_radio_inputs(outputFile, layers, rateDL, rateUL, V, classes, capDL, traffic)
%PART8_RADIO_INPUTS Выгрузка исходных данных части 8 из расчётов MATLAB.
names = {'base', 'wall_low', 'wall_high', 'coverage_low', 'coverage_high', ...
         'load_low', 'load_high', 'ul_low', 'ul_high', 'class2', 'antenna'};
wallDelta = [0 -.2 .2 zeros(1,8)];
edge = [V.pEdge V.pEdge V.pEdge .80 .95 repmat(V.pEdge,1,6)];
loadDelta = [zeros(1,5) -.2 .2 zeros(1,4)];
ulFactor = [ones(1,7) .5 2 1 1];
scenarios = struct('name', names, 'radius_m', []);

for i = 1:numel(names)
    imDL = -10*log10(1 - (V.etaDL + loadDelta(i)));
    imUL = -10*log10(1 - (V.etaUL + loadDelta(i)));
    pHL = [min(1,max(0,V.pHL + wallDelta(i))) 0 0];
    radii = zeros(numel(layers), numel(classes));
    for j = 1:numel(layers)
        L = layers{j};
        if strcmp(names{i}, 'class2')
            L.pUE = 26;
        elseif strcmp(names{i}, 'antenna')
            L.nTx = L.nTx/2;
            L.nElem = L.nElem/2;
        end
        dl = link_budget(L, 'DL', rateDL(j), L.nRB, imDL);
        ul = ul_best_nrb(L, rateUL(j)*ulFactor(i), imUL);
        for k = 1:numel(classes)
            c = classes(k);
            marginDL = margin_mix(L.fDL, pHL(k), c.sf, edge(i), c.indoor);
            marginUL = margin_mix(L.fUL, pHL(k), c.sf, edge(i), c.indoor);
            radiusDL = cell_range(c, dl.hw-marginDL, L.fDL);
            radiusUL = cell_range(c, ul.hw-marginUL, L.fUL);
            radii(j,k) = min(radiusDL, radiusUL);
        end
    end
    scenarios(i).radius_m = radii;
end

inputs = struct('traffic', traffic, 'site_capacity_mbps', 3*capDL(:)', ...
                'scenarios', scenarios);
fid = fopen(outputFile, 'w', 'n', 'UTF-8');
assert(fid >= 0, 'Не удалось создать файл исходных данных части 8.');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid, '%s\n', jsonencode(inputs));
end
