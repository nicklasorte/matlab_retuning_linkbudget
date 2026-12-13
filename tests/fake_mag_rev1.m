function R = fake_mag_rev1(T_tx, T_rx, el_tx, el_rx, opts)
%fake_mag_rev1  Stand-in for mag_pair_cdf_rev1 in tests.
%   MAG = T_tx.g + T_rx.g + 10*el_tx + el_rx, one column per percentile,
%   named like mag_pair_cdf_rev1 (p99_99 for 99.99).
vn = "p" + replace(compose("%.10g", opts.pct), ".", "_");
v = T_tx.g + T_rx.g + 10*el_tx(:) + el_rx(:);
R.pct = [table(el_tx(:), el_rx(:), VariableNames=["el_tx_deg", "el_rx_deg"]), ...
    array2table(repmat(v, 1, numel(opts.pct)), VariableNames=vn)];
R.bias_dB = 0.1;
end
