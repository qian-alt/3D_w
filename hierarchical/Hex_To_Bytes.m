function bytes = Hex_To_Bytes(text)
%HEX_TO_BYTES Convert a scalar hexadecimal text value to a uint8 column.
%   This utility is pure MATLAB and has no JVM, toolbox, or process
%   dependency.

valid_text = (isstring(text) && isscalar(text) && ~ismissing(text)) || ...
    (ischar(text) && (isrow(text) || isequal(size(text), [0, 0])));
if ~valid_text
    error("hierarchical:InvalidHex", ...
        "Hex input must be a nonmissing text scalar or row char vector.");
end

text = char(text);
if mod(numel(text), 2) ~= 0
    error("hierarchical:InvalidHex", ...
        "Hex input must contain complete hexadecimal byte pairs.");
end

bytes = zeros(numel(text) / 2, 1, "uint8");
for index = 1:numel(bytes)
    high = hex_nibble(text(2 * index - 1));
    low = hex_nibble(text(2 * index));
    bytes(index) = bitor(bitshift(high, 4), low);
end
end

function value = hex_nibble(character)
if character >= '0' && character <= '9'
    value = uint8(character - '0');
elseif character >= 'a' && character <= 'f'
    value = uint8(character - 'a' + 10);
elseif character >= 'A' && character <= 'F'
    value = uint8(character - 'A' + 10);
else
    error("hierarchical:InvalidHex", ...
        "Hex input must contain only hexadecimal characters.");
end
end
