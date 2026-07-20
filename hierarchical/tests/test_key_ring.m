function tests = test_key_ring
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
end

function testDerivesEveryFieldFromTheSpecifiedFormulas(testCase)
r = makeRadii();
master_key_hex = nistKeyHex();
master_iv_hex = nistIvHex();

key_ring = Key_3L_Gen(r, master_key_hex, master_iv_hex);

[B0_master, B0_trans] = B0_3L_Gen(r);
K_master = Hex_To_Bytes(master_key_hex);
IV_master = Hex_To_Bytes(master_iv_hex);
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

expected = struct( ...
    "K_master", K_master, "K_trans", K_trans, "K_suff", K_suff, ...
    "IV_master", IV_master, "IV_trans", IV_trans, "IV_suff", IV_suff, ...
    "B0_master", B0_master, "B0_trans", B0_trans, ...
    "C0_master", C0_master, "C0_trans", C0_trans);
verifyEqual(testCase, key_ring, expected);
end

function testIsDeterministicAndHasExactByteFieldShapes(testCase)
key_ring_first = Key_3L_Gen(makeRadii(), nistKeyHex(), nistIvHex());
key_ring_second = Key_3L_Gen(makeRadii(), nistKeyHex(), nistIvHex());
expected_field_names = [ ...
    "K_master"; "K_trans"; "K_suff"; "IV_master"; "IV_trans"; ...
    "IV_suff"; "B0_master"; "B0_trans"; "C0_master"; "C0_trans"];
expected_lengths = [32, 32, 32, 16, 16, 16, 16, 16, 16, 16];

verifyTrue(testCase, isscalar(key_ring_first));
verifyEqual(testCase, sort(string(fieldnames(key_ring_first))), ...
    sort(expected_field_names));
for index = 1:numel(expected_field_names)
    value = key_ring_first.(expected_field_names(index));
    verifyClass(testCase, value, "uint8");
    verifySize(testCase, value, [expected_lengths(index), 1]);
end
verifyEqual(testCase, key_ring_first, key_ring_second);
end

function testMasterAnchorChangePropagatesThroughTheKeyChain(testCase)
words = knownWords();
baseline_r = typecast(words, "single");
changed_words = words;
changed_words(1) = bitxor(changed_words(1), uint32(1));
changed_r = typecast(changed_words, "single");

baseline = Key_3L_Gen(baseline_r, nistKeyHex(), nistIvHex());
changed = Key_3L_Gen(changed_r, nistKeyHex(), nistIvHex());

verifyNotEqual(testCase, changed.B0_master, baseline.B0_master);
verifyEqual(testCase, changed.B0_trans, baseline.B0_trans);
verifyNotEqual(testCase, changed.K_trans, baseline.K_trans);
verifyNotEqual(testCase, changed.K_suff, baseline.K_suff);
end

function testTransAnchorChangeOnlyAffectsTheTransparentCiphertextAndSufficientKey(testCase)
words = knownWords();
baseline_r = typecast(words, "single");
changed_words = words;
changed_words(1) = bitxor(changed_words(1), bitshift(uint32(1), 7));
changed_r = typecast(changed_words, "single");

baseline = Key_3L_Gen(baseline_r, nistKeyHex(), nistIvHex());
changed = Key_3L_Gen(changed_r, nistKeyHex(), nistIvHex());

verifyEqual(testCase, changed.K_master, baseline.K_master);
verifyEqual(testCase, changed.K_trans, baseline.K_trans);
verifyEqual(testCase, changed.IV_trans, baseline.IV_trans);
verifyEqual(testCase, changed.IV_suff, baseline.IV_suff);
verifyNotEqual(testCase, changed.B0_trans, baseline.B0_trans);
verifyNotEqual(testCase, changed.C0_trans, baseline.C0_trans);
verifyNotEqual(testCase, changed.K_suff, baseline.K_suff);
end

function testMasterKeyChangeUpdatesRootAndDerivedValues(testCase)
baseline = Key_3L_Gen(makeRadii(), nistKeyHex(), nistIvHex());
changed_key = strcat("703deb1015ca71be2b73aef0857d7781", ...
    "1f352c073b6108d72d9810a30914dff4");
changed = Key_3L_Gen(makeRadii(), changed_key, nistIvHex());

