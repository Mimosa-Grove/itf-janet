// itf-janet integer text. The decimal grammar, canonical text, the
// standalone reader refusal, verbatim shape-member text, the wire-form
// positions and the read/write asymmetry of the deviation ledger entry 5. Contract:
// the integer-text clause and the trace-structure clause; the deviation ledger entries 4 and 5; the integer-text rule and the no-arithmetic rule.
// AGPL-3.0-or-later.
//
// A text is modelled by the observable features the scanner reads: the sign,
// the digit count, whether the first digit is a zero, whether the single
// digit is zero and whether a non-digit character sits in the run. The
// grammar is `[-][0-9]+`. Canonical text is an optional minus and a digit run
// with no leading zero, except the single value 0. No integer path uses a
// Janet number (the integer-text rule): every position here is decimal text.
module itfJanetIntegerText {

  // Standalone is a `#bigint` value at an expression position. ShapeMember is
  // a `#bigint` member inside the `{s,e,c}` shape. WireForm is the `loop`
  // member or a state `#meta.index`: a bare JSON integer whose lexeme follows
  // the standalone rules (the integer-text clause and the trace-structure clause).
  type Position = Standalone | ShapeMember | WireForm

  type Text = {
    hasMinus: bool,
    hasPlus: bool,
    digits: int,
    zeroDigit: bool,
    leadingZero: bool,
    junk: bool,
  }

  type Refusal =
    | RNone
    | RNonDecimal
    | RNonCanonical

  // The class a library refusal reports. The format-level classes follow the
  // itf-ocaml allocation (the refusal-model clause): class 10 is the consumer-assigned
  // class for integer text at the value path. The library reports no class
  // for any integer-text refusal (the substrate no-class rule), so `classOf` is NoClass on every
  // input. The type carries both variants so `i_class_free` has a falsifying
  // value: a model that let the library assign the consumer's class fails it.
  type ClassNo = C10 | NoClass

  pure def txt(
    minus: bool,
    plus: bool,
    digits: int,
    zero: bool,
    leading: bool,
    junk: bool
  ): Text = {
    hasMinus: minus,
    hasPlus: plus,
    digits: digits,
    zeroDigit: zero,
    leadingZero: leading,
    junk: junk,
  }

  // ADR-015's grammar: an optional minus and a digit run.
  pure def grammar(t: Text): bool =
    and {
      not(t.hasPlus),
      not(t.junk),
      t.digits > 0,
    }

  // Canonical text: grammar, no leading zero except the single digit 0 and
  // no negative zero.
  pure def canonical(t: Text): bool =
    and {
      grammar(t),
      not(t.leadingZero),
      not(and { t.hasMinus, t.zeroDigit }),
    }

  // The reader accepts canonical text at a standalone position and at a
  // wire-form position, and checks the grammar only inside `{s,e,c}`
  // (the integer-text clause and the trace-structure clause).
  pure def readerAccept(t: Text, p: Position): bool =
    if (p == ShapeMember) grammar(t) else canonical(t)

  pure def readerRefusal(t: Text, p: Position): Refusal =
    if (not(grammar(t))) RNonDecimal
    else if (p != ShapeMember and not(canonical(t))) RNonCanonical
    else RNone

  // The writer refuses non-canonical input in every position. It never
  // repairs a value, so an accepted write emits the input text unchanged.
  pure def writerAccept(t: Text, p: Position): bool = canonical(t)

  pure def writerRefusal(t: Text, p: Position): Refusal =
    if (not(grammar(t))) RNonDecimal
    else if (not(canonical(t))) RNonCanonical
    else RNone

  pure def writerOutput(t: Text, p: Position): Text = t

  // The writer's emission form per position (the writer clause, the format authority): the
  // standalone and shape-member integers emit as `#bigint` objects; the
  // `loop` member and a state `#meta.index` emit as bare JSON integers. The
  // canonical-text refusal is the same rule in every position (i_writer).
  // The walked position is the state anchor; the rule lives in
  // `writerEmission`.
  type Emission = EBigintObject | EBareInteger

  pure def writerEmission(p: Position): Emission =
    if (p == WireForm) EBareInteger else EBigintObject

  val i_emission_form = and {
    implies(position == WireForm, writerEmission(position) == EBareInteger),
    implies(position != WireForm, writerEmission(position) == EBigintObject),
  }

