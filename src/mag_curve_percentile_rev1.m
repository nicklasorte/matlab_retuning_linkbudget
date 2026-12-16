function g = mag_curve_percentile_rev1(curve, pct)
%mag_curve_percentile_rev1  Mutual antenna gain at percentiles, read from one exceedance curve.
%
%   g = mag_curve_percentile_rev1(curve, pct) returns, for each percentile
%   p in pct, the smallest gain_dBi whose exceedance is at most 100 - p
%   percent, with the 1e-13 allowance (as a probability) that
%   mag_pair_cdf_rev1 uses. curve is one pair's envelope curve from
%   mag_pair_cdf_rev1 with return_curve (gain_dBi ascending, exceed_pct =
%   100 P(MAG > gain_dBi), nonincreasing). That's the rule
%   mag_pair_cdf_rev1 applies to each mode pair before taking the largest,
%   and the curve is the largest exceedance over mode pairs, so the result
%   is the same envelope percentile.
%
%   g  1-by-numel(pct), dBi
%
%   Errors: retune:magCurve (no curve rows, gains not ascending,
%   percentiles outside 0 to 100).
%
%   Built-ins considered: interp1 (would interpolate between bins, which
%   mag_pair_cdf_rev1 does not); find on a logical, first true.
arguments
    curve table
    pct (1, :) double
end
if height(curve) == 0
    error("retune:magCurve", "The curve has no rows.");
end
gain = curve.gain_dBi(:);
e = curve.exceed_pct(:)/100;
if any(diff(gain) <= 0)
    error("retune:magCurve", "Curve gains must be strictly ascending.");
end
if any(pct <= 0 | pct >= 100)
    error("retune:magCurve", "Percentiles must be above 0 and below 100.");
end
g = NaN(1, numel(pct));
for j = 1:numel(pct)
    b = find(e <= 1 - pct(j)/100 + 1e-13, 1, "first");
    if isempty(b)
        b = numel(gain);    % past the curve's end; mag_pair_cdf_rev1 keeps one bin past the last nonzero exceedance
    end
    g(j) = gain(b);
end
end
