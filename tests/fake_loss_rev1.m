function [loss_db, elev_deg, mode_code] = fake_loss_rev1(tx, rx)
%fake_loss_rev1  Stand-in for ITM in tests: loss = 100 + h_tx + 2 h_rx.
%   Adds the number of paths to a counter file named by PL_FAKE_COUNT.
loss_db = 100 + tx(:, 3) + 2*rx(:, 3);
elev_deg = [tx(:, 3), rx(:, 3)]/100;
mode_code = ones(size(tx, 1), 1);
f = getenv("PL_FAKE_COUNT");
if f == "" || ~isfolder(fileparts(f))
    return    % no counter here (pool workers can hold a stale path)
end
n = 0;
if isfile(f)
    n = str2double(strtrim(fileread(f)));
end
writelines(string(n + size(tx, 1)), f);
end
