function R = fake_mag_pct_rev1(T_tx, T_rx, el_tx, el_rx, opts)
%fake_mag_pct_rev1  Like fake_mag_rev1, plus pct/1000 so percentiles differ.
R = fake_mag_rev1(T_tx, T_rx, el_tx, el_rx, opts);
vn = "p" + replace(compose("%.10g", opts.pct), ".", "_");
for k = 1:numel(vn)
    R.pct.(vn(k)) = R.pct.(vn(k)) + opts.pct(k)/1000;
end
end
