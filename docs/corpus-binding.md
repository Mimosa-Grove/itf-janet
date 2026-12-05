# Corpus binding record

The corpus binding is the acceptance proof. The reader runs
over every fixture of the pinned corpus. Each row asserts its verdict against
the recorded expected outcome. The run records zero mismatches.

## 1. The pin and the digest

The corpus is quint-checktrace at tag `v0.2.0`, commit `b97f0ed1c`. The tree
holds 143 `.itf.json` fixtures. The corpus digest re-derives from the enumerated
set.

| item | value |
|---|---|
| corpus | quint-checktrace `v0.2.0` |
| commit | `b97f0ed1c` |
| fixtures | 143 |
| corpus digest stated | `3db73d2297a0e78d1d5581655bc30b3cb07b4464633e0765d568eee0d340a9bc` |
| corpus digest derived | `3db73d2297a0e78d1d5581655bc30b3cb07b4464633e0765d568eee0d340a9bc` |
| result | match |

The digest construction is the corpus digest form. Each line is the file's SHA-256, two
spaces and the path relative to the repository root. The lines sort in byte
order. One SHA-256 covers the resulting file.

## 2. The count bindings

The binding asserts the count bindings.

| count | expected | measured |
|---|---|---|
| corpus fixtures | 143 | 143 |
| fixture traces with expected outcomes | 125 | 125 |
| hand-verified fixtures | 8 | 8 |
| producer traces | 10 | 10 |
| bound accepted fixtures | 79 | 79 |
| decode-stage refusals | 63 | 63 |
| bound refusal fixtures | 31 | 31 |
| refusals outside the bound population | 32 | 32 |
| accepted fixtures outside the bound population | 1 | 1 |
| exit-0, exit-1, exit-2 root fixtures | 41, 10, 74 | 41, 10, 74 |

The reference side records 63 refusal rows and 70 accepted rows. The root
expected-outcome set holds 125 files, the hand-verified set 8 files and the
producer-trace set 10 files.

## 3. The excluded rows

The four excluded populations and their rows.

### Consumer-owned (16)

`bigint-chunk-range`, `bigint-e-noncanonical`, `bigint-empty-chunks`,
`bigint-group-count`, `bigint-leading-zero-chunk`, `bigint-negative-exponent`,
`bigint-negative-over-i64`, `bigint-positive-over-i64`,
`bigint-s-negative-zero`, `bigint-s-two-chunk`, `bigint-sign`,
`bigint-too-wide`, `bigint-trailing-zero-chunk`, `bigint-width-mismatch`,
`bigint-width`, `bigint-zero-chunk`.

The boundary rule assigns the i64 bound, the chunk arithmetic and the
canonicalisation to the consumer.

### Out of scope (8)

`class13-int-for-record`, `class13-list-element`, `class13-variant-position`,
`collision-record`, `collision-unit`, `meta-source-absent-strict`,
`meta-source-mismatch-strict`, `meta-source-number-strict`.

The declared-type rows are N1 and the `--strict-source` rows are N3.

### Checker policy (8)

`loop-negative`, `loop-out-of-range`, `ordinal-duplicate`, `ordinal-mismatch`,
`ordinal-partial`, `params-nonempty`, `states-empty`, `unserializable`.

No contract clause covers the verdict.

### Accepted outside (1)

`ignored-duplicates`. The reference accepts it because it leaves an ignored
key uninspected. The duplicate-member rule refuses it as
`:duplicate-member`, class 2.

## 4. The per-row table

The table records every fixture's population, reference verdict, library
verdict, kind, class and path. The library path uses the substrate form. The
refusal path column records the path verbatim. The `vars-empty-element` row
records the corpus token `vars` in the binding: the fixture places the empty
name at index 1, so the library path is `vars/1`.

