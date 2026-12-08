# itf-janet

Part of the Mimosa Grove family of trace tools.

itf-janet reads and writes ITF traces in Janet.

An ITF trace is a JSON file that records a program's state at each step of a
run. ADR-015 of the Apalache project defines the Informal Trace Format,
or ITF; the record [ADR-015][adr] states the format's rules. A trace
holds the declared variable names, one state per step
and a small amount of metadata.

The library reads a trace into a Janet value. It writes a Janet value back as
canonical trace bytes. It reports every rejection as a named refusal. A refusal
carries a JSON path and a byte offset where the input supplies one. The library
never repairs an input.

[adr]: https://apalache-mc.org/docs/adr/015adr-trace.html

## Why the library exists

This library is the recording half of a checking chain.

1. A Janet program records its state at each step and writes an ITF trace.
2. A checker compares each recorded step with a specification. The checker is
   [quint-checktrace][checktrace].
3. The specification uses [Quint][quint], an executable specification language.
4. [qocq][qocq] turns the specification into Rocq code. The [Rocq][rocq] kernel
   checks that code.
5. The kernel-checked specification provides a verdict the user can audit. An
   accepted trace follows the specification at every step. A refused trace
   names the rule it breaks.

[checktrace]: https://github.com/Mimosa-Grove/quint-checktrace
[quint]: https://quint.sh
[qocq]: https://github.com/Mimosa-Grove/qocq
[rocq]: https://rocq-prover.org

## Quick start

You need Janet 1.42.1 or later. The suite needs `curl` and `tar` to fetch its
one dependency.

```sh
git clone https://github.com/Mimosa-Grove/itf-janet
cd itf-janet
./run_tests.sh
```

The suite prints `RESULT: pass`. It fetches the pinned JSON substrate into
`_build/deps` and verifies its SHA-256 digest over the module's bytes.

Read a trace and write it back:

```sh
cat > /tmp/read-trace.janet <<'EOF'
(import itf/reader :as reader)
(import itf/writer :as writer)

(def input "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"#bigint\":\"7\"}}]}")
(def outcome (reader/read input))
(if (= :ok (get outcome :status))
  (do
    (def written (writer/write (get outcome :trace)))
    (if (string? written)
      (print written)
      (printf "refused: %v\n" written)))
  (printf "refused: %v\n" outcome))
EOF
JANET_PATH="$PWD/_build/deps:$PWD" janet /tmp/read-trace.janet
```

The program prints:

```
{"states":[{"x":{"#bigint":"7"}}],"vars":["x"]}
```

## Install

The library is one module directory `itf/` and one declared dependency,
[janet-json][json] 0.2.0. Four ways to load it:

- **Run from a clone.** The quick start sets `JANET_PATH` to the clone root and
  the fetched dependency, so nothing is installed.
- **Copy the directory.** Place `itf/` in a directory on `JANET_PATH`, beside
  the dependency's `jennystats/` directory. `(import itf/reader)` then
  resolves.
- **Import by path.** The absolute form needs the `.janet` extension:
  `(import "/path/to/itf-janet/itf/reader.janet")`. The dependency must still
  resolve on the module path.
- **Install the native bundle.** Install [janet-json][json] with
  `janet-pm install https://github.com/jennystats/janet-json`. Then run
  `janet-pm install` from the clone. The bundle declares its dependency in
  `bundle/info.jdn`. `janet-pm test` runs the suite through the bundle's
  `check` hook.

The manifest `project.janet` declares the module directory and the dependency
for a package manager that reads jpm manifests. The native bundle lives in
`bundle/`, so the package installs with nothing but Janet.

## Reading a trace

`reader/read` takes JSON bytes or a parsed tree. It returns a table whose
`:status` is `:ok`, `:stopped` or `:refused`.

- `:ok` returns the trace value under `:trace`.
- `:stopped` returns the stopped node under `:visit`. The visit carries the node
  count, the JSON path and the byte offset.