verifyNotEqual(testCase, changed.K_master, baseline.K_master);
verifyNotEqual(testCase, changed.C0_master, baseline.C0_master);
verifyNotEqual(testCase, changed.K_trans, baseline.K_trans);
verifyNotEqual(testCase, changed.IV_trans, baseline.IV_trans);
verifyNotEqual(testCase, changed.K_suff, baseline.K_suff);
verifyNotEqual(testCase, changed.IV_suff, baseline.IV_suff);
verifyEqual(testCase, changed.B0_master, baseline.B0_master);
verifyEqual(testCase, changed.B0_trans, baseline.B0_trans);
end

function testMasterIvChangeUpdatesIvAndDerivedValues(testCase)
baseline = Key_3L_Gen(makeRadii(), nistKeyHex(), nistIvHex());
changed_iv = "100102030405060708090a0b0c0d0e0f";
changed = Key_3L_Gen(makeRadii(), nistKeyHex(), changed_iv);

verifyEqual(testCase, changed.K_master, baseline.K_master);
verifyNotEqual(testCase, changed.IV_master, baseline.IV_master);
verifyNotEqual(testCase, changed.C0_master, baseline.C0_master);
verifyNotEqual(testCase, changed.K_trans, baseline.K_trans);
verifyNotEqual(testCase, changed.IV_trans, baseline.IV_trans);
verifyNotEqual(testCase, changed.K_suff, baseline.K_suff);
verifyNotEqual(testCase, changed.IV_suff, baseline.IV_suff);
end

function testRejectsMalformedRootKeyAndIvInputs(testCase)
r = makeRadii();
valid_key = nistKeyHex();
valid_iv = nistIvHex();
invalid_inputs = { ...
    "0", ...
    "zz", ...
    char.empty(0, 1), ...
    ["00", "11"], ...
    ['0'; '0'], ...
    uint8(0)};

for index = 1:numel(invalid_inputs)
    verifyError(testCase, @() Key_3L_Gen(r, invalid_inputs{index}, valid_iv), ...
        "hierarchical:InvalidKeyRingInput");
    verifyError(testCase, @() Key_3L_Gen(r, valid_key, invalid_inputs{index}), ...
        "hierarchical:InvalidKeyRingInput");
end

verifyError(testCase, @() Key_3L_Gen(r, repmat("00", 1, 31), valid_iv), ...
    "hierarchical:InvalidKeyRingInput");
verifyError(testCase, @() Key_3L_Gen(r, repmat("00", 1, 33), valid_iv), ...
    "hierarchical:InvalidKeyRingInput");
verifyError(testCase, @() Key_3L_Gen(r, valid_key, repmat("00", 1, 15)), ...
    "hierarchical:InvalidKeyRingInput");
verifyError(testCase, @() Key_3L_Gen(r, valid_key, repmat("00", 1, 17)), ...
    "hierarchical:InvalidKeyRingInput");
end

function testDelegatesAnchorErrorsWithoutChangingTheirIdentifiers(testCase)
verifyError(testCase, @() Key_3L_Gen(ones(18, 1), nistKeyHex(), nistIvHex()), ...
    "hierarchical:InsufficientAnchorData");
verifyError(testCase, @() Key_3L_Gen([0; ones(19, 1)], nistKeyHex(), nistIvHex()), ...
    "hierarchical:InvalidAnchorInput");
end

function testDoesNotChangeGlobalRngState(testCase)
rng(20260720, "twister");
state_before = rng;
cleanup = onCleanup(@() rng(state_before)); %#ok<NASGU>

Key_3L_Gen(makeRadii(), nistKeyHex(), nistIvHex());

verifyEqual(testCase, rng, state_before);
end

function r = makeRadii()
r = typecast(knownWords(), "single");
r(end + 1) = single(1.2345);
end

function words = knownWords()
words = uint32(hex2dec([
    '3F800000'
    '3F80007F'
    '3F803F80'
    '3F807FFF'
    '3F803C3C'
    '3F8055AA'
    '3F806666'
    '3F807777'
    '3F808888'
    '3F809999'
    '3F80AAAA'
    '3F80BBBB'
    '3F80CCCC'
    '3F80DDDD'
    '3F80EEEE'
    '3F80F00F'
    '3F80F123'
    '3F80E321'
    '3F80FEDC']));
end

function text = nistKeyHex()
text = strcat("603deb1015ca71be2b73aef0857d7781", ...
    "1f352c073b6108d72d9810a30914dff4");
end

function text = nistIvHex()
text = "000102030405060708090a0b0c0d0e0f";
end
