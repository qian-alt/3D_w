# SHA-3 Hierarchical Key Ring Design

## 1. Purpose and Scope

Replace the three fixed ELUT reproducibility seeds in the hierarchical LUT
prototype with an object-bound key ring adapted from Fig. 6 and equations
(7)-(14) of the 2023 hierarchical-decryption paper.

The owner supplies one 256-bit master key and one 128-bit master
initialization vector. The system derives the transparent and sufficient
keys and IVs with AES-256-CFB and SHA3-256. The three derived level keys then
drive the three Gaussian ELUTs used by the existing composite-DLUT method.

This feature adapts the paper's key-ring construction to the current radial
LUT encryption method. It does not replace LUT encryption with the paper's
full per-coordinate AES encryption algorithm, and it does not claim
bit-for-bit compatibility with ciphertext produced by the 2023 method.

## 2. Security Hierarchy

The hierarchy is:

```text
K_master > K_trans > K_suff
```

Only `K_master` and `IV_master` are user inputs. `K_trans`, `K_suff`,
`IV_trans`, and `IV_suff` are object-bound derived values. A lower-level key
can derive values below it when it also has the corresponding object anchor,
but it cannot recover a superior key through the one-way SHA3-256 operation.

The hexadecimal configuration inputs are:

```matlab
config.master_key_hex  % exactly 64 hexadecimal characters
config.master_iv_hex   % exactly 32 hexadecimal characters
```

Upper- and lower-case hexadecimal input is accepted. Internally all keys,
IVs, anchors, and ciphertexts are `uint8` column vectors.

## 3. Object Anchor Blocks

The paper divides the mantissa bits of IEEE-754 coordinate values into
hierarchical sub-blocks. The current method encrypts normalized radii, so the
same idea is applied to the preprocessed radius vector `r`.

`B0_3L_Gen.m` performs the mapping:

1. Validate that `r` is a finite, positive, real numeric column vector.
2. Convert each radius explicitly to IEEE-754 binary32 with `single(r)`.
3. Reinterpret each binary32 value as `uint32` without numeric conversion.
4. Read its 23 mantissa bits by bit position, independent of host byte order.
5. With `alpha = 7`, assign mantissa positions 1-7 from the least
   significant end to the master layer and positions 8-14 to the transparent
   layer. The sufficient layer occupies positions 15-21 but is not needed to
   derive a lower key.
6. Traverse radii in their existing order and bits within each seven-bit
   slice from most significant to least significant.
7. Take the first 128 bits of each stream and pack every eight bits
   most-significant-bit first into a 16-byte block.

The outputs are:

```matlab
[B0_master, B0_trans] = B0_3L_Gen(r)
```

At least 19 radii are required because each radius contributes seven bits to
each stream. The explicit bit traversal makes the result reproducible across
little- and big-endian hosts.

## 4. Paper-Derived Key and IV Formulas

`AES_Block_Encrypt.m` implements the raw AES-256 encryption primitive for one
16-byte block. `AES_CFB_Encrypt.m` implements AES-256 in CFB-128 mode without
padding. `SHA3_256.m` returns the 32-byte SHA3-256 digest of an arbitrary byte
vector. Concatenation below means byte concatenation in the displayed order.

The key chain is:

```text
C0_master = AES-256-CFB(K_master, IV_master, B0_master)
K_trans   = SHA3-256(B0_master || C0_master)

C0_trans  = AES-256-CFB(K_trans, IV_trans, B0_trans)
K_suff    = SHA3-256(B0_trans || C0_trans)
```

The IV chain follows equations (11)-(14):

```text
EIV_master = AES-256-BLOCK(K_master, IV_master)
IV_trans   = first_16_bytes(SHA3-256(IV_master || EIV_master))

EIV_trans  = AES-256-BLOCK(K_trans, IV_trans)
IV_suff    = first_16_bytes(SHA3-256(IV_trans || EIV_trans))
```

The distinction is required by CFB: `E_K(IV)` is the AES block-cipher output
used as the first CFB keystream block. Encrypting `IV` as CFB plaintext would
instead produce `IV XOR E_K(IV)` and would not match equations (11)-(14).

`Key_3L_Gen.m` is the student-facing orchestration function:

```matlab
key_ring = Key_3L_Gen(r, master_key_hex, master_iv_hex)
```

It returns a scalar structure containing byte vectors named `K_master`,
`K_trans`, `K_suff`, `IV_master`, `IV_trans`, and `IV_suff`, plus the two
anchor blocks and their first-block ciphertexts for teaching and tests.
Secret key-ring fields must not be included in saved public trial artifacts.

## 5. Cryptographic Runtime

The target MATLAB batch runtime has no JVM and exposes no supported built-in
SHA3-256 or AES API. The implementation therefore uses self-contained MATLAB
implementations of the standard primitives:

```text
Hash:          SHA3-256 with Keccak-f[1600]
Block cipher:  AES-256 encryption primitive
Mode:          CFB with a 128-bit feedback segment
Padding:       none
```

