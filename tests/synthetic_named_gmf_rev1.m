function gmf = synthetic_named_gmf_rev1()
%synthetic_named_gmf_rev1  Synthetic GMF records, cleaned and named.
%
%   gmf = synthetic_named_gmf_rev1() runs make_synthetic_gmf_rev1 through
%   clean_gmf_rev1 and name_systems_rev1 (matlab_gmf_functions submodule)
%   with its gmf_system_names_rev1.csv.

here = fileparts(mfilename("fullpath"));
names = readtable(fullfile(here, "..", "external", "matlab_gmf_functions", "config", ...
    "gmf_system_names_rev1.csv"), ...
    TextType="string", Delimiter=",", ReadVariableNames=true, NumHeaderLines=0, ...
    VariableNamingRule="preserve");
gmf = name_systems_rev1([], clean_gmf_rev1([], make_synthetic_gmf_rev1()), names);
end