  // The library reports no class for any integer-text refusal: the
  // consumer's declared type decides the class (the refusal-model clause, the substrate no-class rule).
  pure def classOf(r: Refusal): ClassNo = NoClass

  // Canonical spellings.
  pure def tZero: Text = txt(false, false, 1, true, false, false)
  pure def tOne: Text = txt(false, false, 1, false, false, false)
  pure def tNegOne: Text = txt(true, false, 1, false, false, false)
  pure def tLong: Text = txt(true, false, 19, false, false, false)
  // Spellings inside the grammar that are not canonical.
  pure def tLeadingZero: Text = txt(false, false, 2, false, true, false)
  pure def tTwoZeros: Text = txt(false, false, 2, true, true, false)
  pure def tNegZero: Text = txt(true, false, 1, true, false, false)
  pure def tChunkLeading: Text = txt(false, false, 2, false, true, false)
  pure def tChunkPadded: Text = txt(false, false, 14, false, true, false)
  // Spellings outside the grammar.
  pure def tPlus: Text = txt(false, true, 1, false, false, false)
  pure def tJunk: Text = txt(false, false, 2, false, false, true)
  pure def tEmpty: Text = txt(false, false, 0, false, false, false)

  pure def TextPool: Set[Text] = Set(
    tZero,
    tOne,
    tNegOne,
    tLong,
    tLeadingZero,
    tTwoZeros,
    tNegZero,
    tChunkLeading,
    tChunkPadded,
    tPlus,
    tJunk,
    tEmpty
  )

  var text: Text
  var position: Position

  action init = all {
    nondet t = TextPool.oneOf()
    nondet p = Set(Standalone, ShapeMember, WireForm).oneOf()
    all { text' = t, position' = p }
  }

  action visit = all {
    nondet t = TextPool.oneOf()
    nondet p = Set(Standalone, ShapeMember, WireForm).oneOf()
    all { text' = t, position' = p }
  }

  action step = any { visit }

  // The run-step helper assigns every state variable, so the effect of
  // `then(init, ...)` matches init's update set (the QNT000 rule). The
  // unvaried variable sits at the standalone position the emission cells do
  // not read.
  action setText(t: Text): bool = all {
    text' = t,
    position' = Standalone,
  }

  // I-GRAMMAR-CANONICAL: canonical text is inside the grammar.
  val i_grammar_canonical = TextPool.forall(t =>
    implies(canonical(t), grammar(t)))

  // I-READER-STANDALONE: the standalone reader accepts exactly canonical
  // text and refuses every other grammar-valid spelling. `007`, `00` and
  // `-0` are the named rows (the integer-text clause, the deviation ledger entry 4).
  val i_reader_standalone = TextPool.forall(t =>
    readerAccept(t, Standalone) == canonical(t))

  // I-READER-WIRE-FORM: the `loop` member and a state `#meta.index` follow
  // the standalone rules: the lexeme must match `[-][0-9]+` and carry
  // canonical text (the trace-structure clause).
  val i_reader_wire_form = TextPool.forall(t =>
    and {
      readerAccept(t, WireForm) == canonical(t),
      readerRefusal(t, WireForm) == readerRefusal(t, Standalone),
    })

  // I-READER-MEMBER: the reader checks the grammar only inside {s,e,c},
  // and preserves the member text verbatim (the deviation ledger entry 5).
  val i_reader_member = TextPool.forall(t =>
    readerAccept(t, ShapeMember) == grammar(t))

  // I-WRITER: the writer accepts exactly canonical text in every position.
  val i_writer = TextPool.forall(t =>
    and {
      writerAccept(t, Standalone) == canonical(t),
      writerAccept(t, ShapeMember) == canonical(t),
      writerAccept(t, WireForm) == canonical(t),
    })

  // I-WRITER-SUBSET: an accepted write is always an accepted read.
  val i_writer_subset = TextPool.forall(t =>
    implies(
      writerAccept(t, ShapeMember),
      readerAccept(t, ShapeMember)))

  // I-ASYMMETRY: an accepted read is not automatically writable. This is
  // ledger entry 5: an accepted trace with non-canonical member text has no
  // write. The pool supplies the producing texts, so the claim has a
  // witness.
  val i_asymmetry = TextPool.exists(t =>
    and { readerAccept(t, ShapeMember), not(writerAccept(t, ShapeMember)) })

