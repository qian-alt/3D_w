function tests = test_key_anchors
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
test_dir = fileparts(mfilename("fullpath"));
repo_dir = fileparts(fileparts(test_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(repo_dir));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
    fullfile(repo_dir, "hierarchical")));
end

function testKnownMantissaWordsProduceExpectedBlocks(testCase)
words = knownWords();
r = typecast(words, "single");
[expected_master, expected_trans] = expectedBlocksFromWords(words);

[actual_master, actual_trans] = B0_3L_Gen(r);

verifyEqual(testCase, actual_master, expected_master);
verifyEqual(testCase, actual_trans, expected_trans);
end

function testOutputsAreDeterministicUint8ColumnBlocks(testCase)
r = typecast(knownWords(), "single");

[master_first, trans_first] = B0_3L_Gen(r);
[master_second, trans_second] = B0_3L_Gen(r);

verifyClass(testCase, master_first, "uint8");
verifyClass(testCase, trans_first, "uint8");
verifySize(testCase, master_first, [16, 1]);
verifySize(testCase, trans_first, [16, 1]);
verifyEqual(testCase, master_first, master_second);
verifyEqual(testCase, trans_first, trans_second);
end

function testRelevantMasterMantissaBitOnlyChangesMasterBlock(testCase)
words = knownWords();
baseline = typecast(words, "single");
changed_words = words;
changed_words(1) = bitxor(changed_words(1), bitshift(uint32(1), 0));
changed = typecast(changed_words, "single");

[master_baseline, trans_baseline] = B0_3L_Gen(baseline);
[master_changed, trans_changed] = B0_3L_Gen(changed);

verifyNotEqual(testCase, master_changed, master_baseline);
verifyEqual(testCase, trans_changed, trans_baseline);
end

function testRelevantTransMantissaBitOnlyChangesTransBlock(testCase)
words = knownWords();
baseline = typecast(words, "single");
changed_words = words;
changed_words(1) = bitxor(changed_words(1), bitshift(uint32(1), 7));
changed = typecast(changed_words, "single");

[master_baseline, trans_baseline] = B0_3L_Gen(baseline);
[master_changed, trans_changed] = B0_3L_Gen(changed);

verifyEqual(testCase, master_changed, master_baseline);
verifyNotEqual(testCase, trans_changed, trans_baseline);
end

function testRejectsInvalidAnchorInputs(testCase)
invalid_inputs = { ...
    ones(19, 2), ...
    ones(1, 19), ...
    ones(19, 1) + 1i, ...
    [NaN; ones(18, 1)], ...
    [Inf; ones(18, 1)], ...
    [0; ones(18, 1)], ...
    [-1; ones(18, 1)], ...
    double.empty(0, 1), ...
    "not numeric", ...
    true(19, 1)};

for index = 1:numel(invalid_inputs)
    verifyError(testCase, @() B0_3L_Gen(invalid_inputs{index}), ...
        "hierarchical:InvalidAnchorInput");
end
end

function testRejectsInsufficientAnchorData(testCase)
verifyError(testCase, @() B0_3L_Gen(ones(18, 1)), ...
    "hierarchical:InsufficientAnchorData");
end

function words = knownWords()
words = uint32(hex2dec([
    '3F800001'
    '3F80027F'
    '3F801555'
    '3F802AAA'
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

function [master_block, trans_block] = expectedBlocksFromWords(words)
master_bits = false(19 * 7, 1);
trans_bits = false(19 * 7, 1);

for radius_index = 1:19
    master_start = (radius_index - 1) * 7 + 1;
    trans_start = (radius_index - 1) * 7 + 1;
    master_bits(master_start:master_start + 6) = ...
        logical(bitget(words(radius_index), 7:-1:1));
    trans_bits(trans_start:trans_start + 6) = ...
        logical(bitget(words(radius_index), 14:-1:8));
end

master_block = packMsbFirst(master_bits(1:128));
trans_block = packMsbFirst(trans_bits(1:128));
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
