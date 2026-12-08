# tests/interop.janet - the two-family interoperability test.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# The harness reads the 79 bound accepted corpus traces with the published
# Janet reader, writes them with the published Janet writer and checks the
# bytes with the published quint-checktrace. A second leg emits one malformed
# document per family read kind that a read path reaches and compares the
# refusal classes through the alignment table.
#
# The file opens with the Tier A conformance cell. The cell runs on every
# commit, before the gate, and fails until the declaration and the tree agree.
# The resolver reuses an installed checker at or above the version floor and
# builds the pinned 0.2.6 archive only on a miss.

(import jennystats/json)

(def ARCHIVE-URL
  "https://github.com/Mimosa-Grove/quint-checktrace/archive/refs/tags/v0.2.6.tar.gz")
(def ARCHIVE-DIGEST
  "305cb226b730917ced62a631a0cf63ea012f53ba6c8f376b9ca45921226c8316")
(def PINNED-COMMIT "e508a282b2a56d1743718ac6dd64aa07f5b0855b")
(def PINNED-VERSION "0.2.6")
(def FLOOR "0.2.5")
(def USAGE-LINE
  "USAGE: janet tests/interop.janet [<interop-root> <corpus-root> <ocaml-root>]")

(def write-contract-kinds
  [:non-canonical-integer-text :bare-number :map-shape :unserializable-shape
   :unencodable-type :cycle :max-depth :invalid-key :non-finite-number])
(def CHECKER-REPO "https://github.com/Mimosa-Grove/quint-checktrace")
(def OCAML-URL
  "https://github.com/Mimosa-Grove/itf-ocaml/archive/refs/tags/0.2.0.tar.gz")
(def OCAML-DIGEST
  "420da80353fd68a143464d905821c9fca2f08a65b441644b9d490aa1b36cda51")
(def OCAML-COMMIT "73455c330af50ac2d0799418c433136dba6ca4be")
(def FAMILY-DIGEST
  "12d611f7f0623ed9e438b6976886c12e4d6e5a16eb6d33fdf26daed6f6d7055e")
(def CORPUS-DIGEST
  "3db73d2297a0e78d1d5581655bc30b3cb07b4464633e0765d568eee0d340a9bc")

(def architecture
  {:components
   ["gate" "resolver" "checker-build" "pin-assertions" "corpus-extractor"
    "case-runner" "expected-outcome-comparator" "diagnostic-comparator"
    "alignment-table" "reporter"]
   :edges
   [[:gate :resolver]
    [:resolver :pin-assertions]
    [:resolver :checker-build]
    [:resolver :case-runner]
    [:checker-build :pin-assertions]
    [:checker-build :checker-subprocess]
    [:pin-assertions :corpus-extractor]
    [:corpus-extractor :case-runner]
    [:reader :case-runner]
    [:writer :case-runner]
    [:case-runner :checker-subprocess]
    [:checker-subprocess :expected-outcome-comparator]
    [:checker-subprocess :diagnostic-comparator]
    [:alignment-table :diagnostic-comparator]
    [:expected-outcome-comparator :reporter]
    [:diagnostic-comparator :reporter]]
   :refusals
   [:gate-absent :usage :root-missing :checker-offline :checker-below-floor
    :checker-version :checker-digest :janet-release :corpus-digest :family-pin
    :checker-unavailable :row-count :row-extract :row-read :row-write
    :checker-exit :checker-stage :class-token :class-outside-table
    :kind-outside-table :outcome-mismatch]
   :out-of-read-path
   [:entry :non-finite-number :number-out-of-range :invalid-argument
    :invalid-key :unencodable-type]})

(def renv (dofile "itf/reader.janet"))
(def wenv (dofile "itf/writer.janet"))

