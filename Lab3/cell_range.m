function R = cell_range(c, mapl, fc)
%CELL_RANGE  Решить path_loss(c, R, fc) = MAPL на интервале [10, 10000] м.
f = @(d) path_loss(c, d, fc)-mapl;
if f(10)*f(1e4) > 0
    error('Радиус не лежит в диапазоне от 10 м до 10 км.');
end
R = fzero(f, [10, 1e4]);
end
