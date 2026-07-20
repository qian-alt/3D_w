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

selected = single(r(1:19));
if ~all(isfinite(selected)) || any(selected <= 0)
    error("hierarchical:InvalidAnchorInput", ...
        "r values must remain finite and positive after single conversion.");
end

% typecast reinterprets the single values' IEEE-754 bits; it does not
% numerically convert them, and bitget then addresses the logical bit fields.
words = typecast(selected, "uint32");
master_bits = extractMantissaBits(words, 7:-1:1);
trans_bits = extractMantissaBits(words, 14:-1:8);

B0_master = packMsbFirst(master_bits(1:128));
B0_trans = packMsbFirst(trans_bits(1:128));
end

function bits = extractMantissaBits(words, positions)
bits = false(numel(words) * numel(positions), 1);
for radius_index = 1:numel(words)
    stream_start = (radius_index - 1) * numel(positions) + 1;
    bits(stream_start:stream_start + numel(positions) - 1) = ...
        logical(bitget(words(radius_index), positions));
end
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
