function key_ring = Key_3L_Gen(r, master_key_hex, master_iv_hex)
%KEY_3L_GEN Derive the object-bound three-level AES/SHA3 key ring.

[B0_master, B0_trans] = B0_3L_Gen(r);
K_master = decodeRootBytes(master_key_hex, 32);
IV_master = decodeRootBytes(master_iv_hex, 16);

C0_master = AES_CFB_Encrypt(K_master, IV_master, B0_master);
K_trans = SHA3_256([B0_master; C0_master]);
EIV_master = AES_Block_Encrypt(K_master, IV_master);
digest = SHA3_256([IV_master; EIV_master]);
IV_trans = digest(1:16);

C0_trans = AES_CFB_Encrypt(K_trans, IV_trans, B0_trans);
K_suff = SHA3_256([B0_trans; C0_trans]);
EIV_trans = AES_Block_Encrypt(K_trans, IV_trans);
digest = SHA3_256([IV_trans; EIV_trans]);
IV_suff = digest(1:16);

key_ring = struct( ...
    "K_master", K_master, "K_trans", K_trans, "K_suff", K_suff, ...
    "IV_master", IV_master, "IV_trans", IV_trans, "IV_suff", IV_suff, ...
    "B0_master", B0_master, "B0_trans", B0_trans, ...
    "C0_master", C0_master, "C0_trans", C0_trans);
end

function bytes = decodeRootBytes(text, expected_length)
valid_text = (isstring(text) && isscalar(text) && ~ismissing(text)) || ...
    (ischar(text) && isrow(text));
if ~valid_text
    error("hierarchical:InvalidKeyRingInput", ...
        "Master key and IV must be scalar hexadecimal text.");
end

try
    bytes = Hex_To_Bytes(text);
catch exception
    if strcmp(exception.identifier, "hierarchical:InvalidHex")
        error("hierarchical:InvalidKeyRingInput", ...
            "Master key and IV must contain only hexadecimal characters.");
    end
    rethrow(exception);
end

if numel(bytes) ~= expected_length
    error("hierarchical:InvalidKeyRingInput", ...
        "Master key and IV must have their required byte lengths.");
end
bytes = bytes(:);
end
