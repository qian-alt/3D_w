function [B0_master, B0_trans] = B0_3L_Gen(r)
% Derive the two 128-bit key anchors from radius mantissa subblocks.

if ~isnumeric(r) || ~isreal(r) || isempty(r) || ~iscolumn(r) || ...
        ~all(isfinite(r)) || any(r <= 0)
    error("hierarchical:InvalidAnchorInput", ...
        "r must be a finite, positive, nonempty numeric column vector.");
end

if numel(r) < 19
    error("hierarchical:InsufficientAnchorData", ...
        "r must contain at least 19 radii.");
end

% typecast reinterprets the single values' IEEE-754 bits; it does not
% numerically convert them, and bitget then addresses the logical bit fields.
words = typecast(single(r(1:19)), "uint32");
master_bits = false(19 * 7, 1);
trans_bits = false(19 * 7, 1);

for radius_index = 1:19
    stream_start = (radius_index - 1) * 7 + 1;
    word = words(radius_index);
    master_bits(stream_start:stream_start + 6) = ...
        logical(bitget(word, 7:-1:1));
    trans_bits(stream_start:stream_start + 6) = ...
        logical(bitget(word, 14:-1:8));
end

B0_master = packMsbFirst(master_bits(1:128));
B0_trans = packMsbFirst(trans_bits(1:128));
end

function bytes = packMsbFirst(bits)
bytes = zeros(16, 1, "uint8");
for byte_index = 1:16
    first_bit = (byte_index - 1) * 8 + 1;
    value = uint8(0);
    for bit_index = 1:8
        value = bitor(value, bitshift( ...
            uint8(bits(first_bit + bit_index - 1)), 8 - bit_index));
    end
    bytes(byte_index) = value;
end
end
