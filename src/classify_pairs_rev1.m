function screen = classify_pairs_rev1(app, screen, radars, cfg)
%classify_pairs_rev1  Link budget category of each directed record pair.
%
%   screen = classify_pairs_rev1(app, screen, radars, cfg) adds a category
%   column, in the order of the link budget categories:
%
%     colocated   two records of one radar: same site, same radar type,
%                 and the same point (under 1 m apart)
%                 (required separation is the radar's pair offset)
%     cosited     closer than run setting cosite_distance_km, when that
%                 setting is present (required separation is the cosite
%                 setting); no pair is cosited without it
%     free_space  shorter than fspl_below_km (free-space loss, geometric
%                 takeoff angles)
%     itm         everything else (ITM point-to-point with terrain)
%
%   A pair at 0 km (under 1 m) that is neither colocated nor cosited stops
%   with retune:zeroDistance: free-space loss is -Inf there.
%
%   screen needs tx, rx, tx_type, rx_type, distance_km, same_site.
%
%   Built-ins: repmat, logical indexing.

arguments
    app
    screen table
    radars table %#ok<INUSA> kept for a later rule on records
    cfg struct
end

s = cfg.settings;
n = height(screen);
cat_ = repmat("itm", n, 1);
d = screen.distance_km;
is_free = d < s.fspl_below_km;
cat_(is_free) = "free_space";
if isfield(s, "cosite_distance_km") && isnumeric(s.cosite_distance_km)
    cat_(d < s.cosite_distance_km) = "cosited";
end
coloc = screen.same_site & screen.tx_type == screen.rx_type & d < 1e-3;   % same point (under 1 m), red team RT-15
cat_(coloc) = "colocated";

zero = d < 1e-3 & ~ismember(cat_, ["colocated", "cosited"]);
if any(zero)
    error("retune:zeroDistance", "%d pairs are at 0 km but not colocated or cosited (first: rows %s).", ...
        sum(zero), strjoin(string(find(zero, 3))', ", "));
end
screen.category = cat_;
lb_log_rev1(app, sprintf("Categories: %d colocated, %d cosited, %d free space, %d ITM", ...
    sum(cat_ == "colocated"), sum(cat_ == "cosited"), sum(cat_ == "free_space"), sum(cat_ == "itm")));
end
