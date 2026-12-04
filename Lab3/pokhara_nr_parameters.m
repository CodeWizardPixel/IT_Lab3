function [L, V] = pokhara_nr_parameters()
%POKHARA_NR_PARAMETERS Паспорт слоя NR n41 и входные данные варианта 9.
L = struct();
L.tech     = 'NR';
L.duplex   = 'TDD';
L.fDL      = 2.600;
L.fUL      = 2.600;
L.bw       = 80;
L.scs      = 30;
L.nRB      = 217;
L.pattern  = 'DDDSU';
L.slotFormat = 32;
L.nTx      = 64;
L.nElem    = 128;
L.pBS      = 44 + 10*log10(L.bw/20);   % AAU: TR 37.910; пассивная панель: 46 + 10lg(B/10)
L.pUE = 23; L.nUErx = 4; L.nfBS = 5; L.nfUE = 7; L.lossBS = 3; L.lossUE = 1;   % nUErx: 2 для LTE, 4 для NR
L.thrMaxDL = 7.4063; L.thrMaxUL = 5.5547;   % NR: TS 38.214, табл. 5.1.3.1-2 / 5.1.3.1-1; LTE: 4.4 / 2.0 (TR 36.942, табл. A.1)

V = struct('rDL', 25e6, 'rUL', 1e6, 'pEdge', 0.90, 'etaDL', 0.50, 'etaUL', 0.40, 'pHL', [0.30 0.10]);   % из табл. вариантов
end
