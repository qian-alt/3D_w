function points = spherical_to_points(r, theta, phi)
if nargin ~= 3
    error("hierarchical:InvalidSphericalInput", ...
        "r, theta, and phi must be finite real numeric vectors.");
end
if ~isequal(size(r), size(theta), size(phi))
    error("hierarchical:SphericalSizeMismatch", ...
        "r, theta, and phi must have the same size.");
end
if ~is_finite_real_vector(r) || ~is_finite_real_vector(theta) || ...
        ~is_finite_real_vector(phi)
    error("hierarchical:InvalidSphericalInput", ...
        "r, theta, and phi must be finite real numeric vectors.");
end

r = double(r(:));
theta = double(theta(:));
phi = double(phi(:));
points = [r .* sin(theta) .* cos(phi), ...
    r .* sin(theta) .* sin(phi), r .* cos(theta)];
if any(~isfinite(points), "all")
    error("hierarchical:InvalidSphericalInput", ...
        "Spherical conversion produced NaN or Inf.");
end
end

function valid = is_finite_real_vector(value)
valid = isnumeric(value) && isreal(value) && isvector(value) && ...
    ~isempty(value) && all(isfinite(value));
end
