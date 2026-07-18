function metrics = mesh_quality_metrics(reference, candidate)
if nargin ~= 2 || ~is_valid_metric_input(reference) || ...
        ~is_valid_metric_input(candidate)
    error("hierarchical:InvalidMetricInput", ...
        "Metric inputs must be nonempty finite real numeric arrays.");
end
if ~isequal(size(reference), size(candidate))
    error("hierarchical:MetricSizeMismatch", ...
        "Reference and candidate must have the same shape.");
end

reference = double(reference);
difference = double(candidate) - reference;
noise_power = sum(difference .^ 2, "all");
if noise_power == 0
    snr_db = Inf;
else
    snr_db = 10 * log10(sum(reference .^ 2, "all") / noise_power);
end

metrics = struct( ...
    "mse", mean(difference .^ 2, "all"), ...
    "mae", mean(abs(difference), "all"), ...
    "snr_db", snr_db);
end

function valid = is_valid_metric_input(value)
valid = isnumeric(value) && isreal(value) && ~isempty(value) && ...
    all(isfinite(value), "all");
end
