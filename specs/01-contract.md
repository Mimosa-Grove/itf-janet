# itf-janet contract prose

This document states the observable contract items the models cite. A
consumer, a reviewer or a test author cites these items by number. The
models formalise them; this document states them so the predicates
have a prose anchor. The clauses below are the authority; this document
restates no clause the models do not cite. The substrate
contract is cited, never restated (the cite-never-restate rule).

## The clause register

The shipped prose cites each contract clause by name. This register defines
each name once and names its carrier. A reader of the published set
resolves every clause name through this table.

| clause name | definition | carried by |
|---|---|---|
| the acceptance clause | the shipped contract's count bindings: the bound acceptance rows and the bound refusal rows of the corpus | `reader_refusals.qnt` (`i_corpus_pin`) |
| the API-surface clause | the reader's three tagged outcomes and the refusal field model | `reader_refusals.qnt` (`i_outcome_surface`) and `trace_structure.qnt` (`i_trace_meta_value`) |
| the boundary clause | the `{s,e,c}` structure and the type-blind consumer boundary | `boundary.qnt` |
| the budget clause | the opt-in per-node callback and the named stopped outcome | `budget.qnt` |
| the integer-text clause | the `[-][0-9]+` grammar and canonical decimal text at every integer position | `integer_text.qnt` |
| the refusal-model clause | the refusal kinds, their class allocation and the total precedence order | `reader_refusals.qnt` |
| the routing clause | the 17-row routing table that assigns each contract clause a backend and a coverage class | `coverage.md` |
| the substrate clause | the janet-json 0.2.0 facts the library cites: member order, both duplicate offsets, byte offsets and verbatim number lexemes | the janet-json 0.2.0 contract, cited and not restated |
| the substrate-boundary clause | the library's hand-off to the substrate: the retained decode facts and the reader and writer reachability split | `value_forms.qnt` and `reader_refusals.qnt` |
| the trace-structure clause | the top-level trace object, `vars`, `states`, the two `#meta` shapes, `loop`, `params` and the absence rules | `trace_structure.qnt` |
| the value-form clause | the eleven accepted expression forms and the four depth-universal shape rules | `value_forms.qnt` |
| the writer clause | canonical byte emission, the order rules and the five gate refusals | `writer_determinism.qnt` |
| the corpus pin | the SHA-256 over the enumerated fixture set at tag `v0.2.0`, commit `b97f0ed1c` | `reader_refusals.qnt` (`i_corpus_pin`) |

The full statement of each clause is its `C-n` section below, where one
exists, or the shipped carrier the row names. A module comment or the
coverage table can also name a clause of its own model. Those names refer
to predicates inside that model, and they are not contract clauses.

## Referenced identifiers

- ADR-015: the Apalache decision record that defines ITF. The format
  authority (the format authority).
- C-1: the reader's accept and refuse surface, stated above.
- C-2: the value-form domain, stated above.
- C-3: the integer-text model, stated above.
- C-4: the `{s,e,c}` boundary, stated above.
- C-5: the writer's determinism surface, stated above.
- C-6: the budget callback's shape, stated above.
- the substrate kind order: the substrate's refusal field model and total kind order (the
  janet-json 0.2.0 shipped contract).
- the substrate duplicate rule: the substrate's duplicate rule with both key offsets and the
  `offset-first` field.
- the substrate no-class rule: the substrate's no-class rule; the class belongs to the
  consumer at its declared type.
- the cite-never-restate rule: the substrate's cite-never-restate adoption rule.

## C-1. The reader's accept and refuse surface

The reader accepts an ITF trace over the format-owned population: the
31 bound refusal rows and the 79 bound acceptance rows of the shipped contract's
count bindings (the acceptance clause). Over the whole corpus the reader's own
rules accept 111 of the 143 fixtures and refuse 32: the 31 bound rows
and `ignored-duplicates`.

