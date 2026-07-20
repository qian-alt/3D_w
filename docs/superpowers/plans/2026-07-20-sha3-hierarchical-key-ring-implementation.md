# SHA-3 Hierarchical Key Ring Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (- [ ]) syntax for tracking.

**Goal:** Replace fixed three-layer ELUT seeds with the object-bound AES-256-CFB and SHA3-256 hierarchy adapted from the 2023 paper.

**Architecture:** Focused pure-MATLAB cryptographic functions, with no JVM or external process dependency, extract 128-bit anchors from radius mantissas, derive the key ring, and expand each 256-bit key into a Gaussian ELUT through a domain-separated SHA3 counter stream. Existing projection material and composite-DLUT algebra remain unchanged.

**Tech Stack:** MATLAB R2025a, MATLAB Unit Test, pure MATLAB SHA3-256 and AES-256-CFB128, IEEE-754 binary32 bit operations.

---

### Task 1: Cryptographic Primitives

**Files:**
- Create: hierarchical/Hex_To_Bytes.m
- Create: hierarchical/SHA3_256.m
- Create: hierarchical/AES_Block_Encrypt.m
- Create: hierarchical/AES_CFB_Encrypt.m
- Create: hierarchical/tests/test_crypto_primitives.m

- [ ] **Step 1: Write failing known-answer tests**

Add path fixtures, then test SHA3-256 of the empty message:

~~~matlab
actual = SHA3_256(uint8.empty(0, 1));
expected = Hex_To_Bytes([ ...
    "a7ffc6f8bf1ed76651c14756a061d662" ...
    "f580ff4de43b49fa82d80a4b80f8434a"]);
verifyEqual(testCase, actual, expected);
~~~

Test the NIST SP 800-38A AES-256-CFB128 first block:

~~~matlab
key = Hex_To_Bytes([ ...
    "603deb1015ca71be2b73aef0857d7781" ...
    "f352c073b6108d72d9810a30914dff4"]);
iv = Hex_To_Bytes("000102030405060708090a0b0c0d0e0f");
plain = Hex_To_Bytes("6bc1bee22e409f96e93d7e117393172a");
expected = Hex_To_Bytes("dc7e84bfda79164b7ecd8486985d3860");
verifyEqual(testCase, AES_CFB_Encrypt(key, iv, plain), expected);
verifyEqual(testCase, bitxor(AES_Block_Encrypt(key, iv), plain), ...
    expected);
~~~

Test upper/lower-case hex, odd length, invalid characters, invalid AES sizes,
and non-uint8 inputs with stable error identifiers.

- [ ] **Step 2: Run the focused test and confirm it fails**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_crypto_primitives.m'); assertSuccess(r);"
~~~

Expected: FAIL because the four functions do not exist.

- [ ] **Step 3: Implement Hex_To_Bytes**

Use this complete conversion behavior:

~~~matlab
function bytes = Hex_To_Bytes(text)
valid_text = (isstring(text) && isscalar(text) && ~ismissing(text)) || ...
    (ischar(text) && isrow(text));
if ~valid_text
    error("hierarchical:InvalidHex", "Hex input must be a text scalar.");
end
text = char(text);
if mod(numel(text), 2) ~= 0 || ...
        (~isempty(text) && any(~isstrprop(text, "xdigit")))
    error("hierarchical:InvalidHex", ...
        "Hex input must contain complete hexadecimal byte pairs.");
end
if isempty(text)
    bytes = uint8.empty(0, 1);
