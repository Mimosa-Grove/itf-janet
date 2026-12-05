# itf-janet acceptance-criterion traceability

One row per acceptance criterion. The ADR-015 listing is withdrawn and
carries its replacement action in its row. A row names the criterion's
model artefact in this spec set, or its implementation-time routing. The
coverage table (`coverage.md`) is the clause-level record; this document
is the criterion-level record.

| criterion | clause | artefact or routing |
|---|---|---|
| the corpus agreement | acceptance and refusal agreement over the bound population; the writable rule; the named refusal with path and kind | `reader_refusals.qnt`: `i_corpus_pin`, `i_outcome_surface`, `i_duplicate_decoded`; `01-contract.md` C-1. The fixture adjudication itself is implementation-time work (the corpus is data at the pin) |
| the semantic round-trip | semantic round-trip by value identity over the bound population | routed implementation-time (the read/write/read pipeline test). The model side: `writer_determinism.qnt` `i_byte_stable`, `i_no_bare_number`; `integer_text.qnt` `i_no_rewrite` |
| the byte identity | byte identity on the canonical fixture set | routed implementation-time. The model side: `writer_determinism.qnt` `i_pair_stable`, `i_triple_stable`, `i_entry_stable`, `i_record_insertion`, `i_object_member_order` |
| the refusal cells | every refusal kind has a trigger cell and a non-trigger cell | `reader_refusals.qnt`: `i_one_kind` (reachability half), `i_precedence_total`, `i_class_allocation` (the classed reader kinds' numbers); the trigger and non-trigger cell pairs per kind are the planned conformance-config instrument named in `coverage.md` |
| the form cells | every ADR-015 form has a read cell and a write cell | `value_forms.qnt` `i_forms_closed`, `i_unserializable_shape`; `writer_determinism.qnt` `i_forms`, `i_unit_writes_back`; `boundary.qnt` `i_record_preserved` |
| the constructor cells | the value constructors enforce their contracts | `boundary.qnt` `i_missing_key`, `i_extra_key`, `i_type_blind` (the record claim); `value_forms.qnt` `i_variant_tag`, `i_variant_exact`, `i_unit_exact`, `i_bigint_text`; the constructor implementations are implementation-time work |
| the budget cells | the opt-in budget callback, once per visited node, no hidden default, named stopped outcome | `budget.qnt`: `i_calls`, `i_no_default`, `i_stop_named`, `i_stop_wins` |
| the CI gate | install and load under the Janet floor, AGPL, README line, the declared substrate dependency, CI triad with the spec gate | routed implementation-time. The spec gate's input is this set |
| the bench record | the benchmark record | routed implementation-time |
| the text gates | style and clean-room gates on every published file | routed implementation-time (at publication) |
| the corpus pin | the corpus pin as a SHA-256 over the enumerated set; a missing or stale pin is a refusal | `reader_refusals.qnt`: `i_corpus_pin` |
| the spec gate | the shipped Quint set passes `quint verify` and `quint-audit` lint, seven modules in the itf-ocaml shape | this spec set: seven modules, all verified; the lint passes with 6 advisory rows (8 issues; QL003 and QL009) on `integer_text.qnt`, `writer_determinism.qnt` and `boundary.qnt`. The CI wiring is the CI gate's implementation-time row |
| the ADR-015 listing | withdrawn: the ADR-015 listing is a third-party artefact and gates nothing | the publication action replaces it: one upstream contribution submits itf-ocaml and itf-janet; the submission state is recorded, the merge is tracked in the tracking record |

## Referenced identifiers

- ADR-015: the Apalache decision record that defines ITF. The format
  authority (the format authority).
- C-1: the reader's accept and refuse surface, stated in
  `01-contract.md`.
- SHA-256: the digest algorithm that pins the acceptance corpus, in
  the corpus pin form.

The coverage law: this set ships the seven modules, and every
conformance row above names a clause that carries a Quint predicate in
that set. `coverage.md` records that lowering for all 17 routing rows.
