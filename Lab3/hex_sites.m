function xy = hex_sites(isd, rings)
%HEX_SITES  Координаты сайтов гексагональной сетки, м (19 сайтов при rings = 2).
if nargin < 2, rings = 2; end
xy = [0 0];
for q = -rings:rings
    for r = -rings:rings
        s = -q - r;
        k = max(abs([q r s]));
        if k == 0 || k > rings, continue; end
        xy(end+1, :) = [isd*(q + r/2), isd*r*sqrt(3)/2]; %#ok<AGROW>
    end
end
end
