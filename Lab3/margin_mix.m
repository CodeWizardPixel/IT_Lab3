function [m, muL, muH] = margin_mix(fc, pHL, sf, pEdge, indoor)
%MARGIN_MIX  Квантиль смеси потерь и затенения, формула (10).
if nargin < 5, indoor = true; end
if ~indoor
    [muL, sigma] = o2i_loss(fc, 'car');
    muH = muL;
    m = muL - sqrt(2)*sqrt(sf^2 + sigma^2)*erfcinv(2*pEdge);
    return;
end
[muL, sigmaL] = o2i_loss(fc, 'low');
[muH, sigmaH] = o2i_loss(fc, 'high');
sL = hypot(sf, sigmaL);
sH = hypot(sf, sigmaH);
phi = @(x) 0.5*erfc(-x/sqrt(2));
cdf = @(x) (1-pHL)*phi((x-muL)/sL) + pHL*phi((x-muH)/sH);
m = fzero(@(x) cdf(x)-pEdge, [muL-12*sL, muH+12*sH]);
end
