function ciphertext = AES_CFB_Encrypt(key, iv, plaintext)
%AES_CFB_ENCRYPT Encrypt bytes with pure MATLAB AES-256-CFB128.
%   No padding, Java, toolbox provider, or external process is used.
%   CFB provides confidentiality only, not authentication. Never reuse a
%   key/IV pair. This pure MATLAB AES is not side-channel hardened.
%   The key schedule is recomputed per block; key-ring calls use one block,
%   so long-message schedule reuse is deferred.

if nargin ~= 3 || ~is_valid_byte_vector(key) || numel(key) ~= 32 || ...
        ~is_valid_byte_vector(iv) || numel(iv) ~= 16 || ...
        ~is_valid_byte_vector(plaintext)
    error("hierarchical:InvalidCryptoInput", ...
        "AES_CFB_Encrypt requires a 32-byte key, 16-byte IV, and uint8 vector.");
end

plain = uint8(plaintext(:));
ciphertext = zeros(numel(plain), 1, "uint8");
feedback = uint8(iv(:));

for start = 1:16:numel(plain)
    stop = min(start + 15, numel(plain));
    keystream = AES_Block_Encrypt(key, feedback);
    segment = bitxor(plain(start:stop), keystream(1:stop - start + 1));
    ciphertext(start:stop) = segment;
    if stop - start + 1 == 16
        feedback = segment;
    end
end
end

function valid = is_valid_byte_vector(value)
valid = isa(value, "uint8") && isreal(value) && isvector(value);
end
