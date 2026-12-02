function R = peak_rate_nr(nRB, scs, layers, qm, frac, link)
%PEAK_RATE_NR  TS 38.306, формула (5) методички, результат Мбит/с.
mu = log2(scs/15);
Ts = 1e-3/(14*2^mu);
R = 1e-6 * layers*qm*(948/1024)*(12*nRB/Ts) * ...
    (1-overhead('NR',link))*frac;
end