(defn- binding-value [env sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def read (binding-value renv 'read))
(def write (binding-value wenv 'write))
(def vocabulary (binding-value (dofile "itf/refusal.janet") 'vocabulary))
(def class-of
  (binding-value (dofile "itf/refusal.janet") 'class-of))

# The shell and filesystem helpers.

(defn- sh-quote [s]
  (when (string/find "\0" s) (errorf "a NUL byte in the argument %q" s))
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn- sh-run
  "The exit code and merged output of a shell command."
  [cmd]
  (def tmp (string "/tmp/itf-interop-sh-" (string (gensym)) "-"
                   (string (os/clock))))
  (def rc (try
            (os/execute ["/bin/sh" "-c"
                         (string cmd " > " (sh-quote tmp) " 2>&1")])
            ([_] 127)))
  (def got (os/stat tmp))
  (def out (if got (string (slurp tmp)) ""))
  (when got (try (os/rm tmp) ([_] nil)))
  [rc out])

(defn- file? [p]
  (def st (try (os/stat p) ([_] nil)))
  (and st (= :file (get st :mode))))

(defn- dir? [p]
  (def st (try (os/stat p) ([_] nil)))
  (and st (= :directory (get st :mode))))

(defn- mkdir-p [p]
  (sh-run (string "mkdir -p " (sh-quote p))))

(defn- sha256-of
  "The SHA-256 of a file, or nil when the tool cannot measure it."
  [p]
  (def [rc out] (sh-run (string "sha256sum " (sh-quote p))))
  (when (= rc 0)
    (def hex (first (string/split " " (string/trim out))))
    (if (and hex (= 64 (length hex))) hex nil)))

(defn- digits? [s]
  (and (not (empty? s))
       (all |(and (>= $ 48) (<= $ 57)) (string/bytes s))))

(defn- parse-version
  "The numeric parts of the version token in a banner, or nil."
  [text]
  (var found nil)
  (each tok (string/split " " (string/trim (or text "")))
    (when (nil? found)
      (def t (if (string/has-prefix? "v" tok)
               (string/slice tok 1)
               tok))
      (def parts (string/split "." t))
      (when (and (= 3 (length parts)) (all digits? parts))
        (set found (map scan-number parts)))))
  found)

(defn- version-string [parts]
  (string/join (map |(string (math/floor $)) parts) "."))

(defn- version>= [a b]
  (cond
    (nil? a) false
    (nil? b) true
    (not= (get a 0) (get b 0)) (> (get a 0) (get b 0))
    (not= (get a 1) (get b 1)) (> (get a 1) (get b 1))
    :else (>= (get a 2) (get b 2))))

(defn- fmt [x] (if (nil? x) "none" (string x)))

# The refusal surface: one line per id, a prefix and an exit code.

(defn- refusal-line
  "The line and exit code for a refusal id. The conformance cell calls this
   with synthetic details; the pipeline prints the line through refuse!."
  [id & args]
  (def a (fn [i] (fmt (get args i))))
  (case id
    :gate-absent [(string "INTEROP SKIP " (a 0) " is unset") 0]
    :usage [USAGE-LINE 2]
    :root-missing [(string "INTEROP FAIL " (a 0) " root-missing " (a 1)) 1]
    :checker-offline
    [(string "INTEROP ERROR checker-offline repo=" (a 0) " cause=" (a 1)) 1]
    :checker-below-floor
    [(string "INTEROP ERROR checker-below-floor found=" (a 0)
             " floor=" (a 1) " repo=unreachable") 1]
    :checker-version
    [(string "INTEROP ERROR checker-version found=" (a 0) " floor=" (a 1)) 1]
    :checker-digest
    [(string "INTEROP FAIL checker archive stated=" (a 0) " measured=" (a 1)) 1]
    :janet-release
    [(string "INTEROP FAIL janet release=" (a 0) " manifest=" (a 1)) 1]
    :corpus-digest
    [(string "INTEROP FAIL corpus digest stated=" (a 0) " measured=" (a 1)) 1]
    :family-pin
    [(string "INTEROP FAIL family digest stated=" (a 0) " measured=" (a 1)) 1]
    :checker-unavailable
    [(string "INTEROP FAIL checker-unavailable " (a 0)) 1]
    :row-count
    [(string "INTEROP FAIL row-count " (a 0) " expected=" (a 1)
             " got=" (a 2)) 1]
    :row-extract [(string "INTEROP FAIL row " (a 0) " row-extract " (a 1)) 1]
    :row-read
    [(string "INTEROP FAIL row " (a 0) " read-refused " (a 1)) 1]
    :row-write
    [(string "INTEROP FAIL row " (a 0) " write-refused " (a 1)) 1]
    :checker-exit
    [(string "INTEROP FAIL row " (a 0) " checker-exit " (a 1)) 1]
    :checker-stage
    [(string "INTEROP FAIL row " (a 0) " stage=" (a 1)) 1]
    :class-token
    [(string "INTEROP FAIL row " (a 0) " class-token-missing") 1]
    :class-outside-table
    [(string "INTEROP FAIL row " (a 0) " class=" (a 1) " table=" (a 2)) 1]
    :kind-outside-table
    [(string "INTEROP FAIL row " (a 0) " kind=" (a 1) " not-in-table") 1]
    :outcome-mismatch
    [(string "INTEROP FAIL row " (a 0) " outcome=" (a 1)
             " expected=" (a 2)) 1]
    (errorf "unknown refusal id %q" id)))

(defn- refuse! [id & args]
  (def [line code] (refusal-line ;(array/concat @[id] args)))
  (print line)
  (print (string "INTEROP RESULT: " (if (= code 0) "pass" "fail")))
  (print "INTEROP END-MARKER")
  (os/exit code))

# The alignment table: the 26 published read kinds, the Janet kind and the
# checker class. The two named findings carry the ruling of 2026-12-08.

(defn alignment-table
  "The 26 alignment rows: family kind, Janet kind, family class, checker class."
  []
  [{:family "json syntax" :janet :json-syntax :class 1 :checker 1
    :fixture "json-garbage"}
   {:family "invalid UTF-8" :janet :invalid-utf8 :class 14 :checker 14
    :fixture "utf8-invalid"}
   {:family "duplicate member" :janet :duplicate-member :class 2 :checker 2
    :fixture "duplicate-members"}
   {:family "trace shape" :janet :trace-shape :class 2 :checker 2
    :fixture "json-top-array"}
   {:family "state shape" :janet :state-shape :class 4 :checker 4
    :fixture "state-not-object"}
   {:family "vars name" :janet :vars-name :class 15 :checker 15
    :fixture "vars-empty"}
   {:family "state meta" :janet :state-meta :class 6 :checker 6
    :fixture "state-meta-not-object"}
   {:family "loop shape" :janet :loop-shape :class 7 :checker 7
    :constructed "loop-shape.itf.json" :spec "int.qnt"}
   {:family "params shape" :janet :params-shape :class 8 :checker 8
    :fixture "params-null"}
   {:family "params element" :janet :param-element :class 8 :checker 8
    :constructed "param-element.itf.json" :spec "int.qnt"}
   {:family "unknown # constructor" :janet :hash-shape :class 9 :checker 9
    :fixture "class9-unknown-hash"}
   {:family "more than one # key" :janet :hash-shape :class 9 :checker 9
    :fixture "class9-two-hash"}
   {:family "# constructor beside members" :janet :hash-shape :class 9
    :checker 9 :fixture "class9-record-hash"}
   {:family "record field starts with #" :janet :hash-shape :class 9
    :checker 9 :constructed "record-hash-field.itf.json" :spec "int.qnt"}
   {:family "ambiguous record shape" :janet :ambiguous-record-shape
    :class nil :checker 13 :finding :family-hole}
   {:family "bare JSON number" :janet :bare-number :class 10 :checker 10
    :fixture "class10-bare-number"}
   {:family "#set shape" :janet :set-shape :class 10 :checker 10
    :fixture "class10-set"}
   {:family "#tup shape" :janet :tuple-shape :class 10 :checker 10
    :fixture "class10-tup"}
   {:family "#map shape" :janet :map-shape :class 10 :checker 10
    :fixture "class10-map"}
   {:family "#unserializable value" :janet :unserializable-shape :class nil
    :checker 16 :constructed "unserializable-shape.itf.json"
    :spec "record.qnt"}
   {:family "null value" :janet :null-value :class nil :checker 13
    :constructed "null-value.itf.json" :spec "int.qnt"}
   {:family "non-decimal integer text" :janet :non-decimal-integer-text
    :class nil :checker 16 :constructed "non-decimal-integer-text.itf.json"
    :spec "record.qnt"}
   {:family "non-canonical integer text" :janet :non-canonical-integer-text
    :class nil :checker 12 :constructed "non-canonical-integer-text.itf.json"
    :spec "int.qnt"}
   {:family "integer shape" :janet :structural-shape :class nil :checker 12
    :constructed "structural-shape.itf.json" :spec "int.qnt"}
   {:family "max-depth" :janet :max-depth :class nil :checker 0
    :constructed "max-depth.itf.json" :spec "int.qnt"}
   {:family "cycle" :janet :cycle :class nil :checker nil
    :finding :unreachable}])

# The constructed B2 documents and the two specifications.

(defn- find-row [family]
  (var found nil)
  (each row (alignment-table)
    (when (= family (get row :family)) (set found row)))
  found)

(def INT-SPEC
  "module M {\n  var x: int\n  val nonNegative = x >= 0\n}\n")
(def RECORD-SPEC
  "module M {\n  var x: { tag: int, value: int }\n  val nonNegative = true\n}\n")

(def constructed-docs
  {"loop shape"
   "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"#bigint\":\"0\"}}],\"loop\":\"x\"}\n"
   "params element"
   "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"#bigint\":\"0\"}}],\"params\":[1]}\n"
   "record field starts with #"
   "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"a\":1,\"#foo\":2}}]}\n"
   "#unserializable value"
   (string "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"tag\":"
           "{\"#unserializable\":1},\"value\":{\"#bigint\":\"1\"}}}]}\n")
   "null value"
   "{\"vars\":[\"x\"],\"states\":[{\"x\":null}]}\n"
   "non-decimal integer text"
   (string "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"tag\":"
           "{\"#bigint\":\"0x10\"},\"value\":{\"#bigint\":\"1\"}}}]}\n")
   "non-canonical integer text"
   "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"#bigint\":\"007\"}}]}\n"
   "integer shape"
   (string "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"s\":\"x\","
           "\"e\":{\"#bigint\":\"0\"},\"c\":[]}}]}\n")})

(defn- deep-doc [depth]
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":"
          (string/join (seq [_ :range [0 depth]] "[") "")
          (string/join (seq [_ :range [0 depth]] "]") "")
          "}]}\n"))

(defn- setup-constructed
  "Write the constructed B2 documents and the two specifications."
  [root]
  (def dir (string root "/b2"))
  (mkdir-p dir)
  (spit (string dir "/int.qnt") INT-SPEC)
  (spit (string dir "/record.qnt") RECORD-SPEC)
  (each [family text] (pairs constructed-docs)
    (def row (find-row family))
    (spit (string dir "/" (get row :constructed)) text))
  (spit (string dir "/max-depth.itf.json") (deep-doc 1030)))

# The corpus helpers, shared with the corpus binding's conventions.

(defn- walk [dir acc]
  (each name (os/dir dir)
    (def p (string dir "/" name))
    (def sub (try (os/dir p) ([_] nil)))
    (if sub (walk p acc) (array/push acc p)))
  acc)

(defn- files-with [paths suffix]
  (filter |(string/has-suffix? suffix $) paths))

(defn- dir-of [p]
  (var i (- (length p) 1))
  (while (and (>= i 0) (not (= 47 (get (string/bytes p) i))))
    (set i (- i 1)))
  (if (>= i 0) (string/slice p 0 i) ""))

(defn- basename [p]
  (def parts (string/split "/" p))
  (get parts (- (length parts) 1)))

(defn- without-suffix [s suffix]
  (if (string/has-suffix? suffix s)
    (string/slice s 0 (- (length s) (length suffix)))
    s))

(defn- json-field [o key]
  (try (o key) ([_] nil)))

(defn- inv-args [expected]
  (def inv (or (json-field expected "invocation")
               (let [invs (json-field expected "invocations")]
                 (if (and invs (> (length invs) 0)) (get invs 0) nil))))
  (def args (if inv (json-field inv "args") nil))
  (or args @[]))

(defn- invocation-args [exp]
  (def args (inv-args exp))
  (if (>= (length args) 2) args @[]))

(defn- trace-path-for [expected-path expected]
  (def args (inv-args expected))
  (var trace nil)
  (each a args
    (when (and (nil? trace) (string/has-suffix? ".itf.json" a))
      (set trace a)))
  (unless trace (errorf "%s: no trace argument" expected-path))
  (string (dir-of expected-path) "/" trace))

(defn- expected-map [expected-paths]
  (def out @{})
  (each p expected-paths
    (def exp (json/decode (slurp p)))
    (put out (trace-path-for p exp) {:exp exp :path p}))
  out)

(defn- fixture-name [entry p]
  (def recorded (if entry (json-field (get entry :exp) "fixture") nil))
  (or recorded (without-suffix (basename p) ".itf.json")))

(defn- corpus-digest [root paths]
  (def prefix (string root "/"))
  (def lines
    (seq [p :in paths]
      (def rel (if (string/has-prefix? prefix p)
                 (string/slice p (length prefix))
                 p))
      (string/trim (get (sh-run (string "cd " (sh-quote root) " && sha256sum "
                                       (sh-quote rel))) 1))))
  (def payload (string (string/join (sort lines) "\n") "\n"))
  (def tmp (string "/tmp/itf-interop-digest-" (string (gensym)) "-"
                   (string (os/clock))))
  (spit tmp payload)
  (def hex (sha256-of tmp))
  (os/rm tmp)
  hex)

(def bound-refusals
  ["bigint-s-noncanonical" "class10-bare-number" "class10-bigint"
   "class10-map" "class10-set" "class10-tup" "class10-variant-tag"
   "class9-record-hash" "class9-two-hash" "class9-unknown-hash"
   "duplicate-members" "json-garbage" "json-trailing" "json-truncated"
   "json-top-array" "meta-top-number" "meta-top-string" "missing-variable"
   "ordinal-noninteger" "params-null" "params-number" "params-string"
   "state-meta-not-object" "state-not-object" "states-not-array"
   "utf8-invalid" "vars-all-empty" "vars-element" "vars-empty"
   "vars-empty-element" "vars-not-array"])

(def excluded-refusals
  ["bigint-chunk-range" "bigint-e-noncanonical" "bigint-empty-chunks"
   "bigint-group-count" "bigint-leading-zero-chunk" "bigint-negative-exponent"
   "bigint-negative-over-i64" "bigint-positive-over-i64"
   "bigint-s-negative-zero" "bigint-s-two-chunk" "bigint-sign"
   "bigint-too-wide" "bigint-trailing-zero-chunk" "bigint-width-mismatch"
   "bigint-width" "bigint-zero-chunk" "class13-int-for-record"
   "class13-list-element" "class13-variant-position" "collision-record"
   "collision-unit" "meta-source-absent-strict" "meta-source-mismatch-strict"
   "meta-source-number-strict" "loop-negative" "loop-out-of-range"
   "ordinal-duplicate" "ordinal-mismatch" "ordinal-partial"
   "params-nonempty" "states-empty" "unserializable"])

(defn- bound-accepted? [name]
  (and (nil? (index-of name bound-refusals))
       (nil? (index-of name excluded-refusals))
       (not= name "ignored-duplicates")))

(def b2-corpus
  {"json-garbage" "json syntax"
   "utf8-invalid" "invalid UTF-8"
   "duplicate-members" "duplicate member"
   "json-top-array" "trace shape"
   "state-not-object" "state shape"
   "vars-empty" "vars name"
   "state-meta-not-object" "state meta"
   "params-null" "params shape"
   "class9-unknown-hash" "unknown # constructor"
   "class9-two-hash" "more than one # key"
   "class9-record-hash" "# constructor beside members"
   "class10-bare-number" "bare JSON number"
   "class10-set" "#set shape"
   "class10-tup" "#tup shape"
   "class10-map" "#map shape"})

(defn- expected-exit-of [exp]
  (or (json-field exp "expected_exit")
      (let [report (json-field exp "expected_report")]
        (if report (json-field report "exit") nil))))

(defn- make-row [leg p exp name &opt cwd]
  (def args (invocation-args exp))
  (unless (>= (length args) 2) (refuse! :row-extract name "invocation"))
  {:leg leg
   :name name
   :path p
   :cwd (or cwd (dir-of p))
   :spec (get args 0)
   :flags (seq [i :range [2 (length args)]] (get args i))
   :expected-exit (expected-exit-of exp)})

# The public components.

(defn gate
  "Read the four gate variables and return the run configuration, or skip."
  [args]
  (cond
    (and (>= (length args) 1) (< (length args) 3)) (refuse! :usage)
    (>= (length args) 3) nil)
  (def env (os/environ))
  (def names ["ITF_INTEROP_ROOT" "ITF_CORPUS_ROOT" "ITF_OCAML_ROOT"
              "ITF_JANET_RELEASE"])
  (def values @[])
  (each [i name] (pairs names)
    (def v (or (get args i) (get env name)))
    (when (or (nil? v) (empty? v)) (refuse! :gate-absent name))
    (array/push values v))
  (def [root corpus ocaml release] values)
  (unless (dir? corpus) (refuse! :root-missing "ITF_CORPUS_ROOT" corpus))
  (unless (dir? ocaml) (refuse! :root-missing "ITF_OCAML_ROOT" ocaml))
  (mkdir-p root)
  (unless (dir? root) (refuse! :root-missing "ITF_INTEROP_ROOT" root))
  {:root root :corpus corpus :ocaml ocaml :release release})

(defn- installed-checkers []
  (def dirs (filter |(not (empty? $))
                    (string/split ":" (or (get (os/environ) "PATH") ""))))
  (def found @[])
  (each dir dirs
    (def p (string dir "/quint-checktrace"))
    (when (file? p)
      (def out (get (sh-run (string (sh-quote p) " --version")) 1))
      (def parts (parse-version out))
      (when parts (array/push found {:path p :version parts}))))
  found)

(defn- best-version [candidates]
  (var best nil)
  (each c candidates
    (when (or (nil? best)
              (version>= (get c :version) (get best :version)))
      (set best c)))
  best)

(defn- repo-reachable? []
  (def [rc] (sh-run (string "curl -fsS -I -L --max-time 20 -o /dev/null "
                            (sh-quote ARCHIVE-URL))))
  (= rc 0))

(defn checker-build
  "Fetch the pinned archive, verify the digest and build it under the run root."
  [config]
  (def root (get config :root))
  (def archive (string root "/qct-0.2.6.tar.gz"))
  (def src (string root "/quint-checktrace-0.2.6"))
  (def binary (string src "/_build/default/bin/main.exe"))
  (unless (file? archive)
    (mkdir-p root)
    (def [rc] (sh-run (string "curl -fSL --max-time 300 -o "
                              (sh-quote archive) " " (sh-quote ARCHIVE-URL))))
    (unless (= rc 0)
      (refuse! :checker-offline CHECKER-REPO "fetch-failed")))
  (def measured (sha256-of archive))
  (unless (= measured ARCHIVE-DIGEST)
    (refuse! :checker-digest ARCHIVE-DIGEST measured))
  (unless (file? binary)
    (def [erc] (sh-run (string "tar -xzf " (sh-quote archive) " -C "
                               (sh-quote root))))
    (unless (= erc 0) (refuse! :checker-unavailable "extract"))
    (def [brc] (sh-run (string "cd " (sh-quote src)
                               " && opam exec -- dune build")))
    (unless (= brc 0) (refuse! :checker-unavailable "build")))
  (unless (file? binary) (refuse! :checker-unavailable "binary"))
  (def out (get (sh-run (string (sh-quote binary) " --version")) 1))
  (def parts (parse-version out))
  (unless (and parts (version>= parts (parse-version FLOOR)))
    (refuse! :checker-version (if parts (version-string parts) "unknown") FLOOR))
  (printf "INTEROP BUILD archive=%s binary=%s" ARCHIVE-DIGEST binary)
  {:mode :pinned :path binary :version (version-string parts)
   :commit PINNED-COMMIT :archive ARCHIVE-DIGEST})

(defn resolver
  "Select the checker: an installed binary at or above the floor, else build."
  [config]
  (def installed (installed-checkers))
  (def floor (parse-version FLOOR))
  (def good (filter |(version>= (get $ :version) floor) installed))
  (if-let [best (best-version good)]
    {:mode :installed :path (get best :path)
     :version (version-string (get best :version))}
    (let [below (best-version installed)]
      (if (repo-reachable?)
        (checker-build config)
        (if below
          (refuse! :checker-below-floor
                   (version-string (get below :version)) FLOOR)
          (refuse! :checker-offline CHECKER-REPO "archive-unreachable"))))))

(defn- manifest-version []
  (var v nil)
  (each line (string/split "\n" (string (slurp "project.janet")))
    (when (and (nil? v) (string/find ":version" line))
      (def parts (string/split "\"" line))
      (when (>= (length parts) 3) (set v (get parts 1)))))
  v)

(defn- normalise-release [tag]
  (if (and tag (string/has-prefix? "v" tag)) (string/slice tag 1) tag))

(defn- pin-digest []
  (var d nil)
  (each line (string/split "\n" (string (slurp "family-pin.txt")))
    (when (and (nil? d) (string/has-prefix? "digest " line))
      (set d (string/trim (string/slice line 7)))))
  d)

(defn pin-assertions
  "Assert and print the three identities of B3 and the checker provenance."
  [config checker]
  (def manifest (manifest-version))
  (def release (normalise-release (get config :release)))
  (unless (= release manifest)
    (refuse! :janet-release (fmt release) (fmt manifest)))
  (def stated (pin-digest))
  (unless (= stated FAMILY-DIGEST)
    (refuse! :family-pin FAMILY-DIGEST (fmt stated)))
  (def [frc fout] (sh-run (string "janet scripts/family-pin-check.janet "
                                   (sh-quote (get config :ocaml)))))
  (unless (and (= frc 0) (string/find "FAMILY PIN MATCH" fout))
    (refuse! :family-pin FAMILY-DIGEST "re-derive-failed"))
  (def archive (string (get config :root) "/itf-ocaml-0.2.0.tar.gz"))
  (unless (file? archive)
    (def [rc] (sh-run (string "curl -fSL --max-time 300 -o "
                              (sh-quote archive) " " (sh-quote OCAML-URL))))
    (unless (= rc 0) (refuse! :checker-offline "itf-ocaml" "fetch-failed")))
  (def measured (sha256-of archive))
  (unless (= measured OCAML-DIGEST)
    (refuse! :family-pin OCAML-DIGEST measured))
  (printf "INTEROP PIN janet release=%s manifest=%s" release manifest)
  (printf "INTEROP PIN itf-ocaml version=0.2.0 commit=%s digest=%s"
          OCAML-COMMIT OCAML-DIGEST)
  (printf "INTEROP PIN family digest=%s" FAMILY-DIGEST)
  (if (= :installed (get checker :mode))
    (printf "INTEROP CHECKER mode=installed version=%s path=%s"
            (get checker :version) (get checker :path))
    (printf "INTEROP CHECKER mode=pinned version=%s commit=%s archive=%s"
            (get checker :version) (get checker :commit)
            (get checker :archive)))
  {:release release :manifest manifest :family FAMILY-DIGEST
   :ocaml OCAML-DIGEST})

(defn corpus-extractor
  "Read the corpus, assert its digest and select the B1 and B2 populations."
  [config]
  (def root (get config :corpus))
  (def fixtures (string root "/fixtures"))
  (def all (walk fixtures @[]))
  (def itf-paths (sort (files-with all ".itf.json")))
  (def expected (expected-map (sort (files-with all ".expected.json"))))
  (def digest (corpus-digest root itf-paths))
  (unless (= digest CORPUS-DIGEST)
    (refuse! :corpus-digest CORPUS-DIGEST (fmt digest)))
  (def b1 @[])
  (def b2 @{})
  (def by-content @{})
  (each [trace entry] (pairs expected)
    (put by-content (sha256-of trace) [(get entry :path) (get entry :exp)]))
  (each p itf-paths
    (def entry (get expected p))
    (def name (fixture-name entry p))
    (def exp (if entry (get entry :exp) nil))
    (def matched (get by-content (sha256-of p)))
    (def row-exp (or exp (if matched (get matched 1) nil)))
    (when (and (bound-accepted? name) (nil? row-exp))
      (refuse! :row-extract name "expected"))
    (when (bound-accepted? name)
      (def row (if exp
                 (make-row :b1 p exp name (dir-of (get entry :path)))
                 (make-row :b1 p row-exp name (dir-of (get matched 0)))))
      (when (nil? (get row :expected-exit))
        (refuse! :row-extract name "expected_exit"))
      (array/push b1 row))
    (when-let [family (get b2-corpus name)]
      (put b2 family (make-row :b2 p exp name (dir-of (get entry :path))))))
  (printf "INTEROP CORPUS digest=%s fixtures=%d" digest (length itf-paths))
  {:b1 b1 :b2 b2})

(defn- checker-command [checker row trace]
  (def args (array/concat @[(get row :spec) trace] (get row :flags)))
  (string "cd " (sh-quote (get row :cwd)) " && timeout 300 "
          (sh-quote (get checker :path)) " "
          (string/join (map sh-quote args) " ")))

(defn case-runner
  "Run one row: the Janet read and write on B1, then the checker subprocess."
  [checker row]
  (if (= :b1 (get row :leg))
    (do
      (def outcome (read (slurp (get row :path))))
      (unless (= :ok (get outcome :status))
        (refuse! :row-read (get row :name)
                 (fmt (get (get outcome :refusal) :kind))))
      (def written (try (write (get outcome :trace)) ([p] p)))
      (if (string? written)
        (do
          (def scratch (string "/tmp/itf-interop-" (string (gensym)) "-"
                               (string (os/clock)) ".itf.json"))
          (spit scratch written)
          (def [rc out] (sh-run (checker-command checker row scratch)))
          (try (os/rm scratch) ([_] nil))
          {:status :ran :rc rc :out out})
        {:status :write-refused
         :kind (if (struct? written)
                 (or (get written :kind)
                     (get (get written :refusal) :kind))
                 nil)}))
    (let [[rc out] (sh-run (checker-command checker row (get row :path)))]
      {:status :ran :rc rc :out out})))

(defn expected-outcome-comparator
  "Compare the checker exit with the row's recorded outcome."
  [row result]
  (def rc (get result :rc))
  (unless (not (nil? (index-of rc @[0 1 2])))
    (refuse! :checker-exit (get row :name) (string rc)))
  (unless (= rc (get row :expected-exit))
    (refuse! :outcome-mismatch (get row :name) (string rc)
             (string (get row :expected-exit))))
  rc)

(defn- decode-line [out]
  (var line nil)
  (each l (string/split "\n" out)
    (when (and (nil? line) (string/has-prefix? "decode" l)) (set line l)))
  line)

(defn- line-class [line]
  (when (string/has-prefix? "decode: class " line)
    (def rest (string/slice line 14))
    (scan-number (string/trim (first (string/split ":" rest))))))

(defn diagnostic-comparator
  "Compare the decode line and its class with the alignment row."
  [row result trow]
  (def line (decode-line (get result :out)))
  (unless line (refuse! :checker-stage (get row :name) "absent"))
  (unless (string/has-prefix? "decode" line)
    (refuse! :checker-stage (get row :name) (first (string/split ":" line))))
  (def got (line-class line))
  (def want (get trow :checker))
  (if (= want 0)
    (when (number? got)
      (refuse! :class-outside-table (get row :name) (string got) "0"))
    (do
      (unless (number? got) (refuse! :class-token (get row :name)))
      (unless (= got want)
        (refuse! :class-outside-table (get row :name) (string got)
                 (string want)))))
  got)

(defn- constructed-row [config trow]
  (def dir (string (get config :root) "/b2"))
  {:leg :b2 :name (get trow :family)
   :path (string dir "/" (get trow :constructed))
   :cwd dir :spec (get trow :spec)
   :flags @["--main=M" "--invariant=nonNegative"]
   :expected-exit 2 :family (get trow :family)})

(defn- known-red
  "The F-1 observation: the family model makes the shape a record; the Janet
   member accepts it and the checker refuses it as class 13."
  [config checker]
  (def dir (string (get config :root) "/b2"))
  (def doc-path (string dir "/known-red-ambiguous.itf.json"))
  (spit doc-path "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"tag\":true}}]}\n")
  (def outcome (read (slurp doc-path)))
  (unless (= :ok (get outcome :status))
    (errorf "known-red F-1 moved: the Janet reader now refuses the shape"))
  (def row {:leg :b2 :name "f-1" :path doc-path :cwd dir :spec "int.qnt"
            :flags @["--main=M" "--invariant=nonNegative"] :expected-exit 2})
  (def result (case-runner checker row))
  (def line (decode-line (get result :out)))
  (def class (if line (line-class line) nil))
  (unless (and (= (get result :rc) 2) (= class 13))
    (errorf "known-red F-1 moved: checker rc=%s class=%s"
            (fmt (get result :rc)) (fmt class)))
  (print "B2 KNOWN-RED f-1 ambiguous-record-shape janet=accepted checker=class-13"))

(defn reporter
  "Print the population counts and the verdict."
  [counts]
  (printf "INTEROP B1 rows=%d findings=%d" (get counts :b1)
          (get counts :b1-findings))
  (printf "INTEROP B2 rows=%d findings=%d known-red=%d"
          (get counts :b2) (get counts :findings) (get counts :known-red))
  (print "INTEROP RESULT: pass")
  (print "INTEROP END-MARKER")
  true)

# The registry, the wiring and the refusal triggers.

(def components
  {"gate" gate
   "resolver" resolver
   "checker-build" checker-build
   "pin-assertions" pin-assertions
   "corpus-extractor" corpus-extractor
   "case-runner" case-runner
   "expected-outcome-comparator" expected-outcome-comparator
   "diagnostic-comparator" diagnostic-comparator
   "alignment-table" alignment-table
   "reporter" reporter})

(def wiring
  @[[:gate :resolver]
    [:resolver :pin-assertions]
    [:resolver :checker-build]
    [:resolver :case-runner]
    [:checker-build :pin-assertions]
    [:checker-build :checker-subprocess]
    [:pin-assertions :corpus-extractor]
    [:corpus-extractor :case-runner]
    [:reader :case-runner]
    [:writer :case-runner]
    [:case-runner :checker-subprocess]
    [:checker-subprocess :expected-outcome-comparator]
    [:checker-subprocess :diagnostic-comparator]
    [:alignment-table :diagnostic-comparator]
    [:expected-outcome-comparator :reporter]
    [:diagnostic-comparator :reporter]])

(def refusal-meta
  {:gate-absent ["INTEROP SKIP" 0]
   :usage ["USAGE:" 2]
   :root-missing ["INTEROP FAIL" 1]
   :checker-offline ["INTEROP ERROR" 1]
   :checker-below-floor ["INTEROP ERROR" 1]
   :checker-version ["INTEROP ERROR" 1]
   :checker-digest ["INTEROP FAIL" 1]
   :janet-release ["INTEROP FAIL" 1]
   :corpus-digest ["INTEROP FAIL" 1]
   :family-pin ["INTEROP FAIL" 1]
   :checker-unavailable ["INTEROP FAIL" 1]
   :row-count ["INTEROP FAIL" 1]
   :row-extract ["INTEROP FAIL" 1]
   :row-read ["INTEROP FAIL" 1]
   :row-write ["INTEROP FAIL" 1]
   :checker-exit ["INTEROP FAIL" 1]
   :checker-stage ["INTEROP FAIL" 1]
   :class-token ["INTEROP FAIL" 1]
   :class-outside-table ["INTEROP FAIL" 1]
   :kind-outside-table ["INTEROP FAIL" 1]
   :outcome-mismatch ["INTEROP FAIL" 1]})

(def refusal-triggers
  {:gate-absent (fn [] (refusal-line :gate-absent "ITF_INTEROP_ROOT"))
   :usage (fn [] (refusal-line :usage))
   :root-missing (fn [] (refusal-line :root-missing "ITF_CORPUS_ROOT" "/x"))
   :checker-offline
   (fn [] (refusal-line :checker-offline "repo" "cause"))
   :checker-below-floor
   (fn [] (refusal-line :checker-below-floor "0.2.4" "0.2.5"))
   :checker-version
   (fn [] (refusal-line :checker-version "0.2.4" "0.2.5"))
   :checker-digest (fn [] (refusal-line :checker-digest "a" "b"))
   :janet-release (fn [] (refusal-line :janet-release "0.1.0" "0.2.0"))
   :corpus-digest (fn [] (refusal-line :corpus-digest "a" "b"))
   :family-pin (fn [] (refusal-line :family-pin "a" "b"))
   :checker-unavailable (fn [] (refusal-line :checker-unavailable "build"))
   :row-count (fn [] (refusal-line :row-count "x" 1 2))
   :row-extract (fn [] (refusal-line :row-extract "x" "field"))
   :row-read (fn [] (refusal-line :row-read "x" "kind"))
   :row-write (fn [] (refusal-line :row-write "x" "kind"))
   :checker-exit (fn [] (refusal-line :checker-exit "x" 3))
   :checker-stage (fn [] (refusal-line :checker-stage "x" "stage"))
   :class-token (fn [] (refusal-line :class-token "x"))
   :class-outside-table
   (fn [] (refusal-line :class-outside-table "x" 1 2))
   :kind-outside-table
   (fn [] (refusal-line :kind-outside-table "x" "kind"))
   :outcome-mismatch
   (fn [] (refusal-line :outcome-mismatch "x" 0 1))})

# The Tier A conformance cell.

(defn- fail-conformance [msg]
  (printf "INTEROP CONFORMANCE FAIL %s" msg)
  (os/exit 1))

(defn- sorted-set [xs]
  (sort (distinct (map string xs))))

(defn- edge-key [e] (string (get e 0) "/" (get e 1)))

(defn- source-path []
  (def a (get (dyn *args*) 0))
  (if (and a (string/has-suffix? ".janet" a)) a "tests/interop.janet"))

(defn- source-forms []
  (parse-all (slurp (source-path))))

(defn- walk-forms [f acc]
  (when (indexed? f)
    (when (and (>= (length f) 2) (= 'refuse! (get f 0))
               (keyword? (get f 1)))
      (put acc (string (get f 1)) true))
    (each x f (walk-forms x acc))))

(defn- emitted-refusals []
  (def acc @{})
  (each f (source-forms) (walk-forms f acc))
  acc)

(defn- public-defns []
  (def acc @[])
  (each f (source-forms)
    (when (and (indexed? f) (>= (length f) 2) (= 'defn (get f 0))
               (symbol? (get f 1)))
      (array/push acc (string (get f 1)))))
  acc)

(defn- check-components []
  (def declared (sorted-set (get architecture :components)))
  (def actual (sorted-set (public-defns)))
  (unless (deep= declared actual)
    (fail-conformance (string/format "components declared=%q source=%q"
                                     declared actual)))
  (each name (get architecture :components)
    (unless (function? (get components name))
      (fail-conformance (string "component missing or not a function: " name)))))

(defn- check-edges []
  (def declared (sorted-set (map edge-key (get architecture :edges))))
  (def actual (sorted-set (map edge-key wiring)))
  (unless (deep= declared actual)
    (fail-conformance (string/format "edges declared=%q actual=%q"
                                     declared actual)))
  (def nodes @{})
  (each [a b] wiring (put nodes a true) (put nodes b true))
  (unless (> (length nodes) 0) (fail-conformance "no wiring"))
  (var reporter-sink true)
  (each [a b] wiring (when (= a :reporter) (set reporter-sink false)))
  (unless reporter-sink (fail-conformance "the reporter is not a sink"))
  (def indeg @{})
  (each n (keys nodes) (put indeg n 0))
  (each [_ b] wiring (put indeg b (+ 1 (get indeg b))))
  (def ready @[])
  (each n (keys nodes) (when (= 0 (get indeg n)) (array/push ready n)))
  (var done 0)
  (while (> (length ready) 0)
    (def n (array/pop ready))
    (set done (+ done 1))
    (each [a b] wiring
      (when (= a n)
        (put indeg b (- (get indeg b) 1))
        (when (= 0 (get indeg b)) (array/push ready b)))))
  (unless (= done (length nodes))
    (fail-conformance "the declared graph has a cycle")))

(defn- check-refusals []
  (def declared (sorted-set (get architecture :refusals)))
  (def triggers (sorted-set (keys refusal-triggers)))
  (unless (deep= declared triggers)
    (fail-conformance (string/format "refusal triggers declared=%q have=%q"
                                     declared triggers)))
  (def emitted (keys (emitted-refusals)))
  (each id emitted
    (unless (not (nil? (index-of id declared)))
      (fail-conformance (string "emitted refusal not declared: " id))))
  (each id declared
    (def [prefix code] (get refusal-meta (keyword id)))
    (def [line exit] ((get refusal-triggers (keyword id))))
    (unless (and (string/has-prefix? prefix line) (= exit code))
      (fail-conformance (string "refusal trigger mismatch: " id " line=" line
                                " exit=" exit)))))

(defn- check-alignment []
  (def rows (alignment-table))
  (def voc (map string (vocabulary)))
  (unless (= 26 (length rows))
    (fail-conformance (string "alignment rows=" (length rows))))
  (def findings @[])
  (each row rows
    (def kind (string (get row :janet)))
    (unless (not (nil? (index-of kind voc)))
      (fail-conformance (string "alignment kind outside the vocabulary: " kind)))
    (unless (= (get row :class) (class-of (get row :janet)))
      (fail-conformance (string "alignment class mismatch: " kind)))
    (when-let [f (get row :finding)] (array/push findings (string f)))
    (when (and (nil? (get row :class)) (nil? (get row :finding))
               (not (not (nil? (index-of (get row :checker) @[12 13 16 0])))))
      (fail-conformance (string "consumer class outside the table: " kind))))
  (def oorp (map string (get architecture :out-of-read-path)))
  (def row-kinds (map |(string (get $ :janet)) rows))
  (each k oorp
    (unless (not (nil? (index-of k voc)))
      (fail-conformance (string "out-of-read-path kind outside the vocabulary: " k)))
    (when (not (nil? (index-of k row-kinds)))
      (fail-conformance (string "out-of-read-path kind in the 26-row table: " k))))
  (each k voc
    (unless (or (not (nil? (index-of k row-kinds)))
                (not (nil? (index-of k oorp))))
      (fail-conformance (string "vocabulary kind uncovered: " k))))
  (unless (deep= (sorted-set findings) @["family-hole" "unreachable"])
    (fail-conformance (string/format "findings=%q" findings))))

(defn- run-conformance []
  (check-components)
  (check-edges)
  (check-refusals)
  (check-alignment)
  (print "INTEROP CONFORMANCE: pass"))

# The entry point.

(defn- run-interop []
  (run-conformance)
  (def config (gate (slice (dyn *args*) 1)))
  (def checker (resolver config))
  (pin-assertions config checker)
  (setup-constructed (get config :root))
  (def corpus (corpus-extractor config))
  (def table (alignment-table))
  (unless (= 79 (length (get corpus :b1)))
    (refuse! :row-count "bound-accepted" 79 (length (get corpus :b1))))
  (var b1 0)
  (var b1-findings 0)
  (each row (get corpus :b1)
    (def result (case-runner checker row))
    (if (= :write-refused (get result :status))
      (do
        (def kind (get result :kind))
        (unless (not (nil? (index-of kind write-contract-kinds)))
          (refuse! :row-write (get row :name) (fmt kind)))
        (set b1-findings (+ b1-findings 1))
        (printf "B1 FINDING %s write-refused-by-contract kind=%s"
                (get row :name) (fmt kind)))
      (do
        (expected-outcome-comparator row result)
        (set b1 (+ b1 1))
        (printf "B1 ROW %d %s expected=%s" b1 (get row :name)
                (string (get row :expected-exit))))))
  (unless (= 79 (+ b1 b1-findings))
    (refuse! :row-count "bound-accepted-accounted" 79 (+ b1 b1-findings)))
  (var b2 0)
  (var findings 0)
  (each trow table
    (if-let [finding (get trow :finding)]
      (do
        (set findings (+ findings 1))
        (printf "B2 FINDING %s %s" (get trow :family) (string finding)))
      (do
        (def row (if (get trow :fixture)
                   (or (get (get corpus :b2) (get trow :family))
                       (errorf "no corpus row for %s" (get trow :family)))
                   (constructed-row config trow)))
        (def outcome (read (slurp (get row :path))))
        (unless (= :refused (get outcome :status))
          (refuse! :kind-outside-table (get row :name) "accepted"))
        (def actual (get (get outcome :refusal) :kind))
        (unless (= actual (get trow :janet))
          (refuse! :kind-outside-table (get row :name) (string actual)))
        (def result (case-runner checker row))
        (expected-outcome-comparator row result)
        (def class (diagnostic-comparator row result trow))
        (set b2 (+ b2 1))
        (printf "B2 ROW %s janet=%s class=%s" (get row :name)
                (string actual) (fmt class)))))
  (known-red config checker)
  (unless (= 24 b2) (refuse! :row-count "b2-emitted" 24 b2))
  (reporter {:b1 b1 :b1-findings b1-findings :b2 b2
             :findings findings :known-red 1}))

(run-interop)