- `:refused` returns the refusal under `:refusal`.

The module also exposes three lower entry points. `reader/parse` stops after the
parse stage and returns the substrate tree. `reader/decode-trace` checks a
parsed trace tree. `reader/decode-value` decodes one parsed node at an
expression position.

The budget callback is optional. The reader calls it once per value node in
document order, root first. It does not call the callback for object member
names. A return of `:continue` continues the read. Any other return stops the
read. A stop wins over any refusal that waits later. This is the escape hatch
for a caller that wants a deadline or a node cap.

## Writing a trace

`writer/write` takes a trace value and returns canonical bytes.
`writer/write-value` takes one value at an expression position.

The writer emits no insignificant whitespace. It keeps record fields in source
order and writes `tag` before `value`. It sorts set elements and map entries by
rendered form. It also sorts the trace object's members and each state object's
members by rendered form. A trace's member order is canonical and not its
source order. It uses minimal escapes and raw UTF-8. It writes every
value-position integer as `#bigint` with canonical decimal text. The `loop`
member and a state `#meta.index` stay bare JSON integers, as the format
requires.

A value outside the contract refuses. The writer never repairs a value. A
refused write produces no bytes.

## The eleven value forms

Each tagged value is an immutable Janet struct with a `:type` tag and its
payload. Booleans and strings use the native Janet forms. Lists, tuples and sets
hold arrays. Maps and records hold arrays of pairs.

| ITF form | Janet value |
|---|---|
| boolean | `true` or `false` |
| string | the string |
| `#bigint` | `{:type :bigint :text "123"}` |
| list | `{:type :list :items @[...]}` |
| `#tup` | `{:type :tuple :items @[...]}` |
| `#set` | `{:type :set :items @[...]}` |
| `#map` | `{:type :map :entries @[[key value] ...]}` |
| record | `{:type :record :fields @[[name value] ...]}` |
| variant | `{:type :variant :tag "T" :value v}` |
| unit | `{:type :unit}` |
| `#unserializable` | `{:type :unserializable :text "..."}` |

The `itf/value` module provides a validated constructor for each form. A
constructor refuses an argument outside its contract.

## Refusals

A refusal is a struct with these fields.

| field | meaning |
|---|---|
| `:kind` | the kind, from a closed set of 29 |
| `:path` | the JSON path of the offending node, or nil |
| `:offset` | the byte offset of the offending node, or nil |
| `:offset-first` | the first key offset of a duplicate member, or nil |
| `:text` | the offending text or name where one applies, or nil |
| `:class` | the format class number where the format assigns one, or nil |

The complete kind set follows. A number in parentheses is the class. A kind
without a number has no class. The consumer assigns the class at its own
position.

- Entry and substrate kinds. `:entry`, `:json-syntax` (1), `:invalid-utf8`
  (14), `:non-finite-number`, `:cycle`, `:number-out-of-range`,
  `:invalid-argument`, `:invalid-key`, `:duplicate-member` (2), `:max-depth`,
  `:unencodable-type`.
- Trace shape kinds. `:trace-shape` (2), `:vars-name` (15), `:state-shape`
  (4), `:state-meta` (6), `:loop-shape` (7), `:params-shape` (8),
  `:param-element` (8).
- Value form kinds. `:null-value`, `:bare-number` (10), `:hash-shape` (9),
  `:set-shape` (10), `:tuple-shape` (10), `:map-shape` (10),
  `:unserializable-shape`.
- Integer text kinds. `:non-decimal-integer-text`,
  `:non-canonical-integer-text`.
- Structural kinds. `:structural-shape`, `:ambiguous-record-shape`.

A read or a write returns its refusal as an outcome. A refusal is a returned
value, not a raised exception.

## Precision boundary

The v0.1.0 reader is strict. It refuses every shape that ADR-015 forbids and
every shape it cannot classify. It accepts only the nine deviations in the
ledger below. The ledger is closed. An entry outside it is not a deviation for
this library.

