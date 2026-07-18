function DLUT = build_composite_dlut(layers, WLUT, access_level)
level = validate_access_level(access_level);

names = ["master", "trans", "suff"];
if ~(isstruct(layers) && isscalar(layers) && all(isfield(layers, names)))
    error("hierarchical:InvalidCompositeLut", ...
        "Layers must contain master, trans, and suff LUTs.");
end

for name = names
    if ~is_valid_lut(layers.(name))
        error("hierarchical:InvalidCompositeLut", ...
            "Every layer LUT must be a finite real numeric column vector.");
    end
end
if ~is_valid_lut(WLUT)
    error("hierarchical:InvalidCompositeLut", ...
        "WLUT must be a finite real numeric column vector.");
end

lengths = [numel(layers.master), numel(layers.trans), ...
    numel(layers.suff), numel(WLUT)];
if any(lengths ~= lengths(1))
    error("hierarchical:LutSizeMismatch", ...
        "All layer LUTs and WLUT must have equal lengths.");
end

master = double(layers.master);
trans = double(layers.trans);
suff = double(layers.suff);
watermark = double(WLUT);
switch level
    case "sufficient"
        DLUT = -suff + watermark;
    case "transparent"
        DLUT = -(suff + trans) + watermark;
    case "master"
        DLUT = -(suff + trans + master) + watermark;
end

if any(~isfinite(DLUT))
    error("hierarchical:InvalidCompositeLut", ...
        "Composite DLUT contains NaN or Inf.");
end
end

function level = validate_access_level(access_level)
valid_scalar = (isstring(access_level) && isscalar(access_level)) || ...
    (ischar(access_level) && isrow(access_level));
if ~valid_scalar
    error("hierarchical:InvalidAccessLevel", ...
        "Access level must be sufficient, transparent, or master.");
end

level = string(access_level);
if ~any(level == ["sufficient", "transparent", "master"])
    error("hierarchical:InvalidAccessLevel", ...
        "Access level must be sufficient, transparent, or master.");
end
end

function valid = is_valid_lut(value)
valid = isnumeric(value) && isreal(value) && iscolumn(value) && ...
    ~isempty(value) && all(isfinite(value));
end
