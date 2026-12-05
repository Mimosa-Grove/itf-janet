# tests/fixture-run.janet - the fixture-run instrument.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
# Runs from the repository root; run_tests.sh enters it.
#
# The instrument exercises the fixture set through the library. Every
# canonical fixture asserts its expected bytes, its expected first read, its
# expected re-read and the value-identity round trip (the semantic round-trip
# and the byte identity). Every
# matrix row asserts its verdict, kind, class and recorded location, and every
# refused read returns no artefact while every refused write returns no bytes
# (the refusal cells). The closing sweep asserts a trigger and a non-trigger row for every
# kind on each side and a refusal row for every kind in the closed
# vocabulary.

(def wenv (dofile "itf/writer.janet"))
(def renv (dofile "itf/reader.janet"))
(def venv (dofile "itf/value.janet"))
(def refenv (dofile "itf/refusal.janet"))
(def cen (dofile "test/fixtures/canonical.janet"))
(def men (dofile "test/fixtures/matrix.janet"))

(defn binding-value [env sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def write (binding-value wenv 'write))
(def write-value (binding-value wenv 'write-value))
(def read (binding-value renv 'read))
(def parse (binding-value renv 'parse))
(def decode-value (binding-value renv 'decode-value))
(def value? (binding-value venv 'value?))
(def vocabulary (binding-value refenv 'vocabulary))
(def canonical (binding-value cen 'canonical))
(def matrix (binding-value men 'matrix))

(var checks 0)
(def fixture-counts @{})
(def roundtrip-counts @{})
(def row-counts @{})

(defn bump [tbl k]
  (put tbl k (+ 1 (or (get tbl k) 0))))
(defn note [tbl k]
  (bump tbl k))
(defn check! [ok message]
  (unless ok (error message))
  (set checks (+ checks 1)))

# ---- the value comparison (the value-identity method) ---------------------
# A set and a map normalise their element order on the write, so the round
# trip compares the canonical order. The sort key is the writer's own bytes,
# which is the order rule the emission applies.

(defn canon [v]
  (if (struct? v)
    (case (get v :type)
      :list {:type :list :items (map canon (get v :items))}
      :tuple {:type :tuple :items (map canon (get v :items))}
      :set
      (do
        (def keyed (map (fn [x] @[(write-value (canon x)) (canon x)])
                        (get v :items)))
        (sort keyed (fn [a b] (< (compare (get a 0) (get b 0)) 0)))
        {:type :set :items (map (fn [pair] (get pair 1)) keyed)})
      :map
      (do
        (def entries
          (map (fn [entry] @[(canon (get entry 0)) (canon (get entry 1))])
               (get v :entries)))
        (def keyed
          (map (fn [entry]
                 @[(write-value {:type :list
                                 :items @[(get entry 0) (get entry 1)]})
                   entry])
               entries))
        (sort keyed (fn [a b] (< (compare (get a 0) (get b 0)) 0)))
        {:type :map :entries (map (fn [pair] (get pair 1)) keyed)})
      :record {:type :record
               :fields (map (fn [field] @[(get field 0) (canon (get field 1))])
                            (get v :fields))}
      :variant {:type :variant :tag (get v :tag)
                :value (canon (get v :value))}
      v)
    v))

(defn canon-value [v]
  (if (value? v) (canon v) v))

(defn canon-state [state]
  (def out @{})
  (each [k v] (pairs state)
    (put out k (if (= k :meta) v (canon-value v))))
  out)

(defn canon-trace [trace]
  (def pairs @[:vars (get trace :vars)
               :states (map canon-state (get trace :states))
               :extras (get trace :extras)])
  (each [k v] [[:loop (get trace :loop)]
               [:meta (get trace :meta)]
               [:params (get trace :params)]]
    (when (not (nil? v))
      (array/push pairs k)
      (array/push pairs v)))
  (struct ;pairs))

# ---- the canonical fixtures -----------------------------------------------

(defn read-surface [surface text]
  (if (= surface :trace)
    (read text)
    (let [parsed (parse text)]
      (if (= :ok (get parsed :status))
        (let [outcome (decode-value (get parsed :tree))]
          (if (= :ok (get outcome :status))
            {:status :ok :value (get outcome :value)}
            outcome))
        parsed))))

(defn surface-value [surface outcome]
  (if (= surface :trace) (get outcome :trace) (get outcome :value)))

(defn emit-surface [surface v]
  (if (= surface :trace) (write v) (write-value v)))

(defn check-canonical-bytes [id bytes]
  (each [bad what] [[" " "space"] ["\t" "tab"] ["\n" "newline"]
                    ["\\u" "unicode escape"]]
    (check! (nil? (string/find bad bytes))
            (string "fixture " id ": the bytes carry a " what))))

(defn run-fixture [fixture]
  (def id (get fixture :id))
  (def surface (get fixture :surface))
  (def family (get fixture :family))
  (def first (read-surface surface (get fixture :text)))
  (unless (= :ok (get first :status))
    (errorf "fixture %s: the reader refused its input: %q"
            id (get first :refusal)))
  (def first-value (surface-value surface first))
  (unless (deep= first-value (get fixture :value))
    (errorf "fixture %s: the first read value is not the expected one" id))
  (def bytes (emit-surface surface first-value))
  (unless (string? bytes)
    (errorf "fixture %s: the writer refused the value: %q" id bytes))
  (unless (= bytes (get fixture :bytes))
    (errorf "fixture %s: the bytes differ from the expected form\nexpected %s\nactual   %s"
            id (get fixture :bytes) bytes))
  (unless (= bytes (emit-surface surface first-value))
    (errorf "fixture %s: two emissions over one value differ" id))
  (check-canonical-bytes id bytes)
  (def canon-fn (if (= surface :trace) canon-trace canon))
  (def second (read-surface surface bytes))
  (unless (= :ok (get second :status))
    (errorf "fixture %s: the emitted bytes re-read as refused: %q"
            id (get second :refusal)))
  (def second-value (surface-value surface second))
  (unless (deep= (canon-fn second-value) (get fixture :reread))
    (errorf "fixture %s: the re-read value is not the expected one" id))
  (unless (deep= (canon-fn first-value) (canon-fn second-value))
    (errorf "fixture %s: the round trip is not value-identical" id))
  (note fixture-counts family)
  (note roundtrip-counts family))

# ---- the refusal matrix ---------------------------------------------------

(defn row-outcome [row]
  (case (get row :call)
    :read (read (get row :text))
    :read-arg (read (get row :arg))
    :parse (parse (get row :text))
    :write (write (get row :value))
    :write-value (write-value (get row :value))
    :construct
    (let [f (binding-value venv (symbol (string (get row :constructor))))]
      (try
        {:status :ok :value (apply f (get row :arg))}
        ([payload] {:status :refused :refusal payload})))))

(defn check-location [id r expect]
  (each [k v] (pairs expect)
    (case k
      :path-prefix
      (unless (and (string? (get r :path))
                   (string/has-prefix? v (get r :path)))
        (errorf "row %s: the path %q lacks the prefix %s"
                id (get r :path) v))
      (unless (= v (get r k))
        (errorf "row %s: %s expected %q got %q"
                id (string k) v (get r k))))))

(defn read-call? [call]
  (or (= call :read) (= call :read-arg) (= call :parse)))
(defn write-call? [call]
  (or (= call :write) (= call :write-value)))

(defn run-refused-row [row outcome]
  (def id (get row :id))
  (unless (= :refused (get outcome :status))
    (errorf "row %s: expected a refusal, got %q"
            id (get outcome :status)))
  (unless (= 2 (length outcome))
    (errorf "row %s: the refused outcome wrapper is not two keys" id))
  (when (write-call? (get row :call))
    (check! (not (string? outcome))
            (string "row " id ": a refused write carries bytes")))
  (when (read-call? (get row :call))
    (check! (nil? (get outcome :trace))
            (string "row " id ": a refused read carries a trace"))
    (check! (nil? (get outcome :value))
            (string "row " id ": a refused read carries a value")))
  (def r (get outcome :refusal))
  (check-location id r (get row :expect))
  (when (= :non-trigger (get row :role))
    (check! (not= (get row :for) (get r :kind))
            (string "row " id ": the non-trigger row reproduces its kind"))))

(defn run-accepted-row [row outcome]
  (def id (get row :id))
  (if (write-call? (get row :call))
    (check! (string? outcome)
            (string "row " id ": an accepted write carries no bytes"))
    (do
      (unless (= :ok (get outcome :status))
        (errorf "row %s: expected acceptance, got %q"
                id (get outcome :refusal)))
      (case (get row :call)
        :read (check! (not (nil? (get outcome :trace)))
                      (string "row " id ": an accepted read carries no trace"))
        :parse (check! (not (nil? (get outcome :tree)))
                       (string "row " id ": an accepted parse carries no tree"))
        :construct (check! (not (nil? (get outcome :value)))
                           (string "row "
                                   id ": an accepted construction is nil"))))))

(defn run-row [row]
  (def outcome (row-outcome row))
  (if (= :refuse (get row :verdict))
    (run-refused-row row outcome)
    (run-accepted-row row outcome))
  (note row-counts (string (get row :side) "-" (string (get row :role)))))

# ---- the sweep ------------------------------------------------------------

(defn unique-ids [rows what]
  (def seen @{})
  (each row rows
    (def id (get row :id))
    (when (get seen id)
      (errorf "duplicate %s id %s" what id))
    (put seen id true)))

(defn sweep [fixtures rows]
  (unique-ids fixtures "fixture")
  (unique-ids rows "row")
  (def refused-kinds @{})
  (each row rows
    (when (and (= :refuse (get row :verdict)) (get row :expect))
      (put refused-kinds (get (get row :expect) :kind) true)))
  (each kind (vocabulary)
    (unless (get refused-kinds kind)
      (errorf "the matrix carries no refusal row for %s" kind)))
  (each side [:reader :writer :constructor]
    (def triggers @{})
    (def nontriggers @{})
    (each row rows
      (when (= side (get row :side))
        (cond
          (= :trigger (get row :role))
          (put triggers (get row :for) true)
          (= :non-trigger (get row :role))
          (put nontriggers (get row :for) true))))
    (each kind (keys triggers)
      (unless (get nontriggers kind)
        (errorf "the %s kind %s has no non-trigger row" (string side) (string kind))))
    (each kind (keys nontriggers)
      (unless (get triggers kind)
        (errorf "the %s kind %s has no trigger row" (string side) (string kind)))))
  (each fixture fixtures
    (unless (get roundtrip-counts (get fixture :family))
      (errorf "fixture %s carries no round trip" (get fixture :id))))
  refused-kinds)

# ---- the run --------------------------------------------------------------

(each fixture canonical (run-fixture fixture))
(each row matrix (run-row row))
(def refused-kinds (sweep canonical matrix))

(defn count-line [tbl names]
  (string/join
    (map (fn [n] (string n "=" (or (get tbl n) 0))) names)
    " "))

(printf "FIXTURES total=%d %s"
        (length canonical)
        (count-line fixture-counts ["forms" "composites" "regions" "corpus"]))
(printf "ROUNDTRIPS total=%d %s"
        (length canonical)
        (count-line roundtrip-counts ["forms" "composites" "regions" "corpus"]))
(printf "ROWS total=%d %s"
        (length matrix)
        (count-line row-counts (sort (keys row-counts))))
(printf "KINDS vocabulary=%d refusal-rows=%d checks=%d"
        (length (vocabulary)) (length (pairs refused-kinds)) checks)
(printf "FIXTURE-RUN: PASS")
