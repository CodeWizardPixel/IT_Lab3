function [mu, sigma] = o2i_loss(fc, model)
%O2I_LOSS  Потери проникновения TR 38.901, формулы (8), (9), дБ.
%   fc - частота в ГГц. Средняя глубина внутри здания равна 25/3 м.
switch lower(char(model))
    case 'low'
        lGlass = 2 + 0.2*fc;
        lConcrete = 5 + 4*fc;
        wall = 5 - 10*log10(0.3*10.^(-lGlass/10) + ...
                              0.7*10.^(-lConcrete/10));
        mu = wall + 25/6;
        sigma = 4.4;
    case 'high'
        lIRR = 23 + 0.3*fc;
        lConcrete = 5 + 4*fc;
        wall = 5 - 10*log10(0.7*10.^(-lIRR/10) + ...
                              0.3*10.^(-lConcrete/10));
        mu = wall + 25/6;
        sigma = 6.5;
    case 'car'
        mu = 9;
        sigma = 5;
    otherwise
        error('Модель проникновения должна быть low, high или car.');
end
end
