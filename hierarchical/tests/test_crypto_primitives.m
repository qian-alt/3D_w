function tests = test_crypto_primitives
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
end

function testHexToBytesAcceptsCaseInsensitiveBytePairs(testCase)
actual = Hex_To_Bytes("00aBcDFF");
verifyClass(testCase, actual, "uint8");
verifySize(testCase, actual, [4, 1]);
verifyEqual(testCase, actual, uint8([0; 171; 205; 255]));

verifyEqual(testCase, Hex_To_Bytes(""), uint8.empty(0, 1));
end

function testHexToBytesRejectsMalformedText(testCase)
verifyError(testCase, @() Hex_To_Bytes("0"), "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes("0g"), "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(["00", "11"]), ...
    "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(['0'; '0']), ...
    "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(''), ...
    "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(char.empty(0, 1)), ...
    "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(char.empty(0, 2)), ...
    "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(char.empty(2, 0)), ...
    "hierarchical:InvalidHex");
verifyError(testCase, @() Hex_To_Bytes(uint8(0)), ...
    "hierarchical:InvalidHex");
end

function testSha3EmptyMessage(testCase)
actual = SHA3_256(uint8.empty(0, 1));
expected = Hex_To_Bytes(strcat( ...
    "a7ffc6f8bf1ed76651c14756a061d662", ...
    "f580ff4de43b49fa82d80a4b80f8434a"));
verifyClass(testCase, actual, "uint8");
verifySize(testCase, actual, [32, 1]);
verifyEqual(testCase, actual, expected);
end

function testSha3Abc(testCase)
actual = SHA3_256(uint8('abc'));
expected = Hex_To_Bytes(strcat( ...
    "3a985da74fe225b2045c172d6bd390bd", ...
    "855f086e3e9d525b46bfe24511431532"));
verifyEqual(testCase, actual, expected);
end

function testSha3RateBoundaryMessages(testCase)
lengths = [135, 136, 137];
expected = { ...
    "fded8fd9d6551c601eeb3b7c6bc5e5cfd8aad1d015b7e9aaa9c9b9475231d5e2", ...
    "cf3ccff92480a29160c2d38317c430e14749bfee1788106957dfe73f8c4930e5", ...
    "ce9d7dc90913ee5d92745019479a5352c6d6279bef18ed07dc0a83ee8084daca"};

for index = 1:numel(lengths)
    data = uint8(mod((0:lengths(index) - 1)', 256));
    verifyEqual(testCase, SHA3_256(data), Hex_To_Bytes(expected{index}));
end
end

function testSha3RejectsMalformedInput(testCase)
verifyError(testCase, @() SHA3_256(double.empty(0, 1)), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() SHA3_256(uint8([1, 2; 3, 4])), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() SHA3_256(uint8.empty(0, 2)), ...
    "hierarchical:InvalidCryptoInput");
end

function testAes256Cfb128KnownAnswer(testCase)
key = Hex_To_Bytes(strcat( ...
    "603deb1015ca71be2b73aef0857d7781", ...
    "1f352c073b6108d72d9810a30914dff4"));
iv = Hex_To_Bytes("000102030405060708090a0b0c0d0e0f");
plain = Hex_To_Bytes("6bc1bee22e409f96e93d7e117393172a");
expected = Hex_To_Bytes("dc7e84bfda79164b7ecd8486985d3860");

actual = AES_CFB_Encrypt(key, iv, plain);
verifyClass(testCase, actual, "uint8");
verifySize(testCase, actual, [16, 1]);
verifyEqual(testCase, actual, expected);
verifyEqual(testCase, bitxor(AES_Block_Encrypt(key, iv), plain), ...
    expected);
end

function testAes256Cfb128FourBlocksAndPartialFinalSegment(testCase)
key = Hex_To_Bytes( ...
    "603deb1015ca71be2b73aef0857d77811f352c073b6108d72d9810a30914dff4");
iv = Hex_To_Bytes("000102030405060708090a0b0c0d0e0f");
plain = Hex_To_Bytes(strcat( ...
    "6bc1bee22e409f96e93d7e117393172a", ...
    "ae2d8a571e03ac9c9eb76fac45af8e51", ...
    "30c81c46a35ce411e5fbc1191a0a52ef", ...
    "f69f2445df4f9b17ad2b417be66c3710"));
expected = Hex_To_Bytes(strcat( ...
    "dc7e84bfda79164b7ecd8486985d3860", ...
    "39ffed143b28b1c832113c6331e5407b", ...
    "df10132415e54b92a13ed0a8267ae2f9", ...
    "75a385741ab9cef82031623d55b1e471"));

verifyEqual(testCase, AES_CFB_Encrypt(key, iv, plain), expected);
verifyEqual(testCase, AES_CFB_Encrypt(key, iv, plain(1:17)), expected(1:17));
end

function testAesCfbSupportsEmptyAndPartialPlaintext(testCase)
key = uint8((0:31)');
iv = uint8((32:47)');
verifyEqual(testCase, AES_CFB_Encrypt(key, iv, uint8.empty(0, 1)), ...
    uint8.empty(0, 1));

plain = uint8((1:17)');
actual = AES_CFB_Encrypt(key, iv, plain);
verifySize(testCase, actual, [17, 1]);
verifyClass(testCase, actual, "uint8");
end

function testAesRejectsMalformedInputs(testCase)
key = uint8(zeros(32, 1));
block = uint8(zeros(16, 1));
verifyError(testCase, @() AES_Block_Encrypt(key(1:31), block), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_Block_Encrypt(key, block(1:15)), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_Block_Encrypt(double(key), block), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_Block_Encrypt(uint8.empty(0, 2), block), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_CFB_Encrypt(key, block(1:15), block), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_CFB_Encrypt(key, block, double(block)), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_CFB_Encrypt(key, block, uint8.empty(0, 2)), ...
    "hierarchical:InvalidCryptoInput");
verifyError(testCase, @() AES_CFB_Encrypt(key, block, uint8([1, 2; 3, 4])), ...
    "hierarchical:InvalidCryptoInput");
end
