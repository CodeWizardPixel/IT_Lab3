function q = quantile5(x)
%QUANTILE5  5-й процентиль без Statistics Toolbox.
x = sort(x(:)); q = x(max(1, round(0.05*numel(x))));
end
