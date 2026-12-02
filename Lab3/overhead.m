function oh = overhead(tech, link)
%OVERHEAD  Доля служебных ресурсов, разд. 1.6 методички.
if strcmpi(tech, 'NR')
    if strcmpi(link,'DL'), oh = 0.14;
    elseif strcmpi(link,'UL'), oh = 0.08;
    else, error('Направление должно быть DL или UL.'); end
elseif strcmpi(tech, 'LTE')
    if strcmpi(link,'DL'), oh = 3/14;
    elseif strcmpi(link,'UL'), oh = 2/14;
    else, error('Направление должно быть DL или UL.'); end
else
    error('Неизвестная технология.');
end
end
