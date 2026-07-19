function [DLUT_suff, DLUT_trans, DLUT_master] = DLUT_3L_Gen( ...
        ELUT_master, ELUT_trans, ELUT_suff, WLUT)
%DLUT_3L_GEN Build personalized composite decryption LUTs for three levels.
%   Outputs correspond to sufficient, transparent, and master access.

layers = struct("master", ELUT_master, "trans", ELUT_trans, ...
    "suff", ELUT_suff);
DLUT_suff = build_composite_dlut(layers, WLUT, "sufficient");
DLUT_trans = build_composite_dlut(layers, WLUT, "transparent");
DLUT_master = build_composite_dlut(layers, WLUT, "master");
end
