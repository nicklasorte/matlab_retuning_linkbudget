function [loss_db, elev_deg, mode_code] = itm_seadlib_compute_rev1(tx, rx, sig, opts)
%itm_seadlib_compute_rev1  ITM path loss from the SEADLib DLL, with smooth-earth takeoff angles.
%
%   [loss_db, elev_deg, mode_code] = itm_seadlib_compute_rev1(tx, rx, sig)
%   computes ITM point-to-point loss for each row of tx and rx ([lat_deg,
%   lon_deg, height_m above ground]) with SEADLib's ITMAcs.ITMP2P
%   ITMp2pAryRels and the USGS terrain in sig.seadlib_dir (C:\USGS), the
%   engine of ITMP2P_mechanism_rev4_embed_height (Nick, December 15, 2026:
%   a tf_itm_dll flag for the pipeline). It's the compute_fn for
%   pathloss_cache_rev1 and run_rx_pieces_rev1. Windows only.
%
%   Inputs passed to the DLL come from the link budget settings, the same
%   ones matlab_itm gets (Nick: link budget settings, not SEADLib's own):
%   sig.f_mhz, sig.reliability and sig.confidence (percent; the DLL takes
%   fractions), sig.climate (code 1-7), sig.epsilon, sig.sigma,
%   sig.polarization, and the sea-level refractivity N_0 at the geodesic
%   midpoint (ITU-R P.452 N050, itm_surface_refractivity_rev1 in
%   matlab_itm). The DLL has no mode-of-variability input.
%
%   Takeoff angles: the DLL returns none, so elev_deg ([tx rx], degrees)
%   comes from smooth_earth_takeoff_rev1 with N_s = N_0 (Nick: "calculate
%   the angles based on the smooth earth").
%
%   SEADLib reports a failed path as 1000 dB (or 999, Inf) or mode 333
%   without raising an error; here any such value, or NaN, stops the run
%   (retune:seadlib).
%
%   Name-value option progress: a function progress(n), called with 1 after
%   each path (pathloss_cache_rev1 passes the wait bar's; Nick, December
%   15, 2026: update the wait bar for each path calculated).
%
%   Name-value options (tests): call_fn, a function [loss, mode] =
%   fn(TxHtm, RxHtm, Refrac, Conduct, Dielectric, FreqMHz, RadClim, Tpol,
%   ConfPct, RelPct, TxLat, TxLon, RxLat, RxLon, TerHandler, TerDirectory)
%   in place of the DLL; n0_fn, a function N_0 = fn(lat, lon) in place of
%   itm_surface_refractivity_rev1.
%
%   Built-ins: NET.addAssembly (.NET DLL), distance and reckon with
%   wgs84Ellipsoid (Mapping Toolbox; geodesic distance and midpoint).

arguments
    tx (:, 3) double {mustBeFinite}
    rx (:, 3) double {mustBeFinite}
    sig (1, 1) struct
    opts.call_fn = []
    opts.n0_fn = []
    opts.progress = []
end

n = size(tx, 1);
if size(rx, 1) ~= n
    error("retune:seadlib", "tx and rx must have the same number of rows.");
end
call = opts.call_fn;
if isempty(call)
    call = dll_call(sig);
end
n0_fn = opts.n0_fn;
if isempty(n0_fn)
    n0_fn = @itm_surface_refractivity_rev1;
end
ter_dir = char(strip(string(sig.seadlib_dir), "right", "\") + "\");
tpol = int32(lower(string(sig.polarization)) == "vertical" || isequal(sig.polarization, 1));
ell = wgs84Ellipsoid("m");
[d_m, az] = distance(tx(:, 1), tx(:, 2), rx(:, 1), rx(:, 2), ell);
[mid_lat, mid_lon] = reckon(tx(:, 1), tx(:, 2), d_m / 2, az, ell);

loss_db = NaN(n, 1);
mode_code = NaN(n, 1);
N_0 = NaN(n, 1);
for k = 1:n    % one DLL call per path; built-ins considered: the DLL takes one path a call
    N_0(k) = n0_fn(mid_lat(k), mid_lon(k));
    [L, m] = call(tx(k, 3), rx(k, 3), N_0(k), sig.sigma, sig.epsilon, sig.f_mhz, int32(sig.climate), tpol, ...
        sig.confidence / 100, sig.reliability / 100, tx(k, 1), tx(k, 2), rx(k, 1), rx(k, 2), int32(1), ter_dir);
    L = double(L);
    m = double(m);
    if any(~isfinite(L)) || any(L >= 999) || m == 333
        error("retune:seadlib", "SEADLib failed on path %d (%.5f, %.5f) to (%.5f, %.5f): loss %g dB, mode %g.", ...
            k, tx(k, 1), tx(k, 2), rx(k, 1), rx(k, 2), L(1), m);
    end
    loss_db(k) = L(1);
    mode_code(k) = m;
    if ~isempty(opts.progress)
        opts.progress(1);
    end
end
elev_deg = smooth_earth_takeoff_rev1([], tx(:, 3), rx(:, 3), d_m / 1000, N_0);
end

function call = dll_call(sig)
% The DLL's ITMp2pAryRels, loaded once per MATLAB process (each pool worker loads its own).
persistent itmp
if ~ispc
    error("retune:seadlib", "The SEADLib ITM DLL runs only on Windows (tf_itm_dll); this is %s.", computer);
end
if isempty(itmp)
    if isdeployed
        dll = which("SEADLib.dll");
    else
        dll = fullfile(string(sig.seadlib_dir), "SEADLib.dll");
    end
    if dll == "" || ~isfile(dll)
        error("retune:seadlib", "SEADLib.dll not found (%s).", dll);
    end
    if ~isfolder(sig.seadlib_dir)
        error("retune:seadlib", "USGS terrain folder not found: %s", sig.seadlib_dir);
    end
    NET.addAssembly(char(dll));
    itmp = ITMAcs.ITMP2P;
end
obj = itmp;
call = @(varargin) dll_one(obj, varargin{:});
end

function [L, m] = dll_one(itmp, varargin)
[L, m] = itmp.ITMp2pAryRels(varargin{:});
end