An accepted read returns the tagged outcome `{:status :ok :trace t}`.
A refused read returns `{:status :refused :refusal r}`. A stopped read
returns `{:status :stopped :visit v}`. Every reader entry point
returns a tagged outcome table, and no exception escapes (the tagged-outcome surface,
the API-surface clause). The corpus expected outcome for `unserializable` names
class 11, and the shipped contract marks that label as the consumer's class,
not a comparison target. The `decode-trace` entry point runs the
trace-shape checks and the value-decode stage (the API-surface clause).

A refusal is a value with `kind`, `path`, `offset`, `text` and
`class`, plus `offset-first` for a duplicate member (the substrate clause,
the substrate kind order, the substrate duplicate rule). A
decode-stage refusal carries a JSON path where the input supplies one;
the argument refusal and the entry refusal carry no path and no
offset, because their refused inputs are the API argument and the
unread input (the substrate clause, the refusal-model clause). A class-free refusal leaves
`:class` nil; the class-free kinds are the integer-text, null,
structural, `#unserializable` shape and `ambiguous record shape`
refusals (the refusal-model clause, the substrate no-class rule; the adopted itf-ocaml allocation assigns
the `#unserializable` shape no class). Four further kinds are
class-free by allocation silence: `entry`, `max-depth`,
`number-out-of-range` and `invalid-argument`; the adopted allocation
states no class row for them, and the substrate no-class rule assigns no class, so the model
asserts none. Every other refusal carries the format-level class the
itf-ocaml allocation states.

The refusal order is total (the refusal-model clause): an entry refusal precedes a
parse refusal, a parse refusal precedes a trace-shape refusal, a
trace-shape refusal precedes a value-form refusal, a value-form
refusal precedes an integer-text refusal, and a construct refusal
precedes a gate refusal. The entry refusal is the taxonomy's seventh
family, the `entry` kind: an argument outside the entry point's domain
(the refusal-model clause). The parse pair is settled by the collect-then-order rule: the parse stage
collects the grammar condition and the UTF-8 condition over the whole
input, and `json-syntax` precedes `invalid-utf8` in the order, so a
mixed document refuses `json-syntax`. The parse stage refuses
`json-syntax`, `invalid-utf8` and `max-depth` (the substrate clause): the collect-then-order rule selects among the pair, and the depth refusal ranks after it
(the substrate kind order rank 9). The `invalid-argument` kind selects at the value
stage (the substrate clause, the refusal-model clause).

The order's domain is the reader pipeline. The total order ranks the
reader's stages. The stages are entry, parse, trace shape, value form
and integer text. The construct and gate stages rank after the reader's
stages. The cross-pipeline pairs stand unexercised, because no input
reaches two pipelines' stages at one entry point. Construct refusals
arise at the value constructors and gate refusals at the writer, on
entry points no reader stage reaches.

## C-2. The value-form domain

An expression position is the value of a `vars` name, at every depth
(the value-form clause). The value forms and their four shape rules apply there
and nowhere else. A bare JSON null at an expression position is the
class-free `null value` refusal. A bare JSON number is the bare-number
refusal. The eleven accepted forms are ADR-015's ten plus the unit
accommodation (the deviation ledger entry 1).

The trace `#meta` content, an extra top-level member's value and a
non-vars state member are the three carried regions. The substrate
decodes them, so its refusals and the duplicate rule apply there; the
value forms do not (the value-form clause).

## C-3. The integer-text model

Every integer is decimal text; no integer path uses a Janet number
(the integer-text rule). The grammar is `[-][0-9]+`. A standalone `#bigint` value and a
wire-form lexeme (`loop`, state `#meta.index`) must carry canonical
text: no leading zero, except the single value `0`, and no negative
zero. The reader refuses `007`, `00` and `-0` as the class-free
`non-canonical integer text` refusal (the deviation ledger entry 4). A `#bigint` member
inside the `{s,e,c}` shape passes the grammar check only, and the
library preserves its text verbatim, sign, exponent and chunks alike
(the deviation ledger entry 5). The writer requires canonical text in every position and
refuses instead of repairing.

