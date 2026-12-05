# tests/corpus-bind.janet - the corpus-binding instrument.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# Runs the reader over the 143 .itf.json fixtures of the pinned
# quint-checktrace corpus and asserts each row's verdict against the
# recorded expected outcome. Bound refusals assert their kind, class and
# path token; bound accepted rows assert :status :ok; the excluded rows
# assert the library's own rule. The corpus digest is recomputed over the
# enumerated set. Usage, from the repository root:
#
#   janet tests/corpus-bind.janet <corpus-root>
#
# The corpus root is the quint-checktrace checkout at tag v0.2.0. The
# instrument reads the fixtures and edits nothing. The reader needs the
# substrate on the module path (JANET_PATH ends at the directory holding
# jennystats/json.janet).

(import jennystats/json)

(defn sh-quote
  "The string in single quotes for /bin/sh, with embedded quotes escaped."
  [s]
  (when (string/find "\0" s) (errorf "a NUL byte in the argument %q" s))
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn sh-capture
  "The trimmed standard output of a shell command, or an empty string when the
   command fails."
  [cmd]
  (def tmp (string "/tmp/itf-corpus-" (string (gensym)) "-" (string (os/clock))))
  (def rc (os/execute ["/bin/sh" "-c"
                       (string cmd " > " (sh-quote tmp) " 2>/dev/null")]))
  (def out (if (nil? (os/stat tmp)) "" (string/trim (slurp tmp))))
  (unless (nil? (os/stat tmp)) (os/rm tmp))
  (if (= rc 0) out ""))

(def user-args (slice (dyn *args*) 1))

(def CORPUS-DIGEST
  "3db73d2297a0e78d1d5581655bc30b3cb07b4464633e0765d568eee0d340a9bc")