| fixture | population | reference | actual | kind | class | path |
|---|---|---|---|---|---|---|
| `apalache-instrumentation.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-10e15-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-10e15.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-9007199254740993-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-9007199254740993.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-999999999999999999-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-999999999999999999.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-beyond-i64-typescript.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-chunk-noncanonical.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-chunk-range.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-e-noncanonical.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-empty-chunks.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-group-count.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-i64-max-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-i64-max.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-i64-min-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-i64-min.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-ignored-key-fail.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-leading-zero-chunk.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-negative-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-negative-exponent.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-negative-over-i64.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-negative.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-nested.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-positive-over-i64.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-record-shape.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `bigint-s-negative-zero.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-s-noncanonical.itf.json` | bound-refusal | refuse | refused | non-decimal-integer-text | - | `/states@0/0/x@0/s@0` |
| `bigint-s-two-chunk.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-sign.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-too-wide.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-trailing-zero-chunk.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-width-mismatch.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-width.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigint-zero-chunk.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `bigs-rust.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `class10-bare-number.itf.json` | bound-refusal | refuse | refused | bare-number | 10 | `/states@0/0/count@0` |
| `class10-bigint.itf.json` | bound-refusal | refuse | refused | non-decimal-integer-text | - | `/states@0/0/count@0` |
| `class10-map.itf.json` | bound-refusal | refuse | refused | map-shape | 10 | `/states@0/0/m@0` |
| `class10-set.itf.json` | bound-refusal | refuse | refused | set-shape | 10 | `/states@0/0/s@0` |
| `class10-tup.itf.json` | bound-refusal | refuse | refused | tuple-shape | 10 | `/states@0/0/t@0` |
| `class10-variant-tag.itf.json` | bound-refusal | refuse | refused | bare-number | 10 | `/states@0/0/v@0/tag@0` |
| `class13-int-for-record.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `class13-list-element.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `class13-variant-position.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `class9-record-hash.itf.json` | bound-refusal | refuse | refused | hash-shape | 9 | `/states@0/0/r@0` |
| `class9-two-hash.itf.json` | bound-refusal | refuse | refused | hash-shape | 9 | `/states@0/0/count@0` |
| `class9-unknown-hash.itf.json` | bound-refusal | refuse | refused | hash-shape | 9 | `/states@0/0/count@0` |
| `cli-values.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `collision-record.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `collision-unit.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `const-instance.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `duplicate-members.itf.json` | bound-refusal | refuse | refused | duplicate-member | 2 | `/states@0/0/count@1` |
| `extra-key.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `forged-ignored-key.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `forged-path\nSummary: 1 pass, 0 fail (exit 0)/trace.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `forged-source-meta.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-evaluation-error.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-init-fail.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-mixed.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-pass.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-precedence-scope.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-precedence.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `hand-verified/hand-violation.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `ignored-duplicates.itf.json` | accepted-outside | accept | refused | duplicate-member | 2 | `/states@0/0/extra@0/a@1` |
| `ignored-malformed-bigint.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `json-garbage.itf.json` | bound-refusal | refuse | refused | json-syntax | 1 | `` |
| `json-top-array.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `` |
| `json-trailing.itf.json` | bound-refusal | refuse | refused | json-syntax | 1 | `` |
| `json-truncated.itf.json` | bound-refusal | refuse | refused | json-syntax | 1 | `` |
| `loop-fail.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `loop-negative.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `loop-out-of-range.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `loop-valid.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `mbt-vars.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `meta-source-absent-strict.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `meta-source-mismatch-strict.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `meta-source-number-strict.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `meta-source-number.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `meta-top-number.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `/#meta@0` |
| `meta-top-string.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `/#meta@0` |
| `missing-variable.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `/states@0/0` |
| `nested-instance.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `newline-render.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `ordinal-absent.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `ordinal-duplicate.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `ordinal-mismatch.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `ordinal-noninteger.itf.json` | bound-refusal | refuse | refused | state-meta | 6 | `/states@0/0/#meta@0/index@0` |
| `ordinal-partial.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `params-empty.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `params-nonempty.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `params-null.itf.json` | bound-refusal | refuse | refused | params-shape | 8 | `/params@0` |
| `params-number.itf.json` | bound-refusal | refuse | refused | params-shape | 8 | `/params@0` |
| `params-string.itf.json` | bound-refusal | refuse | refused | params-shape | 8 | `/params@0` |
| `plain-pass.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `render-shapes.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `render-truncate.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-action-invariant.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-def-invariant.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-export-visible.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-hidden-import.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-invariant-absent.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-main-absent.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-param-val.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-puredef-invariant.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `resolver-temporal-invariant.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `shapes-rust.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `shapes-typescript.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `source-mismatch.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `state-meta-not-object.itf.json` | bound-refusal | refuse | refused | state-meta | 6 | `/states@0/0/#meta@0` |
| `state-not-object.itf.json` | bound-refusal | refuse | refused | state-shape | 4 | `/states@0/0` |
| `states-empty.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `states-not-array.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `/states@0` |
| `status-ok-failing.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `status-violation-passing.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `tagged-record.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `text-escapes.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/bigs.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/const-instance.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/lasso.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/nested-instance.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/plain-mbt.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/plain.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/shapes-ts.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/shapes.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/two-instance.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `traces/violating.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `two-instance.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `unit-result.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `unit-tuple-accepted.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `unknown-top-level-fields.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `unserializable.itf.json` | excluded-refusal | refuse | ok | - | - | `-` |
| `utf8-invalid.itf.json` | bound-refusal | refuse | refused | invalid-utf8 | 14 | `` |
| `value-forms.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `variant-accepted.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `vars-all-empty.itf.json` | bound-refusal | refuse | refused | vars-name | 15 | `/vars@0/0` |
| `vars-element.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `/vars@0/1` |
| `vars-empty-element.itf.json` | bound-refusal | refuse | refused | vars-name | 15 | `/vars@0/1` |
| `vars-empty.itf.json` | bound-refusal | refuse | refused | vars-name | 15 | `/vars@0` |
| `vars-not-array.itf.json` | bound-refusal | refuse | refused | trace-shape | 2 | `/vars@0` |
| `vars-omits-declared.itf.json` | bound-accepted | accept | ok | - | - | `-` |
| `violating-trace.itf.json` | bound-accepted | accept | ok | - | - | `-` |

## 5. The reference re-derivation

The reference checker builds at the pin. Its corpus suite re-derives the
recorded outcomes.

- Build: `opam exec -- dune build` in the pinned tree, exit 0.
- Suite: `opam exec -- dune exec test/test_main.exe -- test corpus`, one test
  run, `[OK] corpus decode and metadata`, 95.7 s.
- Coverage: the 133 recorded expected outcomes, namely 125 root fixtures and 8
  hand-verified fixtures.
- Result: every recorded outcome agrees with the reference decoder.

## 6. Reproduction

Run `./run_tests.sh` once first. It fetches the pinned substrate into
`_build/deps`. Both commands below read the dependency from that path, so no
installed module farm is needed.

Run the instrument from the repository root with the corpus checkout at the
pin:

```sh
JANET_PATH="$PWD/_build/deps" janet tests/corpus-bind.janet <corpus-root>
```

The instrument prints one row per fixture, the population counts, the
reference counts, the exit triple, the digest pair and `CORPUS END-MARKER`.
The suite runs the instrument when `ITF_CORPUS_ROOT` names the corpus checkout:

```sh
JANET_PATH="$PWD/_build/deps" ITF_CORPUS_ROOT=<corpus-root> ./run_tests.sh
```
