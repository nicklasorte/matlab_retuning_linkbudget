function screen = smooth_earth_screen_rev1(app, pairs, radars, cfg, otr, opts)
%smooth_earth_screen_rev1  Smooth-earth screen: which pairs need a terrain link budget.
%
%   screen = smooth_earth_screen_rev1(app, pairs, radars, cfg, otr) adds
%   these columns to the pair table from build_pair_list_rev1:
%
%     rpl_db      required path loss, dB:
%                 Pt - Lt + Gt + Gr - Lr - N - I/N - FDR, where FDR is
%                 the run setting se_fdr_db when present (0 dB: no
%                 rejection assumed) and the on-tune rejection OTR otherwise
%                 (Pt, Lt, Lr, N from cfg.systems; I/N from cfg.pairs for the
%                 type pair; OTR from otr, fdr_type_pairs_rev1, used only without se_fdr_db). With
%                 se_mag_rule "mainbeam", Gt + Gr is the sum of the two
%                 main-beam gains, the most coupling possible.
%     n0_nunits   sea-level surface refractivity N0 at the path midpoint
%                 (itm_surface_refractivity_rev1, ITU-R P.452 N050 map;
%                 midpoint by reckon on WGS-84, as itm_pathloss_rev1 does)
%     se_model    "itm_area_dh0" or "fspl"
%     se_loss_db  smooth-earth basic transmission loss at the pair distance:
%                 ITM v1.4 area mode (itm_area_rev1) with terrain irregularity
%                 0 m, or free-space loss for paths shorter than fspl_below_km
%     within_se   se_loss_db < rpl_db: the pair could interfere and gets a
%                 terrain link budget row
%     se_limit_km distance at which the smooth-earth loss equals rpl_db
%                 (within_se pairs only; NaN otherwise; Inf if beyond the
%                 2000 km ITM range)
%
%   Run settings used (cfg.settings): se_freq_mhz, se_mag_rule,
%   fspl_below_km, itm_reliability_pct, itm_confidence_pct,
%   itm_radio_climate, itm_mode_of_variability, polarization,
%   ground_permittivity, ground_conductivity_s_per_m.
%
%   Name-value options:
%     parallel     true to use parfor (false)
%     solve_limit  true (default) solves se_limit_km for within_se pairs
%
%   Built-ins: reckon (midpoint), fzero (limit, on log10 distance),
%   parfor. ITM itself is matlab_itm (itm_area_rev1).

arguments
    app
    pairs table
    radars table
    cfg struct
    otr table
    opts.parallel (1,1) logical = false
    opts.solve_limit (1,1) logical = true
end

s = cfg.settings;
need = ["se_freq_mhz", "se_mag_rule", "fspl_below_km", "itm_reliability_pct", "itm_confidence_pct", ...
    "itm_radio_climate", "itm_mode_of_variability", "polarization", "ground_permittivity", ...
    "ground_conductivity_s_per_m"];
missing = need(~isfield(s, need));
if ~isempty(missing)
    error("retune:linkBudgetConfig", "Run settings missing: %s", strjoin(missing, ", "));
end
if string(s.se_mag_rule) ~= "mainbeam"
    error("retune:linkBudgetConfig", "se_mag_rule must be ""mainbeam"" in rev1.");
end
itm = itm_options(s);
f = s.se_freq_mhz;

% --- Required path loss per pair.
sys = cfg.systems;
[~, it] = ismember(pairs.tx_type, sys.radar_type);
[~, ir] = ismember(pairs.rx_type, sys.radar_type);
if any(it == 0 | ir == 0)
    error("retune:linkBudgetConfig", "A radar type in the pair list has no radar_systems row.");
end
pk = cfg.pairs.tx_type + "|" + cfg.pairs.rx_type;
[ok, ip] = ismember(pairs.tx_type + "|" + pairs.rx_type, pk);
ok_o = ismember(pairs.tx_type + "|" + pairs.rx_type, otr.tx_type + "|" + otr.rx_type);
if ~all(ok) || ~all(ok_o)
    error("retune:linkBudgetConfig", "A type pair has no pair_inputs or OTR row.");
end
[~, io] = ismember(pairs.tx_type + "|" + pairs.rx_type, otr.tx_type + "|" + otr.rx_type);
% FDR assumed in the screen: run setting se_fdr_db when present (for
% example 0 dB, no rejection at all), otherwise the on-tune rejection.
if isfield(s, "se_fdr_db")
    if ~isnumeric(s.se_fdr_db) || ~isscalar(s.se_fdr_db) || ~isfinite(s.se_fdr_db)
        error("retune:linkBudgetConfig", "Run setting se_fdr_db must be a number (dB).");
    end
    fdr_screen = repmat(s.se_fdr_db, height(pairs), 1);
else
    fdr_screen = otr.otr_db(io);
end
rpl = sys.tx_peak_power_dbm(it) - sys.tx_loss_db(it) + sys.mainbeam_gain_dbi(it) ...
    + sys.mainbeam_gain_dbi(ir) - sys.rx_loss_db(ir) - sys.rx_noise_dbm(ir) ...
    - cfg.pairs.in_db(ip) - fdr_screen;

% --- Midpoint refractivity (ITU-R P.452 N050), as itm_pathloss_rev1.
ell = wgs84Ellipsoid("km");
[lat_m, lon_m] = reckon(radars.lat_deg(pairs.tx), radars.lon_deg(pairs.tx), ...
    pairs.distance_km/2, pairs.az_tx_deg, ell);
n0 = itm_surface_refractivity_rev1(lat_m, lon_m);
n0 = n0(:);

