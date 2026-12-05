# tests/smoke-writer.janet - the writer cell set for itf/writer.
# Licence: AGPL-3.0-or-later (see LICENSE).
# Runs from the repository root; run_tests.sh enters it.
# One accept cell per form and one refuse cell per gate kind (the form cells), the
# canonical-order cells, the byte-stability cells, the extras-flattening and
# nil-member cells, and the round-trip cells on the smoke fixtures (the
# semantic round-trip and the byte identity). The class sweep at the end
# asserts that every gate kind the writer
# owns has a trigger cell.
(def wenv (dofile "itf/writer.janet"))
(def renv (dofile "itf/reader.janet"))

(defn binding-value [env sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def write (binding-value wenv 'write))
(def write-value (binding-value wenv 'write-value))
(def read (binding-value renv 'read))
(def parse (binding-value renv 'parse))
(def decode-value (binding-value renv 'decode-value))

# The cross-process byte-stability fixture. A child run prints this value's
# bytes and exits before any cell output, so the parent can compare a fresh
# process against its own emission.
(def stability-value
  {:type :map
   :entries @[@[{:type :bigint :text "2"} {:type :set :items @["b" "a" "c"]}]
              @[false {:type :record :fields @[["z" true] ["y" false]]}]]})

(def cli-args (dyn *args*))
(when (and (= 2 (length cli-args)) (= "--bytes" (get cli-args 1)))
  (print (write-value stability-value))
  (os/exit 0))

(def exported '[write write-value])
(defn exported? [sym] (not (nil? (get wenv sym))))
(assert (all exported? exported)
  "itf/writer does not export both entry points")
(printf "ok itf/writer exports=%d" (length exported))

(var cells 0)
(defn cell [name pass?]
  (unless pass? (errorf "cell failed: %s" name))
  (set cells (+ cells 1))
  (printf "ok %s" name))

(defn refused? [o]
  (and (or (table? o) (struct? o)) (= :refused (get o :status))))
(defn refusal-of [o] (get o :refusal))
(defn refused-at [o kind class path]
  (def r (refusal-of o))
  (and (refused? o)
       (= kind (get r :kind))
       (= class (get r :class))
       (= path (get r :path))
       (nil? (get r :offset))))

(defn big [text] {:type :bigint :text text})

# ---- the accept cells: one write cell per form (the form cells) ---------

(cell "bool form" (= "true" (write-value true)))
(cell "string form" (= "\"a\\\"b\"" (write-value "a\"b")))
(cell "string control escape" (= "\"\\u0001\"" (write-value (string/from-bytes 1))))
(cell "string utf8 raw" (= "\"héllo\"" (write-value "héllo")))
(cell "bigint form" (= "{\"#bigint\":\"-12\"}" (write-value (big "-12"))))
(cell "list form" (= "[true,\"x\"]" (write-value {:type :list :items @[true "x"]})))
(cell "tuple form" (= "{\"#tup\":[true]}" (write-value {:type :tuple :items @[true]})))
(cell "set form" (= "{\"#set\":[\"a\",\"b\"]}"
                    (write-value {:type :set :items @["b" "a"]})))
(cell "map form"
  (= "{\"#map\":[[\"a\",{\"#bigint\":\"1\"}],[\"b\",{\"#bigint\":\"2\"}]]}"
     (write-value {:type :map
                   :entries @[@["b" (big "2")] @["a" (big "1")]]})))
(cell "record form"
  (= "{\"b\":true,\"a\":\"x\"}"
     (write-value {:type :record :fields @[["b" true] ["a" "x"]]})))
(cell "variant form"
  (= "{\"tag\":\"T\",\"value\":true}"
     (write-value {:type :variant :tag "T" :value true})))
(cell "unit form" (= "{\"tag\":\"UNIT\"}" (write-value {:type :unit})))
(cell "unserializable form"
  (= "{\"#unserializable\":\"NaN\"}"
     (write-value {:type :unserializable :text "NaN"})))

# The accepted return is the bare bytes, never a wrapper table.
(cell "accepted return is bytes"
  (and (string? (write-value true))
       (not (refused? (write-value true)))))

# ---- the refuse cells: one per gate kind (the writer clause) ------------

(cell "gate non-canonical integer text"
  (refused-at (write-value (big "007")) :non-canonical-integer-text nil ""))
(cell "gate non-canonical in a record"
  (refused-at (write-value {:type :record :fields @[["n" (big "00")]]})
              :non-canonical-integer-text nil "/n@0"))
(cell "gate bare number"
  (refused-at (write-value 42) :bare-number 10 ""))
(cell "gate bare number in a list"
  (refused-at (write-value {:type :list :items @[true 42]})
              :bare-number 10 "/1"))
(cell "gate bare number at a record field"
  (refused-at (write-value {:type :record :fields @[["x" nil]]})
              :bare-number 10 "/x@0"))
(cell "gate map shape"
  (refused-at (write-value {:type :map :entries @[true]})
              :map-shape 10 "/0"))
(cell "gate unserializable shape"
  (refused-at (write-value {:type :unserializable :text 5})
              :unserializable-shape nil ""))
(cell "gate unencodable type"
  (refused-at (write-value (string/from-bytes 255)) :unencodable-type nil ""))
(cell "gate unencodable type in a set"
  (refused-at (write-value {:type :set :items @[(string/from-bytes 254)]})
              :unencodable-type nil "/0"))
(cell "gate non-canonical text nested in a list"
  (refused-at (write-value {:type :list :items @[(big "007")]})
              :non-canonical-integer-text nil "/0"))
(cell "gate map shape nested in a list"
  (refused-at (write-value {:type :list
                            :items @[{:type :map :entries @[true]}]})
              :map-shape 10 "/0/0"))
(cell "gate unserializable shape in a record field"
  (refused-at (write-value {:type :record
                            :fields @[["u" {:type :unserializable :text 5}]]})
              :unserializable-shape nil "/u@0"))
(def cycle-items @[])
(array/push cycle-items {:type :list :items cycle-items})
(cell "cycle refuses"
  (refused-at (write-value {:type :list :items cycle-items}) :cycle nil "/0"))
(defn nested-list-value [n]
  (var v (big "1"))
  (for i 0 n (set v {:type :list :items @[v]}))
  v)
(cell "depth bound refuses"
  (and (string? (write-value (nested-list-value 1020)))
       (= :max-depth (get (refusal-of (write-value (nested-list-value 1030)))
                          :kind))))
(cell "refused return carries no bytes"
  (and (not (string? (write-value 42)))
       (= :refused (get (write-value 42) :status))))

# The refusal outcome's wrapper keys are exactly :status and :refusal.
(cell "refused outcome wrapper"
  (let [o (write-value 42)]
    (and (= 2 (length o))
         (= :refused (get o :status))
         (not (nil? (get o :refusal))))))

# ---- the canonical-order cells -------------------------------------------

(cell "trace members sort by rendered form"
  (= "{\"a\":1,\"b\":2,\"states\":[{\"x\":true}],\"vars\":[\"x\"]}"
     (write {:vars @["x"]
             :states @[@{"x" true}]
             :extras @{"b" 2 "a" 1}})))
(cell "state members sort by rendered form"
  (= (string "{\"states\":[{\"#meta\":{\"index\":2},\"x\":true,"
             "\"y\":true}],\"vars\":[\"x\",\"y\"]}")
     (write {:vars @["x" "y"]
             :states @[@{"y" true "x" true :meta @{"index" "2"}}]})))
(cell "record keeps insertion order"
  (= "{\"b\":true,\"a\":\"x\"}"
     (write-value {:type :record :fields @[["b" true] ["a" "x"]]})))
(cell "record order is not sorted order"
  (not= (write-value {:type :record :fields @[["b" true] ["a" "x"]]})
        (write-value {:type :record :fields @[["a" "x"] ["b" true]]})))
(cell "variant emits tag before value"
  (= "{\"tag\":\"T\",\"value\":{\"#bigint\":\"1\"}}"
     (write-value {:type :variant :tag "T" :value (big "1")})))
(cell "set elements sort"
  (= "{\"#set\":[false,true]}" (write-value {:type :set :items @[true false]})))
(cell "map entries sort by key then value"
  (= "{\"#map\":[[{\"#bigint\":\"1\"},false],[{\"#bigint\":\"1\"},true]]}"
     (write-value {:type :map
                   :entries @[@[(big "1") true] @[(big "1") false]]})))

# ---- the extras-flattening cells -----------------------------------------

(cell "extras flatten to top-level members"
  (= "{\"a\":1,\"states\":[],\"vars\":[\"x\"]}"
     (write {:vars @["x"] :states @[] :extras @{"a" 1}})))
(cell "extras keep carried JSON"
  (= "{\"e\":{\"n\":1.5,\"s\":[null,true,\"x\"]},\"states\":[],\"vars\":[\"x\"]}"
     (write {:vars @["x"] :states @[]
             :extras @{"e" @{"n" 1.5 "s" @[nil true "x"]}}})))
(cell "extras collision with a reserved member refuses"
  (refused-at (write {:vars @["x"] :states @[] :extras @{"vars" 1}})
              :invalid-key nil "/vars@1"))
(cell "extras collision with trace meta refuses"
  (refused-at (write {:vars @["x"] :states @[] :meta @{"a" 1}
                      :extras @{"#meta" 1}})
              :invalid-key nil "/#meta@1"))
(cell "carried keyword and string names collide"
  (refused-at (write {:vars @["x"] :states @[] :extras @{:a 1 "a" 2}})
              :invalid-key nil "/a@1"))
(cell "non-object trace meta refuses"
  (refused-at (write {:vars @["x"] :states @[] :meta 5})
              :trace-shape 2 "/#meta@0"))
(cell "extras reserved meta name refuses"
  (refused-at (write {:vars @["x"] :states @[] :extras @{"#meta" 5}})
              :invalid-key nil "/#meta@0"))
(cell "extras reserved loop name refuses"
  (refused-at (write {:vars @["x"] :states @[] :extras @{"loop" 1.5}})
              :invalid-key nil "/loop@0"))
(cell "state string hash meta name refuses"
  (refused-at (write {:vars @["x"] :states @[@{"x" true "#meta" 5}]})
              :invalid-key nil "/states@0/0/#meta@0"))
(cell "record repeated field refuses"
  (refused-at (write-value {:type :record :fields @[["a" true] ["a" false]]})
              :invalid-key nil "/a@1"))

# ---- the nil-member cell and the carried-region cells --------------------

(cell "nil member is absent and omitted"
  (= "{\"states\":[{\"x\":true}],\"vars\":[\"x\"]}"
     (write {:vars @["x"] :states @[@{"x" true "z" nil}]})))
(cell "json null is a member"
  (= "{\"c\":null,\"states\":[],\"vars\":[\"x\"]}"
     (write {:vars @["x"] :states @[] :extras @{"c" :null}})))
(cell "carried number emits as a bare number"
  (= "{\"n\":12,\"states\":[],\"vars\":[\"x\"]}"
     (write {:vars @["x"] :states @[] :extras @{"n" 12}})))
(cell "state extra member is carried JSON"
  (= "{\"states\":[{\"e\":[1,2],\"x\":true}],\"vars\":[\"x\"]}"
     (write {:vars @["x"]
             :states @[@{"x" true "e" @[1 2]}]})))
(cell "state meta index emits as a bare number"
  (= "{\"states\":[{\"#meta\":{\"index\":-4},\"x\":true}],\"vars\":[\"x\"]}"
     (write {:vars @["x"]
             :states @[@{"x" true :meta @{"index" "-4"}}]})))
(cell "state meta index text must be canonical"
  (refused-at (write {:vars @["x"]
                      :states @[@{"x" true :meta @{"index" "04"}}]})
              :non-canonical-integer-text nil "/states@0/0/#meta@0/index@0"))
(cell "loop emits as a bare number"
  (= "{\"loop\":-3,\"states\":[],\"vars\":[\"x\"]}"
     (write {:vars @["x"] :states @[] :loop "-3"})))
(cell "loop text outside the grammar refuses"
  (refused-at (write {:vars @["x"] :states @[] :loop "1.5"})
              :non-decimal-integer-text nil "/loop@0"))

# ---- the byte-stability cells (the byte identity) -----------------------

(defn stable [name f]
  (def a (f))
  (def b (f))
  (cell name (and (string? a) (= a b))))

(stable "bytes stable over two calls: list"
        (fn [] (write-value {:type :list :items @[(big "1") true "x"]})))
(stable "bytes stable over two calls: trace"
        (fn [] (write {:vars @["x" "y"]
                       :states @[@{"x" true "y" (big "2")}]
                       :extras @{"m" @{"a" 1}}})))
(stable "bytes stable over two calls: map"
        (fn [] (write-value
                 {:type :map
                  :entries @[@["k" {:type :set :items @["b" "a"]}]
                             @[(big "1") true]]})))

(cell "set byte order does not follow construction order"
  (= (write-value {:type :set :items @["c" "a" "b"]})
     (write-value {:type :set :items @["b" "c" "a"]})))
(cell "map byte order does not follow construction order"
  (= (write-value {:type :map :entries @[@["b" true] @["a" false]]})
     (write-value {:type :map :entries @[@["a" false] @["b" true]]})))
(cell "extras byte order does not follow construction order"
  (= (write {:vars @["x"] :states @[] :extras @{"b" 1 "a" 2}})
     (write {:vars @["x"] :states @[] :extras @{"a" 2 "b" 1}})))

# A fresh process emits the same bytes as this one (the byte-stability rule).
(def stamp (string (os/getpid) "-" (math/ceil (* 1000000 (os/clock)))))
(def temp-file (string "/tmp/itf-writer-bytes-" stamp ".txt"))
(defn child-bytes []
  (os/execute ["/bin/sh" "-c"
               (string "janet tests/smoke-writer.janet --bytes > "
                       temp-file)])
  (string/trim (string (slurp temp-file))))
(def local-bytes (write-value stability-value))
(def child-one (child-bytes))
(def child-two (child-bytes))
(os/execute ["/bin/sh" "-c" (string "rm -f " temp-file)])
(cell "bytes stable across processes"
  (and (= local-bytes child-one)
       (= local-bytes child-two)))

# ---- the round-trip cells on the smoke fixtures (the round-trip rule) ----

(defn read-value [bytes]
  (def parsed (parse bytes))
  (if (= :ok (get parsed :status))
    (get (decode-value (get parsed :tree)) :value)
    parsed))

(def big-one "{\"#bigint\":\"1\"}")

(defn roundtrip [fixture text]
  (def first-read (read text))
  (unless (= :ok (get first-read :status))
    (errorf "round-trip fixture %s is not accepted by the reader: %q"
            fixture (get first-read :refusal)))
  (def bytes (write (get first-read :trace)))
  (unless (string? bytes)
    (errorf "round-trip fixture %s is refused by the writer: %q" fixture bytes))
  (def second-read (read bytes))
  (unless (= :ok (get second-read :status))
    (errorf "round-trip fixture %s re-reads as refused: %q on %q"
            fixture (get second-read :refusal) bytes))
  (cell (string "round-trip: " fixture)
        (deep= (get first-read :trace) (get second-read :trace))))

(roundtrip "all forms"
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":[true,false,\"s\","
          big-one
          ",{\"#tup\":[{\"#bigint\":\"2\"}]},"
          "{\"#set\":[{\"#bigint\":\"1\"},{\"#bigint\":\"2\"}]},"
          "{\"#map\":[[\"k\",{\"#bigint\":\"3\"}]]},"
          "{\"a\":{\"#bigint\":\"9\"}},"
          "{\"tag\":\"T\",\"value\":{\"#bigint\":\"4\"}},"
          "{\"tag\":\"UNIT\"},{\"#unserializable\":\"NaN\"}]}]}"))
(roundtrip "s e c record"
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"s\":{\"#bigint\":\"1\"},"
          "\"e\":{\"#bigint\":\"2\"},\"c\":[{\"#bigint\":\"3\"}]}}]}"))
(roundtrip "extras, meta, params, loop"
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":" big-one
          ",\"extra\":{\"z\":[null,1.25]},\"#meta\":{\"index\":7}}],"
          "\"#meta\":{\"tool\":\"t\",\"deep\":{\"a\":[1,2]}},"
          "\"params\":[\"p\",\"\"],\"loop\":12,\"outside\":{\"k\":true}}"))
(roundtrip "absences"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true}]}")
(roundtrip "empty params"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true}],\"params\":[]}")
(roundtrip "utf8 content"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":\"héllo wörld\"}],\"#meta\":{\"m\":\"é\"}}")
(roundtrip "nested forms"
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"#set\":["
          "{\"#map\":[[{\"#bigint\":\"1\"},{\"#set\":[true]}]]},"
          "{\"#tup\":[[{\"#bigint\":\"5\"}]]}]}}]}"))

# A set and a map normalise their element order on write, so the re-read
# value carries the canonical order. The memberships are the same, and the
# emitted bytes are the canonical ones (the order rule sorts them). The corpus
# comparison reads the canonical set, whose bytes are the writer's
# own output.
(def unsorted-set
  {:type :set
   :items @[{:type :tuple :items @[{:type :list :items @[(big "5")]}]}
            {:type :map :entries @[@[(big "1") {:type :set :items @[true]}]]}]})
(def sorted-set
  {:type :set
   :items @[{:type :map :entries @[@[(big "1") {:type :set :items @[true]}]]}
            {:type :tuple :items @[{:type :list :items @[(big "5")]}]}]})
(cell "set normalises to canonical order on write"
  (and (= (write-value unsorted-set) (write-value sorted-set))
       (deep= sorted-set (read-value (write-value unsorted-set)))))

# ---- the class sweep -----------------------------------------------------

(def gate-kinds
  [:non-canonical-integer-text :bare-number :map-shape
   :unserializable-shape :unencodable-type])
(def gate-classes
  [[:non-canonical-integer-text nil]
   [:bare-number 10]
   [:map-shape 10]
   [:unserializable-shape nil]
   [:unencodable-type nil]])
(defn gate-outcome [kind]
  (case kind
    :non-canonical-integer-text (write-value (big "007"))
    :bare-number (write-value 42)
    :map-shape (write-value {:type :map :entries @[true]})
    :unserializable-shape (write-value {:type :unserializable :text 5})
    (write-value (string/from-bytes 255))))
(def seen-kinds @{})
(var sweep-failures 0)
(each kind gate-kinds
  (put seen-kinds (get (refusal-of (gate-outcome kind)) :kind) true))
(each kind gate-kinds
  (unless (get seen-kinds kind)
    (set sweep-failures (+ sweep-failures 1))
    (printf "SWEEP FAIL no trigger cell for %s" kind)))
(each [kind class] gate-classes
  (unless (= class (get (refusal-of (gate-outcome kind)) :class))
    (set sweep-failures (+ sweep-failures 1))
    (printf "SWEEP FAIL class for %s" kind)))
(assert (= 0 sweep-failures) "the gate sweep found a straggler")
(printf "SWEEP gate-kinds=%d failures=%d" (length gate-kinds) sweep-failures)
(printf "smoke-writer cells=%d" cells)
