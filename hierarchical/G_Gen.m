function [G, index_G] = G_Gen(T, L, S)
%G_GEN Generate original-style random one-hot LUT assignments.
%   This function consumes the active global RNG stream. Seed it before use
%   when reproducible assignments are required.

if ~is_valid_integer_parameter(T) || ...
        ~is_valid_integer_parameter(L) || ...
        ~is_valid_integer_parameter(S)
    error("hierarchical:InvalidIntegerParameter", ...
        "T, L, and S must be finite positive integers at most flintmax.");
end

T = double(T);
L = double(L);
S = double(S);
if T < L * S
    error("hierarchical:InsufficientLutAssignments", ...
        "T must be at least L*S.");
end

missing = 1;
index_G = zeros(T, 1);
while ~isempty(missing)
    G = zeros(T, L);
    for index = 1:T
        column = randi([1, L]);
        G(index, column) = 1;
        index_G(index) = column;
    end
    missing = find(sum(G, 1) < S, 1);
end
end

function valid = is_valid_integer_parameter(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value <= flintmax("double") && ...
    value == floor(value);
end