% --- Smooth-earth loss at each pair's distance.
d = pairs.distance_km;
h_t = radars.ant_height_m(pairs.tx);
h_r = radars.ant_height_m(pairs.rx);
np = height(pairs);
loss = zeros(np, 1);
is_fs = d < s.fspl_below_km;
loss(is_fs) = fspl_db(f, d(is_fs));
idx = find(~is_fs);
% Slice before the loop so parfor sends each worker only its rows.
ht_i = h_t(idx); hr_i = h_r(idx); d_i = d(idx); n0_i = n0(idx);
li = zeros(numel(idx), 1);
prog = parfor_progress_rev1(app, "Smooth-earth screen", numel(idx));
pq = prog.queue;
blk = prog.block(numel(idx));      % one message per block, not per pair
if opts.parallel
    parfor k = 1:numel(idx)
        li(k) = area_loss(ht_i(k), hr_i(k), d_i(k), f, n0_i(k), itm);
        if mod(k, blk) == 0
            send(pq, blk);
        end
    end
    prog.step(numel(idx) - blk*floor(numel(idx)/blk));
else
    for k = 1:numel(idx)
        li(k) = area_loss(ht_i(k), hr_i(k), d_i(k), f, n0_i(k), itm);
        prog.step();
    end
end
prog.finish();
loss(idx) = li;
within = loss < rpl;

% --- Smooth-earth limit for the pairs inside it.
lim = NaN(np, 1);
if opts.solve_limit
    w = find(within);
    ht_w = h_t(w); hr_w = h_r(w); d_w = d(w); n0_w = n0(w); rpl_w = rpl(w);
    lw = NaN(numel(w), 1);
    fs_lim = s.fspl_below_km;
    prog = parfor_progress_rev1(app, "Smooth-earth limits", numel(w));
    pq = prog.queue;
    blk = prog.block(numel(w));
    if opts.parallel
        parfor k = 1:numel(w)
            lw(k) = solve_limit(ht_w(k), hr_w(k), d_w(k), f, n0_w(k), rpl_w(k), itm, fs_lim);
            if mod(k, blk) == 0
                send(pq, blk);
            end
        end
        prog.step(numel(w) - blk*floor(numel(w)/blk));
    else
        for k = 1:numel(w)
            lw(k) = solve_limit(ht_w(k), hr_w(k), d_w(k), f, n0_w(k), rpl_w(k), itm, fs_lim);
            prog.step();
        end
    end
    prog.finish();
    lim(w) = lw;
end

screen = pairs;
screen.rpl_db = rpl;
screen.n0_nunits = n0;
screen.se_model = repmat("itm_area_dh0", np, 1);
screen.se_model(is_fs) = "fspl";
screen.se_loss_db = loss;
screen.within_se = within;
screen.se_limit_km = lim;
lb_log_rev1(app, sprintf("Smooth-earth screen: %d of %d pairs inside their limit (%d free space)", ...
    sum(within), np, sum(is_fs)));
end

% -------------------------------------------------------------------------
function itm = itm_options(s)
climates = ["equatorial", "continental subtropical", "maritime subtropical", "desert", ...
    "continental temperate", "maritime temperate over land", "maritime temperate over sea"];
c = find(lower(string(s.itm_radio_climate)) == climates);
if isempty(c)
    error("retune:linkBudgetConfig", "Unknown itm_radio_climate: %s", string(s.itm_radio_climate));
end
modes = ["single message", "accidental", "mobile", "broadcast"];
m = find(lower(string(s.itm_mode_of_variability)) == modes) - 1;
if isempty(m)
    error("retune:linkBudgetConfig", "Unknown itm_mode_of_variability: %s", string(s.itm_mode_of_variability));
end
pol = find(lower(string(s.polarization)) == ["horizontal", "vertical"]) - 1;
if isempty(pol)
    error("retune:linkBudgetConfig", "Unknown polarization: %s", string(s.polarization));
end
itm = struct(rel=s.itm_reliability_pct, conf=s.itm_confidence_pct, climate=c, mdvar=m, ...
    pol=pol, eps=s.ground_permittivity, sigma=s.ground_conductivity_s_per_m);
end

function L = area_loss(h_t, h_r, d, f, n0, itm)
% ITM area mode, terrain irregularity 0 m (smooth earth). validity "off":
% distances past 2000 km still return a (very large) loss.
L = itm_area_rev1(h_t, h_r, d, 0, f, itm.rel, N_0=n0, climate=itm.climate, ...
    polarization=itm.pol, epsilon=itm.eps, sigma=itm.sigma, mdvar=itm.mdvar, ...
    confidence=itm.conf, validity="off");
end

function L = fspl_db(f_mhz, d_km)
L = 32.45 + 20*log10(f_mhz) + 20*log10(d_km);
end

function lim = solve_limit(h_t, h_r, d, f, n0, rpl, itm, fs_lim)
% Distance where the smooth-earth loss equals rpl. Loss rises with
% distance (checked for area mode with delta h = 0), so fzero on log10(d)
% between the pair distance and 2000 km finds the one crossing.
% Built-ins considered: fzero (used); fminbnd would need a squared error.
d_max = 2000;
if area_loss(h_t, h_r, d_max, f, n0, itm) < rpl
    lim = Inf;
    return
end
lo = max(d, fs_lim);
if lo == fs_lim && fspl_db(f, fs_lim) >= rpl
    lim = 10^((rpl - 32.45 - 20*log10(f))/20);    % crossing inside the free-space range
    return
end
g = @(x) area_loss(h_t, h_r, 10^x, f, n0, itm) - rpl;
x = fzero(g, [log10(lo), log10(d_max)], optimset(TolX=1e-6));
lim = 10^x;
end
