function g = fake_gain_sync_rev1(ant, az_to_deg, el_to_deg, st)
%fake_gain_sync_rev1  Stand-in for antenna_gain_rev1 in tests.
%   Gain (dBi) = ant.main inside +/- ant.half_bw deg of boresight in
%   azimuth, ant.side (if present) for off-axis angles in ant.side_deg
%   ([lo hi], either side), 0 elsewhere, plus ant.el_slope * elevation.
%   el_to_deg may be a 1-by-P row (one column per elevation), like
%   antenna_gain_rev1.
az_off = abs(wrapTo180(az_to_deg - st.mech_az));
a = ant.main * (az_off <= ant.half_bw + 1e-9);
if isfield(ant, "side")
    a = a + ant.side * (az_off >= ant.side_deg(1) - 1e-9 & az_off <= ant.side_deg(2) + 1e-9);
end
g = a + ant.el_slope * el_to_deg;
end