else
    bytes = uint8(hex2dec(reshape(text, 2, []).'));
    bytes = bytes(:);
end
end
~~~

- [ ] **Step 4: Implement self-contained MATLAB crypto primitives**

SHA3_256 validates a uint8 vector and implements SHA3-256 using the 1088-bit
rate, SHA-3 suffix 0x06, final padding bit 0x80, and Keccak-f[1600]. State
lanes are uint64 and input/output lane bytes use the standard little-endian
Keccak mapping.

AES_Block_Encrypt validates a 32-byte key and 16-byte block, expands AES-256
into 15 round keys, and performs the initial AddRoundKey, 13 full rounds, and
one final round without MixColumns. AES_CFB_Encrypt validates a 32-byte key,
16-byte IV, and uint8 plaintext vector, encrypts each feedback block with
AES_Block_Encrypt, XORs up to 16 plaintext bytes, and feeds each full
ciphertext segment into the next iteration. Malformed input raises
hierarchical:InvalidCryptoInput. Every output is a uint8 column.

Do not call Java, shell commands, external executables, SHA-2, SHAKE, or a
different AES mode.

- [ ] **Step 5: Run tests and Code Analyzer**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_crypto_primitives.m'); assertSuccess(r); f={'hierarchical/Hex_To_Bytes.m','hierarchical/SHA3_256.m','hierarchical/AES_Block_Encrypt.m','hierarchical/AES_CFB_Encrypt.m'}; for i=1:numel(f), assert(isempty(checkcode(f{i},'-id'))); end"
~~~

Expected: all tests pass and no analyzer messages.

- [ ] **Step 6: Commit**

~~~powershell
git add hierarchical/Hex_To_Bytes.m hierarchical/SHA3_256.m hierarchical/AES_Block_Encrypt.m hierarchical/AES_CFB_Encrypt.m hierarchical/tests/test_crypto_primitives.m
git commit -m "feat: add SHA-3 and AES crypto primitives"
~~~

### Task 2: Radius Mantissa Anchors

**Files:**
- Create: hierarchical/B0_3L_Gen.m
- Create: hierarchical/tests/test_key_anchors.m

- [ ] **Step 1: Write failing packing and validation tests**

Construct known binary32 values without decimal ambiguity:

~~~matlab
mantissa = uint32(mod((0:18)' * 7919, 2^23));
words = bitor(uint32(hex2dec("3f800000")), mantissa);
r = double(typecast(words, "single"));
[master, trans] = B0_3L_Gen(r);
verifyEqual(testCase, master, expected_block(words, 7:-1:1));
verifyEqual(testCase, trans, expected_block(words, 14:-1:8));
~~~

The test-local expected_block loops over words, appends bitget output in the
specified order, takes 128 bits, reshapes into 8-bit rows, and multiplies by
(2.^(7:-1:0)).'. Add tests for fewer than 19 radii, NaN, nonpositive, complex,
and matrix input.

- [ ] **Step 2: Run and confirm undefined-function failure**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_key_anchors.m'); assertSuccess(r);"
~~~

- [ ] **Step 3: Implement B0_3L_Gen**

Validate a finite positive real numeric column. Convert only the first 19
values to single. For each value, reinterpret with typecast(value, "uint32"),
append positions 7:-1:1 to master and 14:-1:8 to trans, and pack the first 128
bits MSB-first. Return two 16-by-1 uint8 vectors. Use
hierarchical:InvalidAnchorInput and hierarchical:InsufficientAnchorData.

- [ ] **Step 4: Run focused tests and analyzer, then commit**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_key_anchors.m'); assertSuccess(r); assert(isempty(checkcode('hierarchical/B0_3L_Gen.m','-id')));"
git add hierarchical/B0_3L_Gen.m hierarchical/tests/test_key_anchors.m
git commit -m "feat: derive key anchors from radius mantissas"
~~~

### Task 3: Three-Level Key Ring

**Files:**
- Create: hierarchical/Key_3L_Gen.m
- Create: hierarchical/tests/test_key_ring.m

- [ ] **Step 1: Write failing exact-formula tests**

Use 20 positive radii, the NIST key, and the NIST IV. Independently recompute:

~~~matlab
[Bmaster, Btrans] = B0_3L_Gen(r);
Kmaster = Hex_To_Bytes(master_key_hex);
IVmaster = Hex_To_Bytes(master_iv_hex);
Cmaster = AES_CFB_Encrypt(Kmaster, IVmaster, Bmaster);
Ktrans = SHA3_256([Bmaster; Cmaster]);
EIVmaster = AES_Block_Encrypt(Kmaster, IVmaster);
digest = SHA3_256([IVmaster; EIVmaster]);
IVtrans = digest(1:16);
Ctrans = AES_CFB_Encrypt(Ktrans, IVtrans, Btrans);
Ksuff = SHA3_256([Btrans; Ctrans]);
EIVtrans = AES_Block_Encrypt(Ktrans, IVtrans);
digest = SHA3_256([IVtrans; EIVtrans]);
IVsuff = digest(1:16);
~~~

Verify every returned field against these values. Repeat identical input;
flip one anchor mantissa bit; alter the key; alter the IV. Verify deterministic
identity and appropriate downstream differences. Test malformed key and IV
with hierarchical:InvalidKeyRingInput.

- [ ] **Step 2: Run and confirm Key_3L_Gen is missing**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_key_ring.m'); assertSuccess(r);"
~~~

- [ ] **Step 3: Implement Key_3L_Gen**

Parse root inputs, enforce 32- and 16-byte sizes, call B0_3L_Gen, and evaluate
the formulas above in order. Return this exact scalar structure:

~~~matlab
key_ring = struct( ...
    "K_master", K_master, "K_trans", K_trans, "K_suff", K_suff, ...
    "IV_master", IV_master, "IV_trans", IV_trans, "IV_suff", IV_suff, ...
    "B0_master", B0_master, "B0_trans", B0_trans, ...
    "C0_master", C0_master, "C0_trans", C0_trans);
~~~

Translate only malformed root text/length to hierarchical:InvalidKeyRingInput.
Preserve hierarchical:CryptoUnavailable unchanged.

- [ ] **Step 4: Run key-ring and primitive tests, analyze, and commit**

~~~powershell
matlab -batch "r=runtests({'hierarchical/tests/test_crypto_primitives.m','hierarchical/tests/test_key_anchors.m','hierarchical/tests/test_key_ring.m'}); assertSuccess(r); assert(isempty(checkcode('hierarchical/Key_3L_Gen.m','-id')));"
git add hierarchical/Key_3L_Gen.m hierarchical/tests/test_key_ring.m
git commit -m "feat: add object-bound hierarchical key ring"
~~~

### Task 4: Full-Key Gaussian ELUT Stream

**Files:**
- Create: hierarchical/Key_Stream_Gen.m
- Modify: hierarchical/generate_layer_luts.m
- Modify: hierarchical/ELUT_3L_Gen.m
- Modify: hierarchical/tests/test_layer_luts.m

- [ ] **Step 1: Write failing keyed-stream tests**

Test deterministic finite T-by-1 output, unchanged global RNG, changed output
after flipping the last key bit, changed output for another level label, and
invalid key/label/count. Test that generate_layer_luts(T, sigma, key_ring) and
ELUT_3L_Gen(..., key_ring) return identical layer vectors.

- [ ] **Step 2: Run focused tests and confirm signature failures**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests/test_layer_luts.m'); assertSuccess(r);"
~~~

- [ ] **Step 3: Implement Key_Stream_Gen**

For counters starting at one, explicitly encode uint64 as eight big-endian
bytes and hash:

~~~text
key || UTF8("3D_w/ELUT/v1/" || level) || counter
~~~

Use four seven-byte groups per digest. For each group, construct an exact
53-bit integer from six full bytes and the top five bits of byte seven.
Map it with (value + 0.5)/2^53. Generate 2*ceil(T/2) uniforms and apply paired
Box-Muller cosine/sine equations. Return the first T values. Accept only
master, trans, and suff labels.

- [ ] **Step 4: Revise keyed ELUT interfaces**

generate_layer_luts(T, sigma, key_ring) validates K_master, K_trans, and K_suff
as 32-byte vectors and computes:

~~~matlab
layers.master = sigma.master .* Key_Stream_Gen( ...
    key_ring.K_master, "master", T);
layers.trans = sigma.trans .* Key_Stream_Gen( ...
    key_ring.K_trans, "trans", T);
layers.suff = sigma.suff .* Key_Stream_Gen( ...
    key_ring.K_suff, "suff", T);
~~~

ELUT_3L_Gen accepts the key ring as its fifth argument and delegates to this
function. Keep the existing seed signatures temporarily as an explicitly
non-cryptographic legacy baseline so this commit does not break the teaching
script before Task 5 switches both entry points together.

- [ ] **Step 5: Run LUT and algebra tests, analyze, and commit**

~~~powershell
matlab -batch "r=runtests({'hierarchical/tests/test_layer_luts.m','hierarchical/tests/test_composite_algebra.m'}); assertSuccess(r); assert(isempty(checkcode('hierarchical/Key_Stream_Gen.m','-id')));"
git add hierarchical/Key_Stream_Gen.m hierarchical/generate_layer_luts.m hierarchical/ELUT_3L_Gen.m hierarchical/tests/test_layer_luts.m
git commit -m "feat: generate ELUTs from full hierarchical keys"
~~~

### Task 5: Robust Workflow Integration and Redaction

**Files:**
- Modify: hierarchical/default_hierarchical_config.m
- Create: hierarchical/demo_hierarchical_config.m
- Modify: hierarchical/validate_hierarchical_config.m
- Modify: hierarchical/run_hierarchical_trial.m
- Modify: hierarchical/main_hierarchical.m
- Modify: hierarchical/tests/test_hierarchical_trial.m
- Modify: hierarchical/tests/test_output_artifacts.m
- Modify: hierarchical/tests/test_original_style_demo.m

- [ ] **Step 1: Write failing configuration and workflow tests**

Replace layer_seeds expectations with master_key_hex and master_iv_hex.
Test exact required lengths and hexadecimal validation. Assert the in-memory
trial has key_ring equal to Key_3L_Gen(trial.mesh.r, key, iv). Extend public
artifact forbidden names with iv, anchor, b0, ciphertext, and key_ring.

- [ ] **Step 2: Run workflow tests and confirm old config/signature failures**

~~~powershell
matlab -batch "r=runtests({'hierarchical/tests/test_hierarchical_trial.m','hierarchical/tests/test_output_artifacts.m'}); assertSuccess(r);"
~~~

- [ ] **Step 3: Separate the owner template from demonstration root inputs**

~~~matlab
% default_hierarchical_config.m
config.master_key_hex = "";
config.master_iv_hex = "";

% demo_hierarchical_config.m, for teaching/reproducibility only
config = default_hierarchical_config();
config.master_key_hex = [ ...
    "603deb1015ca71be2b73aef0857d7781" ...
    "f352c073b6108d72d9810a30914dff4"];
config.master_iv_hex = "000102030405060708090a0b0c0d0e0f";
~~~

Keep shared_seed and user_seed for reproducibility. Validate supplied root
fields as nonempty scalar hexadecimal text and remove layer_seeds from
required fields. `run_hierarchical_trial` requires one explicit config;
`run_hierarchical_demo` may select the public demo config when called with no
arguments. The published NIST values provide no confidentiality.

- [ ] **Step 4: Derive the ring after mesh preprocessing**

Replace the old layer generation with:

~~~matlab
mesh = preprocess_mesh(config.mesh_path);
key_ring = Key_3L_Gen(mesh.r, ...
    config.master_key_hex, config.master_iv_hex);
layers = generate_layer_luts(config.T, config.sigma, key_ring);
~~~

Store key_ring only in the owner-side in-memory trial. Do not add it to client
packages or public_config.

- [ ] **Step 5: Switch the teaching script in the same change**

Replace seed parameters in main_hierarchical.m with the demonstration key and
IV. After spherical coordinates add a Generate SHA-3 hierarchical key ring
section, call Key_3L_Gen, expose K_master, K_trans, K_suff, IV_master,
IV_trans, IV_suff, B0_master, and B0_trans, and pass key_ring to
ELUT_3L_Gen. Update test_original_style_demo.m to require these variables and
continue comparing all point sets, metrics, and watermark accuracies with the
robust workflow.

- [ ] **Step 6: Run workflow, teaching, output, and complete tests**

Update only numerical assertions tied to old ELUT seeds. Preserve permission,
redaction, watermark accuracy, output transaction, and RNG assertions.

- [ ] **Step 7: Commit**

~~~powershell
git add hierarchical/default_hierarchical_config.m hierarchical/validate_hierarchical_config.m hierarchical/run_hierarchical_trial.m hierarchical/main_hierarchical.m hierarchical/tests/test_hierarchical_trial.m hierarchical/tests/test_output_artifacts.m hierarchical/tests/test_original_style_demo.m
git commit -m "feat: integrate key ring into hierarchical workflow"
~~~

### Task 6: Student Documentation

**Files:**
- Modify: hierarchical/README.md

- [ ] **Step 1: Update README**

Document this study order:

~~~text
B0_3L_Gen -> AES_Block_Encrypt/AES_CFB_Encrypt/SHA3_256
           -> Key_3L_Gen -> Key_Stream_Gen -> ELUT_3L_Gen
~~~

State that checked-in key/IV values are public demonstration values and must
be replaced for experiments. Explain that shared SKm is required by the
single composite-DLUT algebra and is projection material, not a terminal
level key.

- [ ] **Step 2: Run script parity, redaction, and full tests, then commit**

~~~powershell
matlab -batch "r=runtests('hierarchical/tests','IncludeSubfolders',true); assertSuccess(r);"
git add hierarchical/README.md
git commit -m "docs: expose SHA-3 key derivation in teaching demo"
~~~

### Task 7: Final Verification

**Files:**
- Modify only after measured output changes: hierarchical/results-summary.example.md

- [ ] **Step 1: Run every MATLAB test**

~~~powershell
matlab -batch "results=runtests('hierarchical/tests','IncludeSubfolders',true); disp(results); assertSuccess(results);"
~~~

Expected: zero failures and zero incomplete tests.

- [ ] **Step 2: Run Code Analyzer over every hierarchical source**

~~~powershell
matlab -batch "f=dir('hierarchical/*.m'); bad=[]; for i=1:numel(f), m=checkcode(fullfile(f(i).folder,f(i).name),'-id'); if ~isempty(m), disp(f(i).name); disp(m); bad=[bad;m(:)]; end, end; assert(isempty(bad));"
~~~

Expected: no findings.

- [ ] **Step 3: Run a clean end-to-end demo**

~~~powershell
matlab -batch "c=demo_hierarchical_config(); c.output_dir=string(tempname); t=run_hierarchical_demo(c); assert(all(t.results.watermark_accuracy(3:5)==1)); disp(t.results);"
~~~

Expected: seven artifacts, three watermark accuracies equal to one, and finite
encrypted/decrypted metrics.

- [ ] **Step 4: Check scope and secrets**

~~~powershell
git status --short
git diff --check
git diff --name-only 1970de5..HEAD
~~~

Expected: root SD_gen.m, SKm_Gen.m, SKm_w_Gen.m, water_embed_c.m, and
detection.m remain unchanged. Public trial.mat contains only public_config and
results.

- [ ] **Step 5: Refresh example metrics only when measurements require it**

If results-summary.example.md contains exact old seed-dependent values, update
them from Step 3 and commit with:

~~~powershell
git add hierarchical/results-summary.example.md
git commit -m "docs: refresh keyed hierarchy baseline metrics"
~~~

Otherwise leave the file unchanged and do not create an empty commit.