The reader accepts at most 1,024 nested containers. The writer applies the same
bound to the tree it emits. A value that repeats a container refuses `:cycle`.
The reader has no default deadline. The budget callback provides caller control.

## Deviation ledger

1. **The unit form round-trips.** ADR-015 admits a one-key object as a record.
   The library reads `{"tag":"UNIT"}` as the unit form and writes it back, as
   the existing ITF consumers do. Evidence: the reader cell `form unit`, the
   writer cell `unit form` and the fixture `form-unit`.

2. **The library refuses a duplicate object member name at every decoded
   depth.** ADR-015 is silent on duplicates. JSON text with a duplicate name is
   still JSON, and a value cannot hold both members. The value stage refuses
   the input. Evidence: the cells `overlap duplicate plus record`, `overlap
   duplicate plus hash-shape`, `overlap duplicate plus variant` and `overlap
   duplicate plus shape` plus the corpus row `ignored-duplicates`.

3. **The library refuses an empty `vars` array and an empty name inside
   `vars`.** ADR-015 requires an array of strings and requires neither the
   array nor a name to be non-empty. A trace with no variable name cannot
   carry a state. Evidence: the cells `vars-name empty array` and `vars-name
   empty element`.

4. **The library refuses a standalone `#bigint` with non-canonical text.** The
   spellings are a leading zero (`007`, `00`) and `-0`. ADR-015's grammar
   `[-][0-9]+` admits them. The library refuses them on a standalone value.
   Evidence: the cells `text standalone leading zero` and `text standalone
   negative zero`.

5. **The library accepts non-canonical decimal text inside the `{s,e,c}`
   shape and preserves it on read. It refuses that text on write.** ADR-015's
   grammar admits every such spelling and its record rule permits the object.
   The refusal is therefore a write-direction deviation. The writer refuses
   rather than repairs, so an emitted trace always carries canonical text. An
   accepted trace that carries such text is not writable. Evidence: the cells
   `shape non-canonical member accepted`, `shape non-canonical text is
   preserved`, `gate non-canonical integer text` and `gate non-canonical in a
   record`.

6. **The library refuses a structurally malformed exact three-key `{s,e,c}`
   object at every expression position.** Structural malformation means shape
   only. `s` or `e` is not a `#bigint` object, or `c` is not an array of
   `#bigint` objects. ADR-015 permits the object as a record. Evidence: the
   cells `shape wrong member type`, `shape c not an array`, `shape valid` and
   `shape extra key is a record`.

7. **The library refuses a state `#meta.index` that is not an integer.**
   ADR-015 says a state's `#meta` may be an arbitrary object, so a non-integer
   index is ADR-legal content. The index is an ordinal in every producer the
   library serves. Evidence: the cell `state-meta index not integer`.

8. **The library refuses a `#bigint` member whose value is not a JSON string
   as non-decimal integer text.** The object is structurally well formed. The
   refusal follows the text rule. Evidence: the cell `shape rule bigint value
   not string`.

9. **The library refuses a `#unserializable` member whose value is not a JSON
   string as an `#unserializable` shape refusal.** The object is structurally
   well formed. The refusal follows the form rule. Evidence: the cell `shape
   rule unserializable value not string`.

## Benchmarks

The bench records the decode cost per node and the budget-callback cost per
node. Each run is a one-run observation on one machine.

- Machine: Intel Core Processor (Haswell, no TSX, IBRS), 4 cores,
  12,255,084 kB of memory, Linux.
- Janet version: 1.43.0.
- Command: `./run_tests.sh` then `JANET_PATH="$PWD/_build/deps" janet
  bench/bench-decode.janet 2000 5 20000`.
- Run count: five bench runs, each reading each input five times. The first run
  after a fresh clone is cold and is discarded. The band is the spread of the
  four remaining runs, taken on a confirmed idle window.

