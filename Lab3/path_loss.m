function pl = path_loss(c, d2d, fc)
%PATH_LOSS  Потери для класса местности c (элемент morph_classes).
if strcmp(c.model, 'UMa')
    pl = pl_uma(d2d, fc, c.hBS, 1.5);
else
    pl = pl_rma(d2d, fc, c.hBS, 1.5, c.h, c.W);
end
end
