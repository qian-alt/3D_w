function digest = SHA3_256(data)
%SHA3_256 Compute SHA3-256 for a uint8 vector.
%   This is a self-contained Keccak-f[1600] implementation. It does not
%   use Java, a toolbox provider, an external process, or another hash.

if nargin ~= 1 || ~is_valid_byte_vector(data)
    error("hierarchical:InvalidCryptoInput", ...
        "SHA3_256 input must be a real uint8 vector.");
end

rate = 136;
message = uint8(data(:));
padding_length = rate - mod(numel(message), rate);
padded = [message; zeros(padding_length, 1, "uint8")];
padded(numel(message) + 1) = bitxor( ...
    padded(numel(message) + 1), uint8(6));
padded(end) = bitor(padded(end), uint8(128));

persistent round_constants rotations
if isempty(round_constants)
    round_constants = keccak_round_constants();
    rotations = keccak_rotation_offsets();
end

state = zeros(25, 1, "uint64");
for block_start = 1:rate:numel(padded)
    block = padded(block_start:block_start + rate - 1);
    for lane = 0:16
        x = mod(lane, 5);
        y = floor(lane / 5);
        lane_index = x + 5 * y + 1;
        lane_value = uint64(0);
        for byte_index = 0:7
            lane_value = bitor(lane_value, bitshift( ...
                uint64(block(8 * lane + byte_index + 1)), 8 * byte_index));
        end
        state(lane_index) = bitxor(state(lane_index), lane_value);
    end
    state = keccak_f1600(state, round_constants, rotations);
end

digest = zeros(32, 1, "uint8");
for byte_index = 0:31
    lane = floor(byte_index / 8);
    y = floor(lane / 5);
    x = mod(lane, 5);
    lane_index = x + 5 * y + 1;
    shift = 8 * mod(byte_index, 8);
    digest(byte_index + 1) = uint8(bitand( ...
        bitshift(state(lane_index), -shift), uint64(255)));
end
end

function valid = is_valid_byte_vector(value)
valid = isa(value, "uint8") && isreal(value) && isvector(value);
end

function state = keccak_f1600(state, round_constants, rotations)
column_parity = zeros(5, 1, "uint64");
theta_delta = zeros(5, 1, "uint64");
permuted = zeros(25, 1, "uint64");

for round = 1:24
    for x = 1:5
        column_parity(x) = bitxor(bitxor(state(x), state(x + 5)), ...
            bitxor(bitxor(state(x + 10), state(x + 15)), state(x + 20)));
    end

    for x = 1:5
        previous = mod(x - 2, 5) + 1;
        next = mod(x, 5) + 1;
        theta_delta(x) = bitxor(column_parity(previous), ...
            rotl64(column_parity(next), 1));
    end
    for x = 1:5
        for y = 0:4
            state(x + 5 * y) = bitxor(state(x + 5 * y), theta_delta(x));
        end
    end
    for x = 0:4
        for y = 0:4
            new_x = y;
            new_y = mod(2 * x + 3 * y, 5);
            source = x + 5 * y + 1;
            destination = new_x + 5 * new_y + 1;
            permuted(destination) = rotl64(state(source), rotations(source));
        end
    end
    for x = 0:4
        next_x = mod(x + 1, 5);
        next_next_x = mod(x + 2, 5);
        for y = 0:4
            destination = x + 5 * y + 1;
            state(destination) = bitxor(permuted(destination), ...
                bitand(bitcmp(permuted(next_x + 5 * y + 1)), ...
                permuted(next_next_x + 5 * y + 1)));
        end
    end
    state(1) = bitxor(state(1), round_constants(round));
end
end

function result = rotl64(value, amount)
amount = mod(double(amount), 64);
if amount == 0
    result = value;
else
        result = bitor(bitshift(value, amount), bitshift(value, amount - 64));
end
end

function constants = keccak_round_constants()
high = hex2dec([ ...
    "00000000" "00000000" "80000000" "80000000" ...
    "00000000" "00000000" "80000000" "80000000" ...
    "00000000" "00000000" "00000000" "00000000" ...
    "00000000" "80000000" "80000000" "80000000" ...
    "80000000" "80000000" "00000000" "80000000" ...
    "80000000" "80000000" "00000000" "80000000"]);
low = hex2dec([ ...
    "00000001" "00008082" "0000808a" "80008000" ...
    "0000808b" "80000001" "80008081" "00008009" ...
    "0000008a" "00000088" "80008009" "8000000a" ...
    "8000808b" "0000008b" "00008089" "00008003" ...
    "00008002" "00000080" "0000800a" "8000000a" ...
    "80008081" "00008080" "80000001" "80008008"]);
constants = bitor(bitshift(uint64(high), 32), uint64(low));
constants = constants(:);
end

function rotations = keccak_rotation_offsets()
rotations = [ ...
     0,  1, 62, 28, 27, ...
    36, 44,  6, 55, 20, ...
     3, 10, 43, 25, 39, ...
    41, 45, 15, 21,  8, ...
    18,  2, 61, 56, 14];
end