The wrappers validate all sizes before entering the primitive. SHA3 absorbs
bytes at a 1088-bit rate, applies SHA-3 domain suffix `0x06`, and uses the
final `0x80` padding bit. AES expands the 256-bit key into 15 round keys and
uses 14 rounds. CFB encrypts successive feedback blocks with the AES
encryption primitive and XORs the resulting keystream with plaintext.

The code must not shell out, call Java, or silently substitute SHA-2, SHAKE,
another AES mode, or a platform-specific random provider. Standard
known-answer vectors define interoperability.

## 6. Keyed ELUT Generation

Reducing a 256-bit level key to a 32-bit `RandStream` seed would make the
effective secret input too small. `Key_Stream_Gen.m` therefore implements a
deterministic SHA3-256 counter stream.

For level name `x` and counter `i`, it hashes:

```text
K_x || UTF8("3D_w/ELUT/v1/" || x) || uint64_big_endian(i)
```

Digest blocks are concatenated. Successive 53-bit values are mapped to open
interval uniform doubles with `(value + 0.5) / 2^53`. Uniform pairs are
converted to standard normal values with the Box-Muller transform. The first
`T` finite values are multiplied by the layer's `sigma`.

The revised teaching interface is:

```matlab
[ELUT_master, ELUT_trans, ELUT_suff] = ...
    ELUT_3L_Gen(sigma_master, sigma_trans, sigma_suff, T, key_ring)
```

Domain labels ensure that equal key bytes used for different purposes or
levels do not produce the same stream. ELUT generation does not read or
modify MATLAB's global random state.

## 7. Shared Projection Material

The current composite-DLUT algebra requires all encryption layers to use the
same LUT indices at a given projection. Therefore `G`, `SD_w`, `SKm`, vertex
permutation, and ST-DM dither remain shared object-level projection material.
They continue to use `shared_seed` for reproducible experiments and are not
treated as cryptographic secrets.

Giving each level an unrelated SKm sequence would require three separate
decryption passes or a different composite-DLUT representation. That is
outside this feature because it would invalidate the approved single-pass
formulas:

```text
DLUT_suff   = -ELUT_suff + WLUT
DLUT_trans  = -(ELUT_suff + ELUT_trans) + WLUT
DLUT_master = -(ELUT_suff + ELUT_trans + ELUT_master) + WLUT
```

Client packages continue to receive one personalized composite DLUT and only
the projection material needed to apply it. They receive neither terminal
level keys nor individual ELUTs.

## 8. Compatibility and Configuration

The default hierarchical parameter template switches to key-ring mode but
contains no usable owner credential: its root key and IV fields are blank.
The robust workflow requires one explicit config containing a valid owner
key and IV. Public NIST inputs live only in `demo_hierarchical_config()` and
the teaching script, where they provide reproducibility but no confidentiality.
Fixed `layer_seeds` are removed from the default runtime path. A narrowly
scoped legacy seed entry point may remain only where existing regression tests
need to compare the pre-key-ring numerical baseline; it must be named and
documented as non-cryptographic.

`main_hierarchical.m` exposes conspicuously labeled public demonstration
`master_key_hex` and `master_iv_hex` values, calls `Key_3L_Gen` after spherical
preprocessing, and leaves the derived teaching variables visible in the
MATLAB workspace. The robust workflow derives an owner-keyed ring internally
but redacts it from `trial.mat` and client packages. Redaction does not make
the public demonstration values confidential.

README documentation distinguishes:

- the user-supplied root secret and IV;
- object-bound derived keys;
- public reproducibility and projection seeds;
- the fact that this is a key-ring adaptation rather than the complete 2023
  coordinate-encryption algorithm.

## 9. Validation and Tests

The implementation must add automated tests for:

- SHA3-256 known-answer vectors, including the empty-message digest;
- the NIST SP 800-38A AES-256-CFB128 first-block vector;
- hexadecimal input validation and byte-order-independent anchor packing;
- deterministic key-ring output for identical object, key, and IV inputs;
- changed derived keys when the object, master key, or master IV changes;
- exact manual recomputation of both key and IV formulas;
- deterministic keyed ELUTs with finite `T`-by-1 outputs and preserved global
  MATLAB RNG state;
- separation between master, transparent, and sufficient ELUT streams;
- absence of keys, IVs, anchors, and ELUTs from public artifacts;
- successful sufficient, transparent, and master decryption and watermark
  extraction through both workflow entry points;
- continued success of all existing hierarchical tests and MATLAB Code
  Analyzer checks.

No test should assert that a hash can literally be reversed. The hierarchy's
one-way property is documented from the SHA3 construction; tests verify only
the supported forward derivation interfaces and the absence of superior-key
material from lower-level packages.

## 10. Acceptance Criteria

The feature is complete when:

1. One valid master key and IV reproducibly generate the six key-ring values.
2. The implementation matches the selected SHA3 and NIST AES-CFB vectors.
3. ELUTs depend on the corresponding full 256-bit level keys.
4. The existing three composite DLUT permissions still produce their intended
   visual levels and extract the personalized watermark.
5. Public artifacts and client packages contain no secret key-ring material.
6. The original root-level research files remain unchanged.
7. All MATLAB tests and static analysis checks pass.
