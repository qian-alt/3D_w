function layers = generate_layer_luts(T, sigma, seeds)
names = ["master", "trans", "suff"];
valid_sigma = isstruct(sigma) && isscalar(sigma) && ...
    all(isfield(sigma, names));
if valid_sigma
    sigma_values = [sigma.master, sigma.trans, sigma.suff];
    valid_sigma = isnumeric(sigma_values) && isreal(sigma_values) && ...
        numel(sigma_values) == 3 && all(isfinite(sigma_values)) && ...
        sigma_values(1) > 0 && sigma_values(1) <= sigma_values(2) && ...
        sigma_values(2) <= sigma_values(3);
end
if ~valid_sigma
    error("hierarchical:InvalidSigmaOrder", ...
        "Expected 0 < sigma.master <= sigma.trans <= sigma.suff.");
end

layers = struct();
for name = names
    stream = RandStream("mt19937ar", "Seed", seeds.(name));
    layers.(name) = sigma.(name) .* randn(stream, T, 1);
end

if any(~isfinite([layers.master; layers.trans; layers.suff]))
    error("hierarchical:InvalidLayerLut", ...
        "Generated ELUT contains NaN or Inf.");
end
end
