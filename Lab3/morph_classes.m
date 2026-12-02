function C = morph_classes()
%MORPH_CLASSES  Классы местности и модели TR 38.901 для них (табл. в методичке).
C(1) = struct('name','dense',    'model','UMa', 'hBS',25, 'h',NaN, 'W',NaN, 'indoor',true,  'sf',6);
C(2) = struct('name','urban',    'model','UMa', 'hBS',30, 'h',NaN, 'W',NaN, 'indoor',true,  'sf',6);
C(3) = struct('name','suburban', 'model','RMa', 'hBS',35, 'h',10,  'W',20,  'indoor',true,  'sf',8);
C(4) = struct('name','rural',    'model','RMa', 'hBS',40, 'h',5,   'W',20,  'indoor',false, 'sf',8);
end