  // I-NO-REWRITE: the writer emits the input text unchanged.
  val i_no_rewrite = TextPool.forall(t =>
    implies(writerAccept(t, ShapeMember), writerOutput(t, ShapeMember) == t))

  // I-CLASS-FREE: every integer-text refusal carries no class number, in
  // every position, on the reader and the writer. The pool supplies the
  // producing texts, so a pool that lost its refusing texts fails the
  // reachability half.
  val i_class_free = and {
    classOf(readerRefusal(text, Standalone)) == NoClass,
    TextPool.forall(t =>
      and {
        classOf(readerRefusal(t, Standalone)) == NoClass,
        classOf(readerRefusal(t, ShapeMember)) == NoClass,
        classOf(readerRefusal(t, WireForm)) == NoClass,
        classOf(writerRefusal(t, ShapeMember)) == NoClass,
        classOf(writerRefusal(t, WireForm)) == NoClass,
      }),
    TextPool.exists(t =>
      and {
        readerRefusal(t, Standalone) != RNone,
        classOf(readerRefusal(t, Standalone)) == NoClass,
      }),
    TextPool.exists(t =>
      and {
        readerRefusal(t, ShapeMember) != RNone,
        classOf(readerRefusal(t, ShapeMember)) == NoClass,
      }),
  }

  // I-GRAMMAR-SIGN: a plus sign leaves the grammar.
  val i_grammar_sign = TextPool.forall(t =>
    implies(t.hasPlus, not(grammar(t))))

  // I-GRAMMAR-JUNK: a non-digit in the run leaves the grammar.
  val i_grammar_junk = TextPool.forall(t =>
    implies(t.junk, not(grammar(t))))

  // I-NUMBER-FREE: no integer path uses a Janet number (the integer-text rule and the no-arithmetic rule). The model
  // has no number type on any text: the text descriptor's fields are all
  // signs, counts and flags, and the refusal decision reads only those. A
  // model that added a numeric value field and decided from it would still
  // satisfy the predicates, so the run cells pin the grammar decisions on
  // the texts whose doubles would round: `tLong` is 19 digits, past the
  // 53-bit band, and every decision over it is text-shaped.
  val i_number_free = TextPool.forall(t =>
    and {
      grammar(t) == and { not(t.hasPlus), not(t.junk), t.digits > 0 },
      canonical(t) == and {
        grammar(t),
        not(t.leadingZero),
        not(and { t.hasMinus, t.zeroDigit }),
      },
    })

  // Contract runs: each pins one documented cell.
  run r_zero = init.then(setText(tZero)).expect(readerAccept(text, Standalone))
  run r_leading_zero_standalone = init.then(setText(tLeadingZero)).expect(readerRefusal(text, Standalone) == RNonCanonical)
  run r_neg_zero_standalone = init.then(setText(tNegZero)).expect(readerRefusal(text, Standalone) == RNonCanonical)
  run r_plus_non_decimal = init.then(setText(tPlus)).expect(readerRefusal(text, Standalone) == RNonDecimal)
  run r_junk_non_decimal = init.then(setText(tJunk)).expect(readerRefusal(text, ShapeMember) == RNonDecimal)
  run r_chunk_leading_member_read = init.then(setText(tChunkLeading)).expect(readerAccept(text, ShapeMember))
  run r_chunk_leading_member_write = init.then(setText(tChunkLeading)).expect(writerRefusal(text, ShapeMember) == RNonCanonical)
  run r_chunk_padded_member_read = init.then(setText(tChunkPadded)).expect(readerAccept(text, ShapeMember))
  run r_neg_zero_member_write = init.then(setText(tNegZero)).expect(writerRefusal(text, ShapeMember) == RNonCanonical)
  run r_long_canonical = init.then(setText(tLong)).expect(and { canonical(text), readerAccept(text, Standalone), writerAccept(text, Standalone) })
  run r_wire_form_non_canonical = init.then(setText(tLeadingZero)).expect(readerRefusal(text, WireForm) == RNonCanonical)
  run r_wire_form_zero = init.then(setText(tZero)).expect(readerAccept(text, WireForm))
  run r_wire_form_neg_zero = init.then(setText(tNegZero)).expect(writerRefusal(text, WireForm) == RNonCanonical)
  run r_wire_form_bare_emission = init.then(setText(tOne)).expect(writerEmission(WireForm) == EBareInteger)
  run r_standalone_bigint_emission = init.then(setText(tOne)).expect(writerEmission(Standalone) == EBigintObject)
}
