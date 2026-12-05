# tests/smoke-reader.janet - the trace-shape cell set for itf/reader.
# Licence: AGPL-3.0-or-later (see LICENSE).
# Runs from the repository root; run_tests.sh enters it.
# Each trace kind carries a trigger cell and a non-trigger cell, with the
# refusal path and the class asserted. The parse pair and the entry refusals
# ride through the substrate adapter. The class sweep at the end asserts
# that every kind the reader owns has a trigger cell.
(def env (dofile "itf/reader.janet"))

(defn binding-value [sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def read (binding-value 'read))
(def parse (binding-value 'parse))
(def decode-trace (binding-value 'decode-trace))
(def decode-value (binding-value 'decode-value))

(def exported '[read parse decode-trace decode-value])
(defn exported? [sym] (not (nil? (get env sym))))
(assert (all exported? exported)
  "itf/reader does not export the four entry points")
(printf "ok itf/reader exports=%d" (length exported))

(var cells 0)
(defn cell [name pass?]
  (unless pass? (errorf "cell failed: %s" name))
  (set cells (+ cells 1))
  (printf "ok %s" name))

(defn refused? [o] (= :refused (get o :status)))
(defn accepted? [o] (= :ok (get o :status)))
(defn stopped? [o] (= :stopped (get o :status)))
(defn refusal-of [o] (get o :refusal))
(defn refused-at [o kind class path]
  (def r (refusal-of o))
  (and (refused? o)
       (= kind (get r :kind))
       (= class (get r :class))
       (= path (get r :path))))

(defn entry-refused? [o]
  (and (refused-at o :entry nil nil)
       (nil? (get (refusal-of o) :offset))))

(var trigger-cells 0)
(var non-trigger-cells 0)
(def seen-kinds @{})

(defn trigger-cell [name text kind class path]
  (def o (read text))
  (unless (refused-at o kind class path)
    (errorf "trigger cell failed: %s (got kind=%q class=%q path=%q)"
            name (get (refusal-of o) :kind) (get (refusal-of o) :class)
            (get (refusal-of o) :path)))
  (unless (number? (get (refusal-of o) :offset))
    (errorf "trigger cell failed: %s carries no offset" name))
  (put seen-kinds kind true)
  (set trigger-cells (+ trigger-cells 1))
  (set cells (+ cells 1))
  (printf "ok %s" name))

(defn accepts-cell [name text]
  (def o (read text))
  (unless (accepted? o)
    (errorf "non-trigger cell failed: %s (status=%q kind=%q)"
            name (get o :status) (get (refusal-of o) :kind)))
  (set non-trigger-cells (+ non-trigger-cells 1))
  (set cells (+ cells 1))
  (printf "ok %s" name))

# The container and the vars shape: trace-shape, class 2.
(trigger-cell "trace-shape top array" "[]" :trace-shape 2 "")
(trigger-cell "trace-shape vars missing" "{\"states\":[]}"
  :trace-shape 2 "")
(trigger-cell "trace-shape vars not array" "{\"vars\":{},\"states\":[]}"
  :trace-shape 2 "/vars@0")
(trigger-cell "trace-shape vars element" "{\"vars\":[\"x\",1],\"states\":[]}"
  :trace-shape 2 "/vars@0/1")
(trigger-cell "trace-shape states missing" "{\"vars\":[\"x\"]}"
  :trace-shape 2 "")
(trigger-cell "trace-shape states not array" "{\"vars\":[\"x\"],\"states\":{}}"
  :trace-shape 2 "/states@0")
(trigger-cell "trace-shape state omits var"
  "{\"vars\":[\"x\"],\"states\":[{}]}"
  :trace-shape 2 "/states@0/0")
(trigger-cell "trace-shape trace meta"
  "{\"vars\":[\"x\"],\"states\":[],\"#meta\":1}"
  :trace-shape 2 "/#meta@0")

# The vars names: vars-name, class 15, at the element's path. The ruled
# #meta name is refused by the same kind.
(trigger-cell "vars-name empty array" "{\"vars\":[],\"states\":[]}"
  :vars-name 15 "/vars@0")
(trigger-cell "vars-name empty element" "{\"vars\":[\"\"],\"states\":[]}"
  :vars-name 15 "/vars@0/0")
(trigger-cell "vars-name meta name" "{\"vars\":[\"#meta\"],\"states\":[]}"
  :vars-name 15 "/vars@0/0")

# The state object: state-shape, class 4.
(trigger-cell "state-shape not object" "{\"vars\":[\"x\"],\"states\":[1]}"
  :state-shape 4 "/states@0/0")

# The state #meta and its index: state-meta, class 6.
(trigger-cell "state-meta not object"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":1}]}"
  :state-meta 6 "/states@0/0/#meta@0")
(trigger-cell "state-meta index not integer"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":{\"index\":1.5}}]}"
  :state-meta 6 "/states@0/0/#meta@0/index@0")

# The loop shape: loop-shape, class 7.
(trigger-cell "loop-shape not integer" "{\"vars\":[\"x\"],\"states\":[],\"loop\":\"p\"}"
  :loop-shape 7 "/loop@0")

# The params shapes: class 8.
(trigger-cell "params-shape not array" "{\"vars\":[\"x\"],\"states\":[],\"params\":1}"
  :params-shape 8 "/params@0")
(trigger-cell "param-element not string" "{\"vars\":[\"x\"],\"states\":[],\"params\":[1]}"
  :param-element 8 "/params@0/0")

# The wire-form lexemes: class-free.
(trigger-cell "wire loop non-decimal" "{\"vars\":[\"x\"],\"states\":[],\"loop\":1.0}"
  :non-decimal-integer-text nil "/loop@0")
(trigger-cell "wire index non-decimal"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":{\"index\":1e2}}]}"
  :non-decimal-integer-text nil "/states@0/0/#meta@0/index@0")
(trigger-cell "wire loop non-canonical" "{\"vars\":[\"x\"],\"states\":[],\"loop\":-0}"
  :non-canonical-integer-text nil "/loop@0")
(trigger-cell "wire index non-canonical"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":{\"index\":-0}}]}"
  :non-canonical-integer-text nil "/states@0/0/#meta@0/index@0")

# The parse pair and the entry refusals, routed through the adapter.
(cell "parse json-syntax"
  (let [o (parse "{")]
    (and (refused-at o :json-syntax 1 nil)
         (= 1 (get (refusal-of o) :offset)))))
(cell "parse invalid-utf8"
  (let [o (parse (string "\"" (string/from-bytes 255) "\""))]
    (and (refused-at o :invalid-utf8 14 nil)
         (= 1 (get (refusal-of o) :offset)))))
(cell "entry read non-bytes" (entry-refused? (read 123)))
(cell "entry parse bad options" (entry-refused? (parse "[1]" 5)))
(cell "entry decode-trace non-node" (entry-refused? (decode-trace 5)))
(cell "entry decode-value non-node" (entry-refused? (decode-value 5)))
(put seen-kinds :entry true)
(put seen-kinds :json-syntax true)
(put seen-kinds :invalid-utf8 true)

# The non-trigger counterparts, one per trace kind.
(accepts-cell "trace-shape non-trigger" "{\"vars\":[\"x\"],\"states\":[]}")
(accepts-cell "vars-name non-trigger" "{\"vars\":[\"x\",\"#metadata\"],\"states\":[]}")
(accepts-cell "state-shape non-trigger"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true}]}")
(accepts-cell "state-meta non-trigger"
  "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":{\"index\":-12}}]}")
(accepts-cell "loop-shape non-trigger"
  "{\"vars\":[\"x\"],\"states\":[],\"loop\":5}")
(accepts-cell "params-shape non-trigger"
  "{\"vars\":[\"x\"],\"states\":[],\"params\":[]}")
(accepts-cell "param-element non-trigger"
  "{\"vars\":[\"x\"],\"states\":[],\"params\":[\"\"]}")
(accepts-cell "non-decimal non-trigger"
  "{\"vars\":[\"x\"],\"states\":[],\"loop\":12}")
(accepts-cell "non-canonical non-trigger"
  "{\"vars\":[\"x\"],\"states\":[],\"loop\":0}")

# The four entry forms the reader accepts: bytes (string and buffer), a
# parsed Janet value, and the optional callback.
(cell "parse accepted returns the tree"
  (let [o (parse "{\"vars\":[\"x\"],\"states\":[]}")]
    (and (accepted? o)
         (not (nil? (get o :tree)))
         (= :object (get (get o :tree) :type)))))
(cell "read accepts a buffer"
  (accepted? (read (buffer "{\"vars\":[\"x\"],\"states\":[]}"))))
(cell "read accepts a parsed tree"
  (let [tree (get (parse "{\"vars\":[\"x\"],\"states\":[]}") :tree)]
    (accepted? (read tree))))
(cell "read accepts an options function"
  (accepted? (read "{\"vars\":[\"x\"],\"states\":[]}"
                   (fn [count node] :continue))))
(cell "read with a stop returns the visit"
  (let [o (read "{\"vars\":[\"x\"],\"states\":[]}" (fn [count node] :stop))]
    (and (stopped? o)
         (= 1 (get (get o :visit) :nodes))
         (= "" (get (get o :visit) :path)))))

# The accepted trace surface.
(def full
  (read (string "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":"
                "{\"index\":-12,\"k\":\"v\"}}],\"loop\":5,\"params\":[\"\"],"
                "\"extra\":1,\"#meta\":{\"a\":2}}")))
(def trace (get full :trace))
(cell "surface vars" (deep= @["x"] (get trace :vars)))
(cell "surface loop text" (= "5" (get trace :loop)))
(cell "surface params" (deep= @[""] (get trace :params)))
(cell "surface extras value" (= 1 (get (get trace :extras) "extra")))
(cell "surface trace meta value" (= 2 (get (get trace :meta) "a")))
(cell "surface state member"
  (not (nil? (get (first (get trace :states)) "x"))))
(cell "surface state meta index text"
  (= "-12" (get (get (first (get trace :states)) :meta) "index")))
(cell "surface state meta content"
  (= "v" (get (get (first (get trace :states)) :meta) "k")))

(def bare (get (read "{\"vars\":[\"x\"],\"states\":[]}") :trace))
(cell "surface absent params is nil" (nil? (get bare :params)))
(cell "surface absent meta is nil" (nil? (get bare :meta)))
(cell "surface absent loop is nil" (nil? (get bare :loop)))
(cell "surface extras is a table" (table? (get bare :extras)))
(def with-empty-params
  (get (read "{\"vars\":[\"x\"],\"states\":[],\"params\":[]}") :trace))
# The value stage: one expression position under a state, so the refusal
# paths carry the state and the var member.
(defn one-var [value-json]
  (string "{\"vars\":[\"x\"],\"states\":[{\"#meta\":{\"index\":0},\"x\":"
          value-json "}]}"))

(defn value-accept [name text]
  (def o (read text))
  (unless (accepted? o)
    (errorf "value accept failed: %s (kind=%q)"
            name (get (refusal-of o) :kind)))
  (set non-trigger-cells (+ non-trigger-cells 1))
  (set cells (+ cells 1))
  (printf "ok %s" name))

(defn bigint-json [text] (string "{\"#bigint\":\"" text "\"}"))

(defn chunks-json [texts]
  (string "[" (string/join (map bigint-json texts) ",") "]"))

(defn obj-json [pairs]
  (string "{"
          (string/join
            (map (fn [p] (string "\"" (get p 0) "\":" (get p 1))) pairs)
            ",")
          "}"))

(defn shape-json [s e chunks]
  (obj-json [["s" (bigint-json s)] ["e" (bigint-json e)]
             ["c" (chunks-json chunks)]]))

(defn trace-json [name members]
  (string "{\"vars\":[\"" name "\"],\"states\":[{\"#meta\":{\"index\":0},"
          members "}]}"))

(defn parse-node [text] (get (parse text) :tree))
(defn decoded [text]
  (def o (decode-value (parse-node text)))
  (unless (accepted? o)
    (errorf "form cell failed: %s (kind=%q)" text (get (refusal-of o) :kind)))
  (get o :value))

# The eleven accepted forms, one cell each.
(cell "form bool" (true? (decoded "true")))
(cell "form string" (= "s" (decoded "\"s\"")))
(cell "form bigint" (= :bigint (get (decoded "{\"#bigint\":\"12\"}") :type)))
(cell "form list" (= :list (get (decoded "[true,\"a\"]") :type)))
(cell "form tuple" (= :tuple (get (decoded "{\"#tup\":[true]}") :type)))
(cell "form set" (= :set (get (decoded "{\"#set\":[true]}") :type)))
(cell "form map"
  (= :map (get (decoded "{\"#map\":[[{\"#bigint\":\"1\"},true]]}") :type)))
(cell "form record" (= :record (get (decoded "{\"a\":true}") :type)))
(cell "form variant"
  (= :variant (get (decoded "{\"tag\":\"x\",\"value\":true}") :type)))
(cell "form unit" (= :unit (get (decoded "{\"tag\":\"UNIT\"}") :type)))
(cell "form unserializable"
  (= :unserializable (get (decoded "{\"#unserializable\":\"t\"}") :type)))

# The four shape rules.
(value-accept "shape rule single hash member" (one-var "{\"#tup\":[]}"))
(trigger-cell "shape rule hash beside member" (one-var "{\"#tup\":[],\"a\":true}")
  :hash-shape 9 "/states@0/0/x@0")
(trigger-cell "shape rule two hash members"
  (one-var "{\"#bigint\":\"1\",\"#tup\":[]}")
  :hash-shape 9 "/states@0/0/x@0")
(trigger-cell "shape rule unknown hash member" (one-var "{\"#foo\":\"1\"}")
  :hash-shape 9 "/states@0/0/x@0")
(trigger-cell "shape rule set value not array" (one-var "{\"#set\":1}")
  :set-shape 10 "/states@0/0/x@0")
(trigger-cell "shape rule tup value not array" (one-var "{\"#tup\":1}")
  :tuple-shape 10 "/states@0/0/x@0")
(trigger-cell "shape rule map entry not a pair"
  (one-var "{\"#map\":[[{\"#bigint\":\"1\"}]]}")
  :map-shape 10 "/states@0/0/x@0")
(trigger-cell "shape rule bigint value not string" (one-var "{\"#bigint\":1}")
  :non-decimal-integer-text nil "/states@0/0/x@0")
(trigger-cell "shape rule unserializable value not string"
  (one-var "{\"#unserializable\":1}")
  :unserializable-shape nil "/states@0/0/x@0")

# The negative and non-object nodes of the order.
(trigger-cell "order null value" (one-var "null")
  :null-value nil "/states@0/0/x@0")
(trigger-cell "order bare number" (one-var "3")
  :bare-number 10 "/states@0/0/x@0")
(trigger-cell "order number out of range" (one-var "1e400")
  :number-out-of-range nil "/states@0/0/x@0")

# The {s,e,c} shape rows.
(value-accept "shape valid"
  (one-var (shape-json "1" "0" ["1"])))
(value-accept "shape non-canonical member accepted"
  (one-var (shape-json "007" "-0" ["00"])))
(value-accept "shape extra key is a record"
  (one-var "{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"0\"},\"c\":[],\"d\":true}"))
(cell "shape record preserves source order"
  (let [trace (get (read (one-var
                           (obj-json [["c" "[]"]
                                      ["s" (bigint-json "1")]
                                      ["e" (bigint-json "0")]])))
                   :trace)
        v (get (first (get trace :states)) "x")]
    (and (= :record (get v :type))
         (deep= @["c" "s" "e"] (map (fn [f] (get f 0)) (get v :fields))))))
(cell "shape non-canonical text is preserved"
  (let [trace (get (read (one-var (shape-json "007" "0" [])))
                   :trace)
        v (get (first (get trace :states)) "x")
        s (get (get v :fields) 0)]
    (and (= :bigint (get (get s 1) :type))
         (= "007" (get (get s 1) :text)))))
(trigger-cell "shape member text non-decimal"
  (one-var (obj-json [["c" (chunks-json ["1"])]
                      ["e" (bigint-json "0")]
                      ["s" (bigint-json "+1")]]))
  :non-decimal-integer-text nil "/states@0/0/x@0/s@0")
(trigger-cell "shape member value not string"
  (one-var "{\"s\":{\"#bigint\":1},\"e\":{\"#bigint\":\"0\"},\"c\":[]}")
  :non-decimal-integer-text nil "/states@0/0/x@0/s@0")
(trigger-cell "shape c element bare number"
  (one-var "{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"0\"},\"c\":[1]}")
  :bare-number 10 "/states@0/0/x@0/c@0/0")
(trigger-cell "shape wrong member type"
  (one-var "{\"s\":true,\"e\":{\"#bigint\":\"0\"},\"c\":[]}")
  :structural-shape nil "/states@0/0/x@0")
(trigger-cell "shape c not an array"
  (one-var "{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"0\"},\"c\":true}")
  :structural-shape nil "/states@0/0/x@0")
(trigger-cell "shape text before structural"
  (one-var "{\"s\":\"1\",\"e\":{\"#bigint\":\"0\"},\"c\":[{\"#bigint\":\"x\"}]}")
  :non-decimal-integer-text nil "/states@0/0/x@0/c@0/0")
(trigger-cell "shape hash overlap"
  (one-var "{\"s\":{\"#bigint\":\"1\",\"z\":true},\"e\":{\"#bigint\":\"0\"},\"c\":[]}")
  :hash-shape 9 "/states@0/0/x@0/s@0")

# The overlap cases: the duplicate refusal selects before every later step
# of the order, on one mixed object per step.
(trigger-cell "overlap duplicate plus record"
  (one-var "{\"a\":true,\"a\":false}")
  :duplicate-member 2 "/states@0/0/x@0/a@1")
(trigger-cell "overlap duplicate plus hash-shape"
  (one-var "{\"#bigint\":\"1\",\"#tup\":[],\"a\":true,\"a\":true}")
  :duplicate-member 2 "/states@0/0/x@0/a@1")
(trigger-cell "overlap duplicate plus variant"
  (one-var "{\"tag\":\"x\",\"value\":true,\"value\":false}")
  :duplicate-member 2 "/states@0/0/x@0/value@1")
(trigger-cell "overlap duplicate plus shape"
  (one-var (obj-json [["s" (bigint-json "1")] ["e" (bigint-json "0")]
                      ["c" "[]"] ["s" (bigint-json "2")]]))
  :duplicate-member 2 "/states@0/0/x@0/s@1")
(cell "overlap duplicate carries its first offset"
  (let [r (refusal-of (read (one-var "{\"a\":true,\"a\":false}")))]
    (and (= "a" (get r :text))
         (= 2 (get r :class))
         (number? (get r :offset))
         (number? (get r :offset-first))
         (< (get r :offset-first) (get r :offset)))))

# The integer-text rows by position: the standalone position refuses
# non-canonical text and the shape position accepts it.
(trigger-cell "text standalone leading zero" (one-var "{\"#bigint\":\"007\"}")
  :non-canonical-integer-text nil "/states@0/0/x@0")
(trigger-cell "text standalone negative zero" (one-var "{\"#bigint\":\"-0\"}")
  :non-canonical-integer-text nil "/states@0/0/x@0")
(trigger-cell "text standalone plus sign" (one-var "{\"#bigint\":\"+1\"}")
  :non-decimal-integer-text nil "/states@0/0/x@0")

# The value-stage rows of the 31 refusal fixtures, as local cells.
(trigger-cell "row class10-bare-number"
  "{\"states\":[{\"#meta\":{\"index\":0},\"count\":3}],\"vars\":[\"count\"]}"
  :bare-number 10 "/states@0/0/count@0")
(trigger-cell "row class10-bigint"
  (trace-json "count" (string "\"count\":" (bigint-json "12a")))
  :non-decimal-integer-text nil "/states@0/0/count@0")
(trigger-cell "row class10-map"
  (trace-json "m" (string "\"m\":{\"#map\":[[" (bigint-json "1") "]]}"))
  :map-shape 10 "/states@0/0/m@0")
(trigger-cell "row class10-set"
  "{\"states\":[{\"#meta\":{\"index\":0},\"s\":{\"#set\":1}}],\"vars\":[\"s\"]}"
  :set-shape 10 "/states@0/0/s@0")
(trigger-cell "row class10-tup"
  "{\"states\":[{\"#meta\":{\"index\":0},\"t\":{\"#tup\":1}}],\"vars\":[\"t\"]}"
  :tuple-shape 10 "/states@0/0/t@0")
(trigger-cell "row class10-variant-tag"
  (trace-json "v" "\"v\":{\"tag\":5,\"value\":1}")
  :bare-number 10 "/states@0/0/v@0/tag@0")
(trigger-cell "row class9-record-hash"
  (trace-json "r" (string "\"r\":{\"#weird\":" (bigint-json "1")
                             ",\"tag\":\"x\"}"))
  :hash-shape 9 "/states@0/0/r@0")
(trigger-cell "row class9-two-hash"
  (trace-json "count"
              (string "\"count\":{\"#bigint\":\"1\",\"#tup\":[]}"))
  :hash-shape 9 "/states@0/0/count@0")
(trigger-cell "row class9-unknown-hash"
  (trace-json "count" "\"count\":{\"#foo\":\"1\"}")
  :hash-shape 9 "/states@0/0/count@0")
(trigger-cell "row duplicate-members"
  (trace-json "count"
              (string "\"count\":" (bigint-json "0")
                      ",\"count\":" (bigint-json "1")))
  :duplicate-member 2 "/states@0/0/count@1")
(trigger-cell "row bigint-s-noncanonical"
  (trace-json "x"
              (string "\"x\":"
                      (obj-json [["c" (chunks-json ["1"])]
                                 ["e" (bigint-json "0")]
                                 ["s" (bigint-json "+1")]])))
  :non-decimal-integer-text nil "/states@0/0/x@0/s@0")


# The budget cell set (the budget clause and the budget cells). The budget is opt-in, it is
# consulted once per value node in document order, and a stop returns the
# stopped outcome whose :visit table carries :nodes, :path and :offset. A
# stopped outcome is a returned value, never a refusal, so it carries no
# kind and no class.
(def sub (dofile "itf/substrate.janet"))
(defn sub-value [sym]
  (def b (get sub sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))
(def node-kind (sub-value 'node-kind))
(def node-path (sub-value 'node-path))
(def node-offset (sub-value 'node-offset))

(def budget-doc
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":{\"#bigint\":\"1\"}},"
          "{\"x\":{\"#bigint\":\"2\"}}]}"))
(def budget-root (get (parse budget-doc) :tree))

# One recorded consultation per call: the count, the node kind, the node
# path and the byte offset. The callback decides the return value.
(defn observe [entry input callback]
  (def seen @[])
  (def out (entry input
                  (fn [n node]
                    (array/push seen
                                [n (node-kind node) (node-path node)
                                 (node-offset node)])
                    (callback n))))
  [out seen])
(defn observe-all [entry input] (observe entry input (fn [n] :continue)))
(defn stop-cells [entry input k]
  (observe entry input (fn [n] (if (= k n) :stop :continue))))

(def budget-inputs
  [["read" read budget-doc]
   ["parse" parse budget-doc]
   ["decode-trace" decode-trace budget-root]
   ["decode-value" decode-value budget-root]])

# The default budget: the caller passes no callback, so the read is never
# stopped and the outcome carries no :visit table.
(cell "budget default pass"
  (all (fn [[name entry input]] (accepted? (entry input))) budget-inputs))
(cell "budget zero consultations"
  (all (fn [[name entry input]]
         (let [o (entry input nil)]
           (and (accepted? o) (nil? (get o :visit)))))
       budget-inputs))

(def budget-read (observe-all read budget-doc))
(def budget-parse (observe-all parse budget-doc))
(def budget-dt (observe-all decode-trace budget-root))
(def budget-dv (observe-all decode-value budget-root))
(def budget-expected
  @[[1 :object "" 0]
    [2 :array "/vars@0" 8]
    [3 :string "/vars@0/0" 9]
    [4 :array "/states@0" 23]
    [5 :object "/states@0/0" 24]
    [6 :object "/states@0/0/x@0" 29]
    [7 :string "/states@0/0/x@0/#bigint@0" 40]
    [8 :object "/states@0/1" 46]
    [9 :object "/states@0/1/x@0" 51]
    [10 :string "/states@0/1/x@0/#bigint@0" 62]])

(cell "budget one consultation per node"
  (and (= 10 (length (get budget-read 1)))
       (deep= @[1 2 3 4 5 6 7 8 9 10] (map first (get budget-read 1)))))
(cell "budget observes the walk in document order"
  (deep= budget-expected (get budget-read 1)))
(cell "budget cross-entry-point count equality"
  (= (length (get budget-read 1)) (length (get budget-parse 1))
     (length (get budget-dt 1)) (length (get budget-dv 1))))
(cell "budget cross-entry-point node identity"
  (and (deep= (get budget-read 1) (get budget-parse 1))
       (deep= (get budget-read 1) (get budget-dt 1))
       (deep= (get budget-read 1) (get budget-dv 1))))

# The exhausted walk: the stopped outcome and its visit table.
(cell "budget stopped outcome"
  (let [o (get (stop-cells read budget-doc 3) 0)
        v (get o :visit)]
    (and (stopped? o)
         (nil? (get o :refusal))
         (deep= {:nodes 3 :path "/vars@0/0" :offset 9} v)
         (nil? (get v :kind))
         (nil? (get v :class)))))
(cell "budget stop table at every entry point"
  (all (fn [[name entry input]]
         (let [o (get (stop-cells entry input 3) 0)]
           (and (stopped? o)
                (deep= {:nodes 3 :path "/vars@0/0" :offset 9}
                       (get o :visit)))))
       budget-inputs))
(cell "budget one-node boundary"
  (let [o (get (stop-cells read budget-doc 1) 0)]
    (and (stopped? o)
         (deep= {:nodes 1 :path "" :offset 0} (get o :visit)))))
(cell "budget last-node stop"
  (let [o (get (stop-cells read budget-doc 10) 0)]
    (and (stopped? o)
         (deep= {:nodes 10 :path "/states@0/1/x@0/#bigint@0" :offset 62}
                (get o :visit)))))
(cell "budget a complete walk returns the accepted outcome"
  (deep= (read budget-doc) (get budget-read 0)))
(cell "budget any return other than continue stops"
  (all (fn [v]
         (let [o (read budget-doc (fn [n node] v))]
           (and (stopped? o)
                (= 1 (get (get o :visit) :nodes)))))
       [nil false 0 :stop]))

# The stop-versus-refusal race: the refused node is visited and consulted,
# and a stop at or before it returns the stopped outcome.
(def budget-refusal-doc "{\"vars\":[\"x\"],\"states\":[{\"x\":3}]}")
(cell "budget refusal without a callback"
  (refused-at (read budget-refusal-doc)
              :bare-number 10 "/states@0/0/x@0"))
(cell "budget stop before a later refusal"
  (let [o (get (stop-cells read budget-refusal-doc 3) 0)]
    (and (stopped? o)
         (nil? (get o :refusal))
         (deep= {:nodes 3 :path "/vars@0/0" :offset 9} (get o :visit)))))
(cell "budget stop at the refusing node pre-empts it"
  (let [o (get (stop-cells read budget-refusal-doc 6) 0)]
    (and (stopped? o)
         (deep= {:nodes 6 :path "/states@0/0/x@0" :offset 29}
                (get o :visit)))))
(cell "budget consults the refused node"
  (let [counted (observe-all read budget-refusal-doc)]
    (and (= 6 (length (get counted 1)))
         (refused-at (get counted 0) :bare-number 10 "/states@0/0/x@0"))))

# The entry checks precede the walk: an input outside a domain or a
# non-function options argument refuses :entry with no consultation.
(def spy @{:calls 0})
(defn spy-callback [n node]
  (put spy :calls (+ 1 (get spy :calls)))
  :continue)
(cell "budget entry check precedes the walk"
  (do
    (put spy :calls 0)
    (def o1 (read 123 spy-callback))
    (def o2 (parse 123 spy-callback))
    (def o3 (decode-trace 5 spy-callback))
    (def o4 (decode-value 5 spy-callback))
    (and (entry-refused? o1) (entry-refused? o2)
         (entry-refused? o3) (entry-refused? o4)
         (= 0 (get spy :calls)))))
(cell "budget options must be a function"
  (and (entry-refused? (read budget-doc 5))
       (entry-refused? (parse budget-doc 5))
       (entry-refused? (decode-trace budget-root 5))
       (entry-refused? (decode-value budget-root 5))))

# The budget class sweep: every
# entry point's walk order, every completed walk and every exhausted walk.
(var budget-failures 0)
(defn budget-check [what pass?]
  (unless pass?
    (set budget-failures (+ budget-failures 1))
    (printf "SWEEP FAIL budget %s" what)))
(each [name entry input] budget-inputs
  (def walked (observe-all entry input))
  (budget-check (string name " walk order")
    (deep= budget-expected (get walked 1)))
  (budget-check (string name " complete walk")
    (accepted? (get walked 0)))
  (each k [1 3 5 10]
    (def o (get (stop-cells entry input k) 0))
    (budget-check (string name " stop " k)
      (and (stopped? o)
           (= k (get (get o :visit) :nodes))
           (deep= (get (get (stop-cells read budget-doc k) 0) :visit)
                  (get o :visit))))))
(printf "SWEEP budget entries=%d stops=%d failures=%d"
        4 16 budget-failures)
(assert (= 0 budget-failures) "the budget sweep found a straggler")

# The class sweep: every trace kind and every value-stage kind the reader
# owns has a trigger cell.
(def trace-kinds
  [:trace-shape :vars-name :state-shape :state-meta :loop-shape
   :params-shape :param-element :non-decimal-integer-text
   :non-canonical-integer-text])
(def value-kinds
  [:null-value :bare-number :hash-shape :set-shape :tuple-shape :map-shape
   :unserializable-shape :structural-shape :duplicate-member
   :number-out-of-range])
(def reader-kinds
  (array/concat @[] trace-kinds value-kinds [:entry :json-syntax :invalid-utf8]))
(var sweep-failures 0)
(each kind reader-kinds
  (unless (get seen-kinds kind)
    (set sweep-failures (+ sweep-failures 1))
    (printf "SWEEP FAIL no trigger cell for %s" kind)))
(unless (>= non-trigger-cells (+ (length trace-kinds) 4))
  (set sweep-failures (+ sweep-failures 1))
  (printf "SWEEP FAIL non-trigger cells %d" non-trigger-cells))
(assert (= 0 sweep-failures) "the class sweep found a straggler")

(printf "SWEEP kinds=%d trigger=%d non-trigger=%d failures=%d"
        (length reader-kinds) trigger-cells non-trigger-cells sweep-failures)
(printf "smoke-reader cells=%d" cells)
