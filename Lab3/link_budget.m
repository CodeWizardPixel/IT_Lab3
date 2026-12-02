function b = link_budget(L, link, rate, nRB, im)
%LINK_BUDGET  Бюджет канала по табл. 6, формулам (4), (6), (23).
%   rate - требуемая скорость на краю соты, бит/с; nRB - выделенные RB.
[fdl, ful] = frame_fraction(L);
if strcmpi(link, 'DL')
    frac = fdl;
    maxSE = L.thrMaxDL;
    eirp = L.pBS + bs_gain(L.nElem) - L.lossBS;
    gRx = 10*log10(L.nUErx/2);
    lRx = L.lossUE;
    nf = L.nfUE;
elseif strcmpi(link, 'UL')
    frac = ful;
    maxSE = L.thrMaxUL;
    eirp = L.pUE - L.lossUE;  % Усиление антенны UE = 0 дБи.
    gRx = bs_gain(L.nElem);
    lRx = L.lossBS;
    nf = L.nfBS;
else
    error('Направление должно быть DL или UL.');
end
W = nRB*12*L.scs*1e3;
se = rate/(W*frac*(1 - overhead(L.tech, link)));
sinrReq = required_sinr(se, link);
noise = -174 + 10*log10(W) + nf;
sens = noise + im + sinrReq;
b = struct('se', se, 'maxSE', maxSE, 'feasible', se <= maxSE, ...
           'sinr', sinrReq, 'eirp', eirp, 'noise', noise, ...
           'sens', sens, 'hw', eirp - sens + gRx - lRx, 'nRB', nRB);
end
