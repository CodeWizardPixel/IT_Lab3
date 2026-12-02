function g = bs_gain(nElem)
%BS_GAIN  Усиление антенны БС по TR 37.910 Annex C.2, дБи.
%   nElem - общее число элементов с учетом обеих поляризаций.
g = 8 + 10*log10(nElem/2);
end
