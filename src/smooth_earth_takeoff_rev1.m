function elev_deg = smooth_earth_takeoff_rev1(app, h_tx_m, h_rx_m, d_km, N_s)
%smooth_earth_takeoff_rev1  Takeoff angles at both ends of a path over a smooth earth.
%
%   elev_deg = smooth_earth_takeoff_rev1(app, h_tx_m, h_rx_m, d_km, N_s)
%   returns [tx rx] elevation angles in degrees (positive up), one row per
%   path, for antennas h_tx_m and h_rx_m above a smooth earth, d_km apart.
%   For a path engine that returns no angles, such as the SEADLib ITM DLL
%   (Nick, December 15, 2026: "calculate the angles based on the smooth
%   earth").
%
%   The earth's curvature is ITM's effective curvature for surface
%   refractivity N_s (N-units):
%       gme = 157e-9 (1 - 0.04665 exp(N_s / 179.3))   per meter
%   (ITM v1.4, InitializeArea; 301 N-units gives a 4/3 earth). Each end's
%   smooth-earth horizon is at dl = sqrt(2 h / gme).
%     - Line of sight (d < dl_tx + dl_rx): each antenna looks at the other,
%       theta_tx = (h_rx - h_tx)/d - gme d / 2 and theta_rx = (h_tx -
%       h_rx)/d - gme d / 2 (radians).
%     - Beyond: each antenna looks at its own horizon, theta = -sqrt(2 h
%       gme), as in ITM area mode with no terrain irregularity.
%   The two agree at d = dl_tx + dl_rx. Heights are above ground, and the
%   ground is at the same level at both ends (smooth earth): a difference
%   in site elevation is not included.
%
%   Errors: retune:smoothEarth (distance not positive, negative height).
%
%   Built-ins: sqrt, atand-free radian math, rad2deg. No MATLAB function
%   gives smooth-earth horizon angles; matlab_itm's area mode gives only
%   the beyond-horizon case.

arguments
    app %#ok<INUSA> kept for the Movelist-style signature
    h_tx_m (:, 1) double
    h_rx_m (:, 1) double
    d_km (:, 1) double
    N_s (:, 1) double
end

if any(~(d_km > 0)) || any(h_tx_m < 0) || any(h_rx_m < 0)
    error("retune:smoothEarth", "Distances must be positive and heights not negative.");
end
gme = 157e-9 * (1 - 0.04665 * exp(N_s / 179.3));
d = 1000 * d_km;
los = d < sqrt(2 * h_tx_m ./ gme) + sqrt(2 * h_rx_m ./ gme);
t_tx = -sqrt(2 * h_tx_m .* gme) .* ones(size(d));
t_rx = -sqrt(2 * h_rx_m .* gme) .* ones(size(d));
dh = (h_rx_m - h_tx_m) .* ones(size(d));
g = gme .* ones(size(d));
t_tx(los) = dh(los) ./ d(los) - g(los) .* d(los) / 2;
t_rx(los) = -dh(los) ./ d(los) - g(los) .* d(los) / 2;
elev_deg = rad2deg([t_tx, t_rx]);
end
