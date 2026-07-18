function state = preprocess_mesh(mesh_path)
if nargin ~= 1 || ~is_text_scalar(mesh_path) || ~isfile(mesh_path)
    error("hierarchical:MissingMesh", ...
        "Mesh does not exist or is not a readable file.");
end

try
    mesh = stlread(mesh_path);
    points_original = mesh.Points;
    connectivity = mesh.ConnectivityList;
catch
    error("hierarchical:UnreadableMesh", ...
        "Unable to read mesh: %s", string(mesh_path));
end

if ~(isnumeric(points_original) && isreal(points_original) && ...
        ismatrix(points_original) && size(points_original, 2) == 3 && ...
        ~isempty(points_original) && all(isfinite(points_original), "all"))
    error("hierarchical:InvalidMeshState", ...
        "Mesh points must be a finite real N-by-3 numeric matrix.");
end
if ~(isnumeric(connectivity) && isreal(connectivity) && ...
        ismatrix(connectivity) && size(connectivity, 2) == 3 && ...
        ~isempty(connectivity) && all(isfinite(connectivity), "all"))
    error("hierarchical:InvalidMeshState", ...
        "Mesh connectivity must be a finite real face matrix.");
end

num_points = size(points_original, 1);
center = sum(points_original) / num_points;
amended = points_original - center;
x = amended(:, 1);
y = amended(:, 2);
z = amended(:, 3);
C = [sum(x .* x), sum(x .* y), sum(x .* z); ...
    sum(x .* y), sum(y .* y), sum(y .* z); ...
    sum(x .* z), sum(y .* z), sum(z .* z)];
if any(~isfinite(C), "all")
    error("hierarchical:InvalidMeshState", ...
        "Mesh covariance contains NaN or Inf.");
end

[e_vector, ~] = eig(C);
pca_points = [amended * e_vector(:, 1), ...
    amended * e_vector(:, 2), amended * e_vector(:, 3)];
[pca_points(:, 1), pca_points(:, 2), pca_points(:, 3)] = ...
    Dire_corr(pca_points(:, 1), pca_points(:, 2), pca_points(:, 3));
points_shifted = pca_points - min(pca_points) + max(pca_points);
if ~isreal(points_shifted) || any(~isfinite(points_shifted), "all")
    error("hierarchical:InvalidMeshState", ...
        "PCA preprocessing produced a nonfinite state.");
end

x = points_shifted(:, 1);
y = points_shifted(:, 2);
z = points_shifted(:, 3);
r = sqrt(x .* x + y .* y + z .* z);
if any(r == 0)
    error("hierarchical:ZeroRadius", ...
        "Preprocessed mesh contains a zero-radius vertex.");
end
if ~isreal(r) || any(~isfinite(r))
    error("hierarchical:InvalidMeshState", ...
        "Preprocessed radii contain NaN or Inf.");
end

theta = acos(z ./ r);
phi = atan(y ./ x);
r = r / (mean(r) / 1000);
if ~isreal(r) || ~isreal(theta) || ~isreal(phi) || ...
        any(~isfinite([r; theta; phi]))
    error("hierarchical:InvalidMeshState", ...
        "Spherical preprocessing produced a nonfinite state.");
end

points = spherical_to_points(r, theta, phi);
if any(~isfinite(points), "all")
    error("hierarchical:InvalidMeshState", ...
        "Preprocessing produced NaN or Inf.");
end

state = struct("mesh_path", string(mesh_path), ...
    "points_original", points_original, "points", points, ...
    "connectivity", connectivity, "r", r, "theta", theta, "phi", phi);
end

function valid = is_text_scalar(value)
valid = (isstring(value) && isscalar(value) && ~ismissing(value)) || ...
    (ischar(value) && isrow(value) && ~isempty(value));
end
