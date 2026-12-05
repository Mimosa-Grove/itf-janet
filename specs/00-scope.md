# itf-janet specification scope record

This document states what the specification set models, what stays prose
and what is implementation-time. It follows the itf-ocaml spec-scope
pattern. The contract is the shipped prose in `01-contract.md` and the seven
modules beside it. `coverage.md` carries the routing table and the lowering
record.

## The modelled surface

The set models the observable contract in the value-form clause through the
API-surface clause. Each module is a bounded descriptor model over a finite
pool, in the itf-ocaml shape: pure decision functions, a pool with one
representative per contract shape, invariants that quantify over the
pool and the current state, and run cells that pin the documented
behaviours. Every conformance-config clause of the routing table
lowers to at least one predicate in one module.

| file | models | shipped contract surface |
|---|---|---|
| `value_forms.qnt` | the eleven expression forms, the four depth-universal shape rules, the shape-selection order, the substrate's closed ten-kind universe and its reader and writer reachability split | the value-form clause, the refusal-model clause, the substrate-boundary clause; the deviation ledger entries 1, 8, 9 |
| `trace_structure.qnt` | the top-level object, `vars`, `states`, the two `#meta` shapes, the state-index wire form, `loop`, `params`, the absence rules, members beyond the five | the trace-structure clause, the refusal-model clause, the API-surface clause; the deviation ledger entries 3, 7 |
| `boundary.qnt` | the `{s,e,c}` shape, the shape-only structural malformation, the value-forms-first order, the type-blind consumer boundary, the record constructor's `ambiguous record shape` claim | the boundary clause, the refusal-model clause; the deviation ledger entries 5, 6 |
| `integer_text.qnt` | the `[-][0-9]+` grammar, canonical text, the standalone and wire-form canonicality refusals, the verbatim member text, the read and write asymmetry, the wire-form emission form | the integer-text clause, the trace-structure clause, the writer clause; the deviation ledger entries 4, 5; the format authority and the integer-text rule |
| `reader_refusals.qnt` | the refusal field model, the entry refusal kind, the collect-then-order parse pair, the duplicate rule at every decoded depth, the depth bound, the total precedence order and its stage chain, the tagged outcome surface, the four entry points' stage composition, the corpus pin binding with the corpus pin digest value | the substrate clause, the refusal-model clause, the substrate-boundary clause, the API-surface clause; the acceptance clause; the corpus pin |
| `writer_determinism.qnt` | the rendered-form sort, insertion-order records, the table-backed objects' sorted member order, the tag-before-value rule, the non-canonical write refusal, the four further gate refusals, the canonical-byte emission rules (whitespace, minimal escaping, UTF-8), the three carried regions, the nil-member rule, byte stability | the writer clause, the trace-structure clause; the deviation ledger entries 1, 5; UTF-8 validation and byte stability |
| `budget.qnt` | the opt-in per-node callback, the one-consultation rule at every reader entry point that visits nodes (the four reader entry-point names), the absence of a hidden default, the named stopped outcome | the budget clause, the API-surface clause; the caller-owned budget; the budget cells |

## What stays prose

The set states decisions as predicates; the following stay prose
because a finite descriptor model cannot carry them, or because the
shipped contract already carries them better.

- The fixture corpus itself. The 143 fixtures, their expected outcomes
  and the corpus SHA-256 are data at the pin (`the corpus pin`, the acceptance clause). The
  set models the pin binding: the counts, the refusal-on-stale rule.
  It does not embed fixtures.
- The consumer's declared-type reading. The shipped contract's boundary
  (the boundary clause) gives the consumer the declared type, the i64 bound,
  canonicalisation and the integer reading. `boundary.qnt` models the
  consumer side as an explicit function the library never computes.
  The consumer's own class table (the itf-ocaml per-position classes
  12, 13 and 16) is not modelled: v0.1.0 has no anchor integration
  (the deferred consumer integration), and a class-free refusal carries no class number (the substrate no-class rule).
- The prior-art survey, the sources and the documentation standard
  are the project documents and they do not ship.
- The deviation ledger's justification prose. The set models the
  ledger's operative rows as predicates; the reasons stay in the
  shipped contract and, later, in the README.

## What is implementation-time

- The Janet module layout, the constructor implementations, the
  reader pipeline and the writer pipeline (the API-surface clause,
  implementation time).
- The benchmark record (the bench record) and the CI triad (the CI gate).
- The fixture adjudication and the Janet capture of the trace loop
  (the routing clause, the routing slot's chain). The predicates are the lowering
  artefact; the chain's later links are implementation-time work.
- The conformance configs themselves. Each coverage row names its
  future test instrument; the instruments are built when the
  implementation lands.

## Referenced identifiers

- The substrate no-class rule: the substrate never assigns an
  ITF refusal class; the class belongs to the consumer at its declared
  type (the janet-json 0.2.0 contract).
- SHA-256: the digest algorithm that pins the acceptance corpus, in
  the corpus pin form.
- the routing slot: the routing clause's routing and trace slot, which defers
  the machine lowering to this set.

## Verification posture

Each module passed `quint verify` over its full invariant set and the
`quint-audit` lint, in fresh processes. The run cells execute under
`quint test` with an anchored selector. The pools are finite and small,
so the verify runs are bounded and complete over the modelled shapes.
A shape outside a pool is outside the model; the pool-completeness
invariants (`i_forms_closed`, `i_one_kind`, the coverage checks) fail
if a pool loses a representative, which is the guard against silent
narrowing.
