function [fdl, ful] = frame_fraction(L)
%FRAME_FRACTION  Доли информационных символов DL и UL (формула 1 методички).
if strcmpi(L.duplex, 'FDD')
    fdl = 1;
    ful = 1;
    return;
end
if ~strcmpi(L.duplex, 'TDD')
    error('Неизвестный тип дуплекса: %s', L.duplex);
end
if strcmpi(L.tech, 'NR')
    pattern = upper(char(L.pattern));
    switch L.slotFormat
        case 31
            nDs = 11; nUs = 2;
        case 32
            nDs = 10; nUs = 2;
        case 45
            nDs = 6; nUs = 6;
        otherwise
            error('Формат NR S-слота %d не задан в методичке.', L.slotFormat);
    end
    n = numel(pattern);
    fdl = (14*sum(pattern == 'D') + nDs*sum(pattern == 'S'))/(14*n);
    ful = (14*sum(pattern == 'U') + nUs*sum(pattern == 'S'))/(14*n);
elseif strcmpi(L.tech, 'LTE')
    configs = {'DSUUUDSUUU', 'DSUUDDSUUD', 'DSUDDDSUDD', ...
               'DSUUUDDDDD', 'DSUUDDDDDD', 'DSUDDDDDDD', 'DSUUUDSUUD'};
    if L.cfg < 0 || L.cfg > 6 || L.cfg ~= floor(L.cfg)
        error('Конфигурация LTE TDD должна быть от 0 до 6.');
    end
    % Число символов DwPTS при нормальном циклическом префиксе,
    % TS 36.211 Table 4.2-1. UpPTS не переносит пользовательские данные.
    dwpts = [3 9 10 11 12 3 9 10 11 6];
    if L.ssf < 0 || L.ssf > 9 || L.ssf ~= floor(L.ssf)
        error('Конфигурация специального субкадра LTE должна быть 0..9.');
    end
    pat = configs{L.cfg + 1};
    fdl = (14*sum(pat == 'D') + dwpts(L.ssf+1)*sum(pat == 'S'))/(14*10);
    ful = sum(pat == 'U')/10;
else
    error('Неизвестная технология %s.', L.tech);
end
end
