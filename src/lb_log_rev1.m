function lb_log_rev1(app, msg)
%lb_log_rev1  Log a progress message to the app text box or the command window.
%
%   lb_log_rev1(app, msg) sends msg to disp_progress (Basic_Functions) when
%   app is an App Designer app, and prints it otherwise (app = [] for
%   headless runs and tests).
%
%   Built-ins considered: disp, fprintf (used for headless runs).

arguments
    app
    msg (1,1) string
end

if ~isempty(app) && isobject(app) && exist("disp_progress", "file") == 2
    disp_progress(app, char(msg));
else
    fprintf("%s  %s\n", string(datetime("now", Format="HH:mm:ss")), msg);
end
end
