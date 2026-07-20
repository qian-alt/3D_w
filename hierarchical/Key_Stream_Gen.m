function z = Key_Stream_Gen(key, level, T)
%KEY_STREAM_GEN Derive a deterministic normal stream from a layer key.

if nargin ~= 3 || ~is_valid_key(key) || ~is_valid_level(level) || ...
        ~is_positive_integer_scalar(T)
    error("hierarchical:InvalidKeyStreamInput", ...
        "Key, level, and T must define a valid key-derived stream.");
end

key = key(:);
level = string(level);
T = double(T);
uniform_count = 2 * ceil(T / 2);
uniforms = zeros(uniform_count, 1);
label_bytes = uint8(char("3D_w/ELUT/v1/" + level));
counter = uint64(1);
next = 1;

while next <= uniform_count
    counter_bytes = encode_counter(counter);
    digest = SHA3_256([key; label_bytes(:); counter_bytes]);
    for offset = [1, 8, 15, 22]
        if next > uniform_count
            break;
        end
        uniforms(next) = digest_uniform(digest(offset:offset + 6));
        next = next + 1;
    end
    counter = counter + uint64(1);
end

z = zeros(uniform_count, 1);
for index = 1:2:uniform_count
    magnitude = sqrt(-2 * log(uniforms(index)));
    angle = 2 * pi * uniforms(index + 1);
    z(index) = magnitude * cos(angle);
    z(index + 1) = magnitude * sin(angle);
end
z = z(1:T);
end

function valid = is_valid_key(value)
valid = isa(value, "uint8") && isreal(value) && isvector(value) && ...
    numel(value) == 32 && (isequal(size(value), [32, 1]) || ...
    isequal(size(value), [1, 32]));
end

function valid = is_valid_level(value)
valid_text = (isstring(value) && isscalar(value) && ~ismissing(value)) || ...
    (ischar(value) && isrow(value));
valid = valid_text && any(string(value) == ["master", "trans", "suff"]);
end

function valid = is_positive_integer_scalar(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && ...
    isfinite(value) && value > 0 && value == floor(value);
end

function bytes = encode_counter(counter)
bytes = zeros(8, 1, "uint8");
for index = 1:8
    shift = 8 * (8 - index);
    bytes(index) = uint8(bitand(bitshift(counter, -shift), uint64(255)));
end
end

function u = digest_uniform(group)
prefix = 0;
for index = 1:6
    prefix = prefix * 256 + double(group(index));
end
value = prefix * 32 + floor(double(group(7)) / 8);
u = Key_Stream_Uniform(value);
end
