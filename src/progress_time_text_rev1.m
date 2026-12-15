function s = progress_time_text_rev1(sec)
%progress_time_text_rev1  Time text for a wait bar: "45 Secs", "12 Mins", "3 Hours", "2 Days".
%
%   s = progress_time_text_rev1(sec) uses the largest unit under its limit
%   (Secs under 60 s, Mins under 60 min, Hours under 24 h, else Days),
%   rounded to a whole number; "--" when sec isn't finite (no item done yet).
%
%   Built-ins considered: duration with a format (hh:mm:ss is harder to read
%   at a glance on a wait bar, and has no days unit); string and round used.

arguments
    sec (1, 1) double
end

if ~isfinite(sec)
    s = "--";
elseif sec < 60
    s = string(round(sec)) + " Secs";
elseif sec < 3600
    s = string(round(sec/60)) + " Mins";
elseif sec < 86400
    s = string(round(sec/3600)) + " Hours";
else
    s = string(round(sec/86400)) + " Days";
end
end
