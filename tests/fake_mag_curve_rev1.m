function R = fake_mag_curve_rev1(T_tx, T_rx, el_tx, el_rx, opts)
%fake_mag_curve_rev1  Like fake_mag_pct_rev1, plus an exceedance curve per
%   pair: gain v + [0; 1; 2] dB at exceedance [50; 1; 0] percent, where
%   v = T_tx.g + T_rx.g + 10*el_tx + el_rx.
R = fake_mag_pct_rev1(T_tx, T_rx, el_tx, el_rx, opts);
v = T_tx.g + T_rx.g + 10*el_tx(:) + el_rx(:);
R.curve = cell(numel(v), 1);
for k = 1:numel(v)
    R.curve{k} = table(v(k) + [0; 1; 2], [50; 1; 0], VariableNames=["gain_dBi", "exceed_pct"]);
end
R.opts_seen = opts;
end
