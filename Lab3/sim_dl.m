function [sinr, se, isCenter] = sim_dl(p)
%SIM_DL  Системное моделирование DL (TR 38.901, разд. 1.15 методички).
%   19 трехсекторных сайтов; пользователи равномерно распределены
%   в шестиугольнике центрального сайта. Выходы - столбцы по абонентам.
if isfield(p,'seed') && ~isempty(p.seed)
    rng(p.seed);
end
sites = hex_sites(p.isd,2);
nSite = size(sites,1);
nUE = p.nUE;

% Равномерная площадь правильного шестиугольника Вороного.
% Вершины: (0,+-isd/sqrt(3)), (+-isd/2,+-isd/(2sqrt(3))).
x = zeros(nUE,1); y = zeros(nUE,1);
n = 0;
while n < nUE
    count = nUE - n;
    xc = (rand(count*2,1)-0.5)*p.isd;
    yc = (2*rand(count*2,1)-1)*p.isd/sqrt(3);
    inside = abs(yc) <= (p.isd/2-abs(xc))/sqrt(3) + p.isd/(2*sqrt(3));
    xc = xc(inside); yc = yc(inside);
    num = min(numel(xc),count);
    x(n+1:n+num) = xc(1:num);
    y(n+1:n+num) = yc(1:num);
    n = n+num;
end

% Потери проникновения: одна реализация на абонента для всех путей.
[muL,sigmaL] = o2i_loss(p.fc,'low');
[muH,sigmaH] = o2i_loss(p.fc,'high');
inBuilding = rand(nUE,1) < p.indoor;
highLoss = rand(nUE,1) < p.pHL;
penetration = zeros(nUE,1);
penetration(inBuilding & ~highLoss) = muL + ...
    sigmaL*randn(sum(inBuilding & ~highLoss),1);
penetration(inBuilding & highLoss) = muH + ...
    sigmaH*randn(sum(inBuilding & highLoss),1);

R = p.isd/1.5;
if isfield(p,'tilt') && ~isempty(p.tilt)
    tilt = p.tilt;
else
    tilt = atand((p.hBS-1.5)/(0.7*R));
end

rx = zeros(nUE,3*nSite);  % Мощность от каждой соты до формирования луча, дБм.
for s = 1:nSite
    dx = x-sites(s,1);
    dy = y-sites(s,2);
    d = hypot(dx,dy);
    pl = pl_uma(d,p.fc,p.hBS,1.5);
    az = atan2d(dy,dx);
    theta = atand((p.hBS-1.5)./max(d,1));
    for k = 1:3
        azSector = 30 + (k-1)*120;
        phi = mod(az-azSector+180,360)-180;
        g = sector_gain(phi,theta,tilt,p.gInt);
        shadow = p.sf*randn(nUE,1);
        rx(:,3*(s-1)+k) = p.pBS + g - pl - shadow - penetration;
    end
end

% Максимум мощности определяет обслуживающую соту.
[~,iServing] = max(rx,[],2);
rxLinear = 10.^(rx/10); % мВт
idx = sub2ind(size(rxLinear),(1:nUE)',iServing);
signal = rxLinear(idx);
interference = p.load*(sum(rxLinear,2)-signal);
noise = 10.^((-174+p.nfUE+10*log10(p.nRB*12*p.scs*1e3))/10);
sirLinear = signal*10^(p.bf/10)./(interference+noise);
sinr = 10*log10(sirLinear);

% Пространственные слои делят полезную мощность поровну (формула 3).
% Для каждого абонента выбираем число слоев с наибольшей SE.
se = zeros(nUE,1);
for v = 1:p.layers
    sPerLayer = sirLinear/v;
    seV = v*min(0.6*log2(1+sPerLayer),p.thrMax);
    seV(sPerLayer < 0.1) = 0;   % SINR ниже -10 дБ.
    se = max(se,seV);
end
isCenter = iServing <= 3;   % Первый сайт в hex_sites - центральный.
end
