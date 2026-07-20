function ciphertext = AES_Block_Encrypt(key, block)
%AES_BLOCK_ENCRYPT Encrypt one block with the pure MATLAB AES-256 primitive.
%   The function performs raw AES-256 ECB block encryption with no padding.
%   It does not use Java, a toolbox provider, or an external process.
%   This implementation is not hardened against side-channel attacks.

if nargin ~= 2 || ~is_valid_byte_vector(key) || numel(key) ~= 32 || ...
        ~is_valid_byte_vector(block) || numel(block) ~= 16
    error("hierarchical:InvalidCryptoInput", ...
        "AES_Block_Encrypt requires a 32-byte key and 16-byte block.");
end

round_keys = aes_key_schedule(key(:));
state = reshape(block(:), 4, 4);
state = bitxor(state, round_keys(:, :, 1));

for round = 2:14
    state = aes_sub_bytes(state);
    state = aes_shift_rows(state);
    state = aes_mix_columns(state);
    state = bitxor(state, round_keys(:, :, round));
end

state = aes_sub_bytes(state);
state = aes_shift_rows(state);
state = bitxor(state, round_keys(:, :, 15));
ciphertext = state(:);
end

function valid = is_valid_byte_vector(value)
valid = isa(value, "uint8") && isreal(value) && isvector(value);
end

function round_keys = aes_key_schedule(key)
words = zeros(4, 60, "uint8");
words(:, 1:8) = reshape(key, 4, 8);
rcon = uint8([1, 2, 4, 8, 16, 32, 64, 128, 27, 54]);

for word_index = 9:60
    previous = words(:, word_index - 1);
    if mod(word_index - 1, 8) == 0
        previous = aes_sub_word(aes_rot_word(previous));
        previous(1) = bitxor(previous(1), rcon((word_index - 1) / 8));
    elseif mod(word_index - 1, 8) == 4
        previous = aes_sub_word(previous);
    end
    words(:, word_index) = bitxor( ...
        words(:, word_index - 8), previous);
end

round_keys = zeros(4, 4, 15, "uint8");
for round = 1:15
    round_keys(:, :, round) = words(:, (round - 1) * 4 + (1:4));
end
end

function word = aes_rot_word(word)
word = word([2, 3, 4, 1]);
end

function word = aes_sub_word(word)
sbox = aes_sbox();
word = sbox(double(word) + 1);
word = word(:);
end

function state = aes_sub_bytes(state)
sbox = aes_sbox();
state = reshape(sbox(double(state(:)) + 1), 4, 4);
end

function state = aes_shift_rows(state)
for row = 2:4
    shift = row - 1;
    state(row, :) = state(row, [shift + 1:4, 1:shift]);
end
end

function state = aes_mix_columns(state)
for column = 1:4
    a = state(:, column);
    total = bitxor(bitxor(a(1), a(2)), bitxor(a(3), a(4)));
    state(1, column) = bitxor(a(1), bitxor(total, ...
        aes_xtime(bitxor(a(1), a(2)))));
    state(2, column) = bitxor(a(2), bitxor(total, ...
        aes_xtime(bitxor(a(2), a(3)))));
    state(3, column) = bitxor(a(3), bitxor(total, ...
        aes_xtime(bitxor(a(3), a(4)))));
    state(4, column) = bitxor(a(4), bitxor(total, ...
        aes_xtime(bitxor(a(4), a(1)))));
end
end

function result = aes_xtime(value)
result = bitshift(value, 1);
if bitand(value, uint8(128)) ~= 0
    result = bitxor(result, uint8(27));
end
end

function sbox = aes_sbox()
sbox = uint8([ ...
     99 124 119 123 242 107 111 197  48   1 103  43 254 215 171 118 ...
    202 130 201 125 250  89  71 240 173 212 162 175 156 164 114 192 ...
    183 253 147  38  54  63 247 204  52 165 229 241 113 216  49  21 ...
      4 199  35 195  24 150   5 154   7  18 128 226 235  39 178 117 ...
      9 131  44  26  27 110  90 160  82  59 214 179  41 227  47 132 ...
     83 209   0 237  32 252 177  91 106 203 190  57  74  76  88 207 ...
    208 239 170 251  67  77  51 133  69 249   2 127  80  60 159 168 ...
     81 163  64 143 146 157  56 245 188 182 218  33  16 255 243 210 ...
    205  12  19 236  95 151  68  23 196 167 126  61 100  93  25 115 ...
     96 129  79 220  34  42 144 136  70 238 184  20 222  94  11 219 ...
    224  50  58  10  73   6  36  92 194 211 172  98 145 149 228 121 ...
    231 200  55 109 141 213  78 169 108  86 244 234 101 122 174   8 ...
    186 120  37  46  28 166 180 198 232 221 116  31  75 189 139 138 ...
    112  62 181 102  72   3 246  14  97  53  87 185 134 193  29 158 ...
    225 248 152  17 105 217 142 148 155  30 135 233 206  85  40 223 ...
    140 161 137  13 191 230  66 104  65 153  45  15 176  84 187  22]);
end