## C-4. The `{s,e,c}` boundary

An object whose member names are exactly `s`, `e` and `c` is the
`{s,e,c}`-shaped object. The library preserves it as an ordered record
in its source order and never reads it as an integer (the boundary clause,
value identity). The structural contract is shape-only: `s` and `e` must be
`#bigint` objects and `c` an array of `#bigint` objects; a member that
is a valid form but not a `#bigint` object is the class-free
structural refusal (the deviation ledger entry 6). The value-form rules run first, so
`{"#bigint":"1","x":2}` at `s` is the hash-shape refusal, not the
structural refusal.

The member text checks precede the structural verdict. A member whose
text leaves the grammar is the `non-decimal integer text` refusal, and
a `#bigint` member whose value is not a JSON string takes the same
kind. A shape that carries both a member text defect and a
structurally malformed member therefore refuses at the member path
with the non-decimal kind. The structural refusal fires only when no
member text defect competes.

The library is type-blind. It owns the structure, the grammar, the
duplicate rule and the value forms. The consumer owns the declared
type, the i64 bound, canonicalisation and the integer reading. The
record constructor refuses exactly the member sets the unit and
variant constructors claim: the exact `{"tag":"UNIT"}` object and the
exact two-member `tag`/`value` object with a string tag. That refusal
is the class-free `ambiguous record shape` refusal (the boundary clause).

## C-5. The writer's determinism surface

The writer emits canonical bytes (the writer clause): no insignificant
whitespace, record fields in insertion order, `tag` before `value` in
a variant, sets and map entries sorted by rendered form, minimal
escaping, UTF-8 with no `\u` escape for a non-ASCII character. The
writer sorts every emitted table-backed object's members by rendered
form, matching the substrate's encode and the set and map rule
(the writer clause). Two
runs over the same value produce identical bytes (byte stability). The sort is by
rendered form, not by hash order, so the output is stable across
processes.

The three carried regions emit as plain JSON: a number there is a bare
JSON number and no value form applies (the writer clause). A member whose
value is nil is absent and omitted; a JSON null is the keyword `:null`
and is emitted. The unit form writes back as `{"tag":"UNIT"}`. That is
the one accommodation.

A refused write returns the tagged outcome `{:status :refused :refusal
r}`. The writer's gate refusals number five, and each carries a named kind:
`non-canonical integer text`, `bare-number` (the out-of-contract value
at a value position), `unencodable-type` (the substrate's
encode-stage kind, cited from its closed universe), the `#map` shape
and the `#unserializable` shape. Four substrate kinds can also refuse:
`cycle`, `max-depth`, `invalid-key` and `non-finite-number`. The checks
that run before the gates can refuse `entry`, `trace-shape`,
`state-shape`, `vars-name`, `state-meta`, `params-shape`,
`param-element` and `non-decimal integer text`. The refusal carries
its kind and a path where the value supplies one. It carries no byte
offset, because no parser runs on the write path. The refusal's class
follows the
itf-ocaml allocation (the refusal-model clause). The `bare-number` refusal and the
`#map` shape refusal are value-form refusals, and each carries class
10. The `non-canonical integer text`, `unencodable-type` and
`#unserializable` shape refusals carry no class number. A class-free
refusal leaves `:class` nil (the refusal-model clause and the API-surface clause, the substrate no-class rule).

## C-6. The budget callback's shape

The budget is opt-in and caller-owned (the budget clause, the caller-owned budget). The reader
consults a caller's callback once per visited node. v0.1.0 sets no
default deadline and hides none: a caller that passes no callback gets
no budget check and is never stopped. A stop result ends the read and
returns the named stopped outcome whose `:visit` table carries
`:nodes`, `:path` and `:offset`. A stop before a later refusal returns
the stopped outcome; the refusal is never reached. The callback's cost
is measured and published (the bench record).