(def renv (dofile "itf/reader.janet"))
(defn binding-value [env sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))
(def read (binding-value renv 'read))

# The corpus row table, with kind, class and path token per bound row.
# `vars-empty-element` carries the corpus token `vars`: the fixture places the
# empty name at index 1 and the recorded outcome names the `vars` array.
(def bound-table
  {"bigint-s-noncanonical" [:non-decimal-integer-text nil "states/0/x/s"]
   "class10-bare-number" [:bare-number 10 "states/0/count"]
   "class10-bigint" [:non-decimal-integer-text nil "states/0/count"]
   "class10-map" [:map-shape 10 "states/0/m"]
   "class10-set" [:set-shape 10 "states/0/s"]
   "class10-tup" [:tuple-shape 10 "states/0/t"]
   "class10-variant-tag" [:bare-number 10 "states/0/v/tag"]
   "class9-record-hash" [:hash-shape 9 "states/0/r"]
   "class9-two-hash" [:hash-shape 9 "states/0/count"]
   "class9-unknown-hash" [:hash-shape 9 "states/0/count"]
   "duplicate-members" [:duplicate-member 2 "states/0/count@1"]
   "json-garbage" [:json-syntax 1 "offset 0"]
   "json-trailing" [:json-syntax 1 "offset 76"]
   "json-truncated" [:json-syntax 1 "offset 28"]
   "json-top-array" [:trace-shape 2 "root"]
   "meta-top-number" [:trace-shape 2 "#meta"]
   "meta-top-string" [:trace-shape 2 "#meta"]
   "missing-variable" [:trace-shape 2 "states/0"]
   "ordinal-noninteger" [:state-meta 6 "states/0/#meta/index"]
   "params-null" [:params-shape 8 "params"]
   "params-number" [:params-shape 8 "params"]
   "params-string" [:params-shape 8 "params"]
   "state-meta-not-object" [:state-meta 6 "states/0/#meta"]
   "state-not-object" [:state-shape 4 "states/0"]
   "states-not-array" [:trace-shape 2 "states"]
   "utf8-invalid" [:invalid-utf8 14 "offset 56"]
   "vars-all-empty" [:vars-name 15 "vars"]
   "vars-element" [:trace-shape 2 "vars/1"]
   "vars-empty" [:vars-name 15 "vars"]
   "vars-empty-element" [:vars-name 15 "vars"]
   "vars-not-array" [:trace-shape 2 "vars"]})

# The reference-refused rows outside the bound population, by bucket.
(def excluded-table
  {"bigint-chunk-range" :consumer-owned
   "bigint-e-noncanonical" :consumer-owned
   "bigint-empty-chunks" :consumer-owned
   "bigint-group-count" :consumer-owned
   "bigint-leading-zero-chunk" :consumer-owned
   "bigint-negative-exponent" :consumer-owned
   "bigint-negative-over-i64" :consumer-owned
   "bigint-positive-over-i64" :consumer-owned
   "bigint-s-negative-zero" :consumer-owned
   "bigint-s-two-chunk" :consumer-owned
   "bigint-sign" :consumer-owned
   "bigint-too-wide" :consumer-owned
   "bigint-trailing-zero-chunk" :consumer-owned
   "bigint-width-mismatch" :consumer-owned
   "bigint-width" :consumer-owned
   "bigint-zero-chunk" :consumer-owned
   "class13-int-for-record" :out-of-scope
   "class13-list-element" :out-of-scope
   "class13-variant-position" :out-of-scope
   "collision-record" :out-of-scope
   "collision-unit" :out-of-scope
   "meta-source-absent-strict" :out-of-scope
   "meta-source-mismatch-strict" :out-of-scope
   "meta-source-number-strict" :out-of-scope
   "loop-negative" :checker-policy
   "loop-out-of-range" :checker-policy
   "ordinal-duplicate" :checker-policy
   "ordinal-mismatch" :checker-policy
   "ordinal-partial" :checker-policy
   "params-nonempty" :checker-policy
   "states-empty" :checker-policy
   "unserializable" :checker-policy})

(defn walk
  "Collect every file path under dir."
  [dir acc]
  (each name (os/dir dir)
    (def p (string dir "/" name))
    (def sub (try (os/dir p) ([_] nil)))
    (if sub (walk p acc) (array/push acc p)))
  acc)

(defn files-with
  "The paths ending in suffix."
  [paths suffix]
  (filter |(string/has-suffix? suffix $) paths))

(defn dir-of
  "The path without its last segment."
  [p]
  (var i (- (length p) 1))
  (while (and (>= i 0) (not (= 47 (get (string/bytes p) i)))) (set i (- i 1)))
  (if (>= i 0) (string/slice p 0 i) ""))

(defn basename
  "The last path segment."
  [p]
  (def split (string/split "/" p))
  (get split (- (length split) 1)))

(defn without-suffix
  "The string without a trailing suffix."
  [s suffix]
  (if (string/has-suffix? suffix s)
    (string/slice s 0 (- (length s) (length suffix)))
    s))

(defn corpus-token
  "The substrate path in the corpus token form: no leading slash, no @0
   occurrence markers. A later-occurrence marker such as @1 stays."
  [path]
  (def segs (filter |(not (empty? $)) (string/split "/" path)))
  (def norm
    (map (fn [s] (if (string/has-suffix? "@0" s)
                   (string/slice s 0 (- (length s) 2))
                   s))
         segs))
  (string/join norm "/"))

(defn digest-of-file
  "The SHA-256 of a file, measured from its bytes."
  [path]
  (def out (string/trim (sh-capture (string "sha256sum " (sh-quote path)))))
  (def hex (first (string/split " " out)))
  (unless (and (string? hex) (= 64 (length hex)))
    (errorf "sha256sum produced no digest for %s" path))
  hex)

(defn digest-of-text
  "The SHA-256 of a string, measured through a unique temporary file."
  [text]
  (def tmp (string "/tmp/itf-corpus-digest-" (string (gensym)) "-" (string (os/clock))))
  (spit tmp text)
  (def hex (digest-of-file tmp))
  (os/rm tmp)
  hex)

(defn digest-lines
  "The sha256sum output lines for paths, relative to root, in byte order."
  [root paths]
  (def prefix (string root "/"))
  (def lines
    (seq [p :in paths]
      (def rel (if (string/has-prefix? prefix p)
                 (string/slice p (length prefix))
                 p))
      (def out
        (sh-capture (string "cd " (sh-quote root) " && sha256sum " (sh-quote rel))))
      (string/trim out)))
  (sort lines))

(defn json-field
  "A decoded object's field through its callable-table reader, or nil."
  [o key]
  (try (o key) ([_] nil)))

(defn trace-path-for
  "The fixture path an expected outcome names in its invocation args."
  [expected-path expected]
  (def inv
    (or (json-field expected "invocation")
        (let [invs (json-field expected "invocations")]
          (if (and invs (> (length invs) 0)) (get invs 0) nil))))
  (def args (if inv (json-field inv "args") @[]))
  (var trace nil)
  (each a args
    (when (and (nil? trace) (string/has-suffix? ".itf.json" a))
      (set trace a)))
  (unless trace (errorf "%s: no trace argument" expected-path))
  (string (dir-of expected-path) "/" trace))

(defn expected-map
  "Map each fixture trace path to its decoded expected outcome."
  [expected-paths]
  (def out @{})
  (each p expected-paths
    (def expected (json/decode (slurp p)))
    (def trace (trace-path-for p expected))
    (put out trace expected))
  out)

(defn reference-refusal?
  "True when the expected outcome records a decode-stage refusal."
  [expected]
  (and (= "decode" (json-field expected "expected_stage"))
       (= 2 (json-field expected "expected_exit"))))

(defn displaced?
  "True when actual starts with the recorded path token. `root` names the
   empty path."
  [actual token]
  (if (= token "root")
    (= actual "")
    (string/has-prefix? token actual)))

(def corpus-root
  (or (get user-args 0)
      (get (os/environ) "ITF_CORPUS_ROOT")
      (error "usage: janet tests/corpus-bind.janet <corpus-root>")))

(def fixtures (string corpus-root "/fixtures"))
(def all-paths (walk fixtures @[]))
(def itf-paths (sort (files-with all-paths ".itf.json")))
(def expected-paths (sort (files-with all-paths ".expected.json")))
(def expected-by-trace (expected-map expected-paths))

(def counts @{:total 0 :bound-refusal 0 :bound-accepted 0
              :excluded-refusal 0 :accepted-outside 0
              :ref-refusal 0 :ref-accept 0})
(def exits @{0 0 1 0 2 0})
(def failures @[])
(defn bump [tbl k] (put tbl k (+ 1 (or (get tbl k) 0))))
(defn fail! [fixture message]
  (array/push failures (string fixture ": " message)))

(defn check-row [path]
  (def rel (string/slice path (length corpus-root)))
  (def expected (get expected-by-trace path))
  (def expected-name (if expected (string (json-field expected "fixture")) nil))
  (def trace-name (without-suffix (basename path) ".itf.json"))
  (def name (or expected-name trace-name))
  (def bound (get bound-table name))
  (def excluded (get excluded-table name))
  (def ref-refuse (if expected (reference-refusal? expected) false))
  (def reference (if expected (if ref-refuse :refuse :accept) :accept))
  (bump counts :total)
  (if expected
    (bump counts (if ref-refuse :ref-refusal :ref-accept)))
  (def population
    (cond
      bound :bound-refusal
      excluded :excluded-refusal
      (= name "ignored-duplicates") :accepted-outside
      :bound-accepted))
  (bump counts population)
  (if bound
    (unless ref-refuse (fail! name "the bound refusal row is not a reference refusal")))
  (if excluded
    (unless ref-refuse (fail! name "the excluded refusal row is not a reference refusal")))
  (if (= name "ignored-duplicates")
    (when ref-refuse (fail! name "the accepted-outside row is a reference refusal")))
  (if (= population :bound-accepted)
    (when ref-refuse (fail! name "a bound accepted row is a reference refusal")))
  (def outcome (try (read (slurp path)) ([p] p)))
  (def status (get outcome :status))
  (def refusal (get outcome :refusal))
  (def actual-kind (if refusal (get refusal :kind) nil))
  (def actual-class (if refusal (get refusal :class) nil))
  (def actual-path (if refusal (corpus-token (or (get refusal :path) "")) ""))
  (def actual-offset (if refusal (get refusal :offset) nil))
  (def actual-status (string status))
  (case population
    :bound-refusal
    (do
      (def [want-kind want-class token] bound)
      (unless (= :refused status)
        (fail! name (string "expected a refusal, got " actual-status)))
      (when (= :refused status)
        (unless (= want-kind actual-kind)
          (fail! name (string "kind expected " want-kind " got " actual-kind)))
        (unless (= want-class actual-class)
          (fail! name (string "class expected " want-class " got " actual-class)))
        (if (string/has-prefix? "offset " token)
          (do
            (def want-offset (scan-number (string/slice token 7)))
            (unless (= want-offset actual-offset)
              (fail! name (string "offset expected " want-offset " got " actual-offset))))
          (unless (displaced? actual-path token)
            (fail! name (string "path expected " token " got " actual-path))))))
    :excluded-refusal
    (unless (= :ok status)
      (fail! name (string "the library accepts this row; got " actual-status)))
    :accepted-outside
    (do
      (unless (= :refused status)
        (fail! name (string "expected a duplicate-member refusal, got " actual-status)))
      (when (= :refused status)
        (unless (= :duplicate-member actual-kind)
          (fail! name (string "kind expected :duplicate-member got " actual-kind)))
        (unless (= 2 actual-class)
          (fail! name (string "class expected 2 got " actual-class)))))
    :bound-accepted
    (unless (= :ok status)
      (fail! name (string "expected acceptance, got " actual-status))))
  (printf "ROW %s|reference=%s|population=%s|actual=%s|kind=%s|class=%s|path=%s"
          (string/replace-all "\n" "\\n" rel) reference population actual-status
          (if actual-kind (string actual-kind) "-")
          (if actual-class (string actual-class) "-")
          (if refusal (string (get refusal :path)) "-")))

# The exit triple counts the root expected outcomes.
(each p expected-paths
  (when (= (dir-of p) fixtures)
    (def expected (json/decode (slurp p)))
    (def report (json-field expected "expected_report"))
    (def exit (or (json-field expected "expected_exit")
                  (if report (json-field report "exit") nil)))
    (when (and (number? exit) (get exits exit))
      (put exits exit (+ 1 (get exits exit))))))

# The corpus digest.
(def digest-lines-list (digest-lines corpus-root itf-paths))
(def payload (string (string/join digest-lines-list "\n") "\n"))
(def derived-digest (digest-of-text payload))

(each p itf-paths (check-row p))

(def hand-count (length (filter |(string/has-prefix? (string fixtures "/hand-verified/") $) itf-paths)))
(def trace-count (length (filter |(string/has-prefix? (string fixtures "/traces/") $) itf-paths)))
(def root-expected-count (length (filter |(= (dir-of $) fixtures) expected-paths)))

(printf "COUNTS total=%d bound-accepted=%d bound-refusal=%d excluded-refusal=%d accepted-outside=%d"
        (get counts :total) (get counts :bound-accepted) (get counts :bound-refusal)
        (get counts :excluded-refusal) (get counts :accepted-outside))
(printf "REFERENCE ref-refusal=%d ref-accept=%d expected-files=%d root-expected=%d hand=%d traces=%d"
        (get counts :ref-refusal) (get counts :ref-accept)
        (length expected-paths) root-expected-count hand-count trace-count)
(printf "EXIT-TRIPLE e0=%d e1=%d e2=%d"
        (get exits 0) (get exits 1) (get exits 2))
(printf "DIGEST stated=%s derived=%s" CORPUS-DIGEST derived-digest)

(unless (= 143 (get counts :total))
  (fail! "counts" (string "total expected 143 got " (get counts :total))))
(unless (= 79 (get counts :bound-accepted))
  (fail! "counts" (string "bound accepted expected 79 got " (get counts :bound-accepted))))
(unless (= 31 (get counts :bound-refusal))
  (fail! "counts" (string "bound refusal expected 31 got " (get counts :bound-refusal))))
(unless (= 32 (get counts :excluded-refusal))
  (fail! "counts" (string "excluded refusal expected 32 got " (get counts :excluded-refusal))))
(unless (= 1 (get counts :accepted-outside))
  (fail! "counts" (string "accepted outside expected 1 got " (get counts :accepted-outside))))
(unless (= 63 (get counts :ref-refusal))
  (fail! "counts" (string "decode refusals expected 63 got " (get counts :ref-refusal))))
(unless (= 125 root-expected-count)
  (fail! "counts" (string "the root expected-outcome set expected 125 got " root-expected-count)))
(unless (= 8 hand-count)
  (fail! "counts" (string "hand-verified fixtures expected 8 got " hand-count)))
(unless (= 10 trace-count)
  (fail! "counts" (string "producer traces expected 10 got " trace-count)))
(unless (= [41 10 74] [(get exits 0) (get exits 1) (get exits 2)])
  (fail! "counts" (string "exit triple expected 41/10/74 got "
                          (get exits 0) "/" (get exits 1) "/" (get exits 2))))
(unless (= CORPUS-DIGEST derived-digest)
  (fail! "digest" (string "stated " CORPUS-DIGEST " derived " derived-digest)))

(if (empty? failures)
  (print "CORPUS RESULT: pass")
  (do
    (each f failures (printf "MISMATCH %s" f))
    (print "CORPUS RESULT: fail")
    (os/exit 1)))
(print "CORPUS END-MARKER")