On the golden tree the decode cost is 30,738.73 to 36,056.05 ns per node. The
golden tree holds 70,014 nodes. On the composite the decode cost is 18,589.77
to 19,653.38 ns per node, over 140,007 nodes. The budget-callback cost on the
golden tree is 1,179.86 ns per node at the minimum of the recorded runs. It is
a difference of two timed reads and its sign changes with the machine window,
so no band is claimed on either input. Full figures are in
[docs/benchmarks.md](docs/benchmarks.md).

## Specifications

The library's contract lives in seven Quint modules under `specs/`. Each module
passes `quint verify` and the [`quint-audit`][quint-audit] lint. The package ships the pinned
set, and `scripts/spec-gate.sh` runs the gate. The CI workflows on GitHub,
GitLab and Tangled run it too.

## Dependency

The library declares one dependency, [janet-json][json] **0.2.0 or
later**. Older modules lack the surface the adapter reads, and the
library refuses them at import with a named error.
`deps-pin.txt` records the commit and the SHA-256 digest of the module's bytes. The suite
fetches the pinned module and verifies the digest.

[json]: https://github.com/jennystats/janet-json
[quint-audit]: https://github.com/Mimosa-Grove/quint-audit

## Tests

```sh
./run_tests.sh
```

The suite fetches the pinned substrate, verifies its SHA-256, runs one cell
file per unit and the fixture run, and prints `RESULT: pass`. With
`ITF_CORPUS_ROOT` set to a quint-checktrace checkout at the pinned commit, it
also runs the corpus binding, which asserts every fixture row and the corpus
digest:

```sh
ITF_CORPUS_ROOT=/path/to/quint-checktrace ./run_tests.sh
```

The specification gate is separate. `scripts/spec-gate.sh` runs the
`quint-audit` lint and a bounded `quint verify` over the shipped set.
`scripts/pin-check.janet` re-derives the specification-set digest and the
substrate digest; run it after the suite with
`JANET_PATH="$PWD/_build/deps" janet scripts/pin-check.janet`.

`family-pin.txt` records the family contract binding: the itf-ocaml
specification set at the `0.2.0` tag, with its spec-set digest.
With `ITF_OCAML_ROOT` set to an itf-ocaml checkout at the pinned commit, the
suite also runs the family drift check, which re-derives that digest and
refuses a mismatch:

```sh
ITF_OCAML_ROOT=/path/to/itf-ocaml ./run_tests.sh
```

`scripts/family-pin-check.janet` runs the same check standalone.

The interop run proves the two published members interoperate. The four gate
variables opt in: `ITF_INTEROP_ROOT`, `ITF_CORPUS_ROOT`, `ITF_OCAML_ROOT`
and `ITF_JANET_RELEASE`. The suite then reads the 79 bound accepted corpus
rows with the Janet reader. It writes each row with the Janet writer and
checks the bytes with a resolved quint-checktrace. The resolver reuses an
installed binary at or above version 0.2.5 and builds the pinned 0.2.6
archive only on a miss. The run also emits one malformed document per
reachable family read kind and compares the refusal classes through a
26-row alignment table. Two rows are named findings. The ambiguous record
shape is a known divergence. The cycle kind is not reachable from a
serialised trace. One corpus row is write-refused by contract, because the
writer refuses non-canonical integer text, and the run reports that row as
a named finding. An unset gate prints a skip line and keeps `RESULT: pass`.

```sh
ITF_INTEROP_ROOT=/path/to/run-root ITF_CORPUS_ROOT=/path/to/quint-checktrace \
  ITF_OCAML_ROOT=/path/to/itf-ocaml ITF_JANET_RELEASE=0.2.0 ./run_tests.sh
```

## Terms

- ADR-015: the Apalache architecture-decision record that states the
  Informal Trace Format, the format this library reads and writes.
- SHA-256: the hash algorithm whose digest pins the dependency's
  bytes in `deps-pin.txt`.

## Licence

AGPL-3.0-or-later. The full licence text is in [LICENSE](LICENSE).

## AI assistance

The code in this repository was written with the assistance of a large language model and reviewed by its maintainer.
