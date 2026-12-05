# tests/smoke-substrate.janet - the adapter cell set for itf/substrate.
# Licence: AGPL-3.0-or-later (see LICENSE).
# Runs from the repository root; run_tests.sh enters it.
# One cell per substrate kind pins the dialect map, then the depth bound, the
# kind-universe order, the duplicate fields, the budget walk and the node-count
# equality cell. The four encode-only kinds are converted from a hand-built
# refusal, because the reader path cannot reach them.
(def env (dofile "itf/substrate.janet"))

(defn binding-value [sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def parse (binding-value 'parse))
(def decode (binding-value 'decode))
(def walk (binding-value 'walk))
(def depth-bound (binding-value 'depth-bound))
(def kind-order (binding-value 'kind-order))
(def dialect (binding-value 'dialect))
(def node? (binding-value 'node?))
(def node-kind (binding-value 'node-kind))
(def node-path (binding-value 'node-path))
(def node-offset (binding-value 'node-offset))
(def node-members (binding-value 'node-members))
(def node-items (binding-value 'node-items))
(def node-string (binding-value 'node-string))
(def node-number (binding-value 'node-number))
(def member-key (binding-value 'member-key))
(def member-key-offset (binding-value 'member-key-offset))
(def member-value (binding-value 'member-value))
(def convert-refusal (binding-value 'convert-refusal))

(def exported
  '[depth-bound kind-order dialect node? node-kind node-path node-offset
    node-members node-items node-string node-number member-key
    member-key-offset member-value parse decode walk])
(defn exported? [sym] (not (nil? (get env sym))))
(assert (all exported? exported)
  "itf/substrate does not export every adapter name")
(printf "ok itf/substrate exports=%d" (length exported))

(var cells 0)
(defn cell [what pass?]
  (unless pass? (errorf "cell failed: %s" what))
  (set cells (+ cells 1))
  (printf "ok %s" what))

(defn refused? [o] (= :refused (get o :status)))
(defn refused-kind [o] (get (get o :refusal) :kind))
(defn refused-class [o] (get (get o :refusal) :class))
(defn status? [s o] (= s (get o :status)))

# The substrate's closed kind universe, in its rank order.
(def substrate-kinds
  [:json-syntax :invalid-utf8 :non-finite-number :cycle
   :number-out-of-range :invalid-argument :invalid-key
   :duplicate-member :max-depth :unencodable-type])

# The class allocation for the substrate kinds. Every other kind is
# class-free, so :class is absent and reads nil.
(def expected-class
  {:json-syntax 1 :invalid-utf8 14 :duplicate-member 2})

(defn synthetic-refusal [k]
  {:kind k
   :path "/x"
   :offset 7
   :text (string "text-" k)
   :offset-first (if (= k :duplicate-member) 1 nil)})

# The dialect map, one cell per substrate kind. The kind keeps its name and
# the field model carries path, offset, text and the duplicate's first offset.
(each k substrate-kinds
  (def r (convert-refusal (synthetic-refusal k)))
  (cell (string "dialect " k)
    (and (= k (get r :kind))
         (= (get expected-class k) (get r :class))
         (= "/x" (get r :path))
         (= 7 (get r :offset))
         (= (string "text-" k) (get r :text))
         (if (= k :duplicate-member)
           (= 1 (get r :offset-first))
           (nil? (get r :offset-first))))))

(cell "kind order is the closed universe"
  (deep= kind-order substrate-kinds))

(cell "dialect covers the universe and nothing else"
  (and (= 10 (length dialect))
       (all |(not (nil? (get dialect $))) substrate-kinds)
       (all |(not (nil? (index-of $ substrate-kinds))) (keys dialect))))

(cell "adapter surface has no encode wrapper"
  (and (nil? (get env 'encode))
       (nil? (get env 'encode-tree))))

# The depth bound: 1024 nested containers parse; the 1025th refuses.
(defn nested-empty [n]
  (string (string/repeat "[" n) (string/repeat "]" n)))
(cell "depth bound is 1024" (= 1024 depth-bound))
(cell "1024 containers parse"
  (status? :ok (parse (nested-empty 1024))))
(cell "1025 containers refuse max-depth"
  (let [o (parse (nested-empty 1025))]
    (and (refused? o)
         (= :max-depth (refused-kind o))
         (nil? (refused-class o))
         (string? (get (get o :refusal) :path)))))

# The live conversions the reader path reaches.
(cell "live json-syntax"
  (let [o (parse "{")]
    (and (refused? o)
         (= :json-syntax (refused-kind o))
         (= 1 (refused-class o))
         (= 1 (get (get o :refusal) :offset)))))

(def invalid-utf8 (string "\"" (string/from-bytes 255) "\""))
(cell "live invalid-utf8"
  (let [o (parse invalid-utf8)]
    (and (refused? o)
         (= :invalid-utf8 (refused-kind o))
         (= 14 (refused-class o))
         (= 1 (get (get o :refusal) :offset)))))

(cell "live duplicate fields"
  (let [o (decode "{\"a\":1,\"a\":2}")
        r (get o :refusal)]
    (and (refused? o)
         (= :duplicate-member (get r :kind))
         (= 2 (get r :class))
         (= "/a@1" (get r :path))
         (= 7 (get r :offset))
         (= 1 (get r :offset-first))
         (= "a" (get r :text)))))

(cell "live number-out-of-range"
  (let [o (decode "1e400")]
    (and (refused? o)
         (= :number-out-of-range (refused-kind o))
         (nil? (refused-class o))
         (= "1e400" (get (get o :refusal) :text)))))

(cell "live invalid-argument"
  (let [o (decode {:type :object :path "" :offset 0 :members @[]})]
    (and (refused? o)
         (= :invalid-argument (refused-kind o))
         (nil? (refused-class o)))))

# The budget walk: one consultation per value node, document order, root
# first, object member names excluded, one-based count.
(def document "{\"a\":[1,{\"b\":2}]}")
(def observed @[])
(def walked-parse
  (parse document
    (fn [n node]
      (array/push observed [n (node-kind node) (node-path node)
                            (node-offset node)])
      :continue)))
(cell "budget order and count"
  (and (status? :ok walked-parse)
       (deep= @[[1 :object "" 0]
                [2 :array "/a@0" 5]
                [3 :number "/a@0/0" 6]
                [4 :object "/a@0/1" 8]
                [5 :number "/a@0/1/b@0" 13]]
              observed)))

(def stopped
  (parse document (fn [n node] (if (= n 2) :stop :continue))))
(cell "stop tuple becomes the visit table"
  (and (status? :stopped stopped)
       (deep= {:nodes 2 :path "/a@0" :offset 5} (get stopped :visit))))

(def no-callback (parse document))
(cell "no callback, no stop"
  (and (status? :ok no-callback)
       (status? :ok (walk (get no-callback :tree)))))

# A stop before a value the decoder would refuse returns the stopped outcome.
(cell "stop pre-empts a later refusal"
  (let [o (parse "[1e400]" (fn [n node] :stop))]
    (and (status? :stopped o)
         (= 1 (get (get o :visit) :nodes)))))
(cell "the same document refuses at decode"
  (let [o (decode "[1e400]")]
    (and (refused? o)
         (= :number-out-of-range (refused-kind o)))))

# The equality cell: the substrate's node count equals the adapter walk's
# count on the same document, node for node.
(def substrate-nodes @[])
(parse document
  (fn [n node]
    (array/push substrate-nodes [n (node-kind node) (node-path node)
                                 (node-offset node)])
    :continue))
(def walk-nodes @[])
(walk (get no-callback :tree)
  (fn [n node]
    (array/push walk-nodes [n (node-kind node) (node-path node)
                            (node-offset node)])
    :continue))
(cell "node count equality"
  (and (= (length substrate-nodes) (length walk-nodes))
       (= (last substrate-nodes) (last walk-nodes))))
(cell "node order equality"
  (deep= substrate-nodes walk-nodes))

(def walk-stopped
  (walk (get no-callback :tree)
        (fn [n node] (if (= n 2) :stop :continue))))
(cell "walk stop equals parse stop"
  (and (status? :stopped walk-stopped)
       (deep= (get stopped :visit) (get walk-stopped :visit))))

# The entry checks run before any substrate call: the refused value keeps the
# entry kind, no path, no offset and no class.
(cell "parse entry check"
  (let [o (parse 123)]
    (and (refused? o)
         (= :entry (refused-kind o))
         (nil? (refused-class o))
         (= 2 (length (get o :refusal))))))
(cell "parse budget check"
  (and (= :entry (refused-kind (parse "[1]" 5)))
       (= :entry (refused-kind (walk (get (parse "[]") :tree) 5)))))
(cell "decode entry check"
  (= :entry (refused-kind (decode @[]))))
(cell "walk entry check"
  (= :entry (refused-kind (walk 5))))

# Node facts pass through unchanged, positions included.
(def parsed (parse "{\"a\":[1]}"))
(def root (get parsed :tree))
(def pair (first (node-members root)))
(def array-node (member-value pair))
(def item (first (node-items array-node)))
(cell "node facts passthrough"
  (and (node? root)
       (= :object (node-kind root))
       (= "" (node-path root))
       (= 0 (node-offset root))
       (= "a" (member-key pair))
       (= 1 (member-key-offset pair))
       (= :array (node-kind array-node))
       (= "/a@0" (node-path array-node))
       (= 5 (node-offset array-node))
       (= :number (node-kind item))
       (= "1" (node-number item))
       (= "/a@0/0" (node-path item))
       (= 6 (node-offset item))))

(cell "decode a carried node"
  (let [o (decode array-node)]
    (and (status? :ok o)
         (= 1 (get (get o :value) 0)))))
(cell "decode null and a buffer"
  (and (= :null (get (decode "null") :value))
       (status? :ok (parse (buffer "[]")))))

# The class sweep: every substrate kind's map entry, every passthrough field
# and both budget paths, compared against the substrate itself.
(defn env-value [e sym]
  (def b (get e sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))
(def refusal-kind? (env-value (dofile "itf/refusal.janet") 'kind?))

(def sweep-doc
  "{\"s\":\"x\",\"n\":1,\"t\":true,\"f\":false,\"z\":null,\"a\":[2],\"o\":{}}")
(def sweep-root (get (parse sweep-doc) :tree))
(def sweep-nodes @[])
(def sweep-members @[])
(def collect
  (fn collect [node]
    (array/push sweep-nodes node)
    (case (node-kind node)
      :object
      (each m (node-members node)
        (array/push sweep-members m)
        (collect (member-value m)))
      :array
      (each item (node-items node)
        (collect item)))))
(collect sweep-root)

(def node-fields
  [[node? (env-value env 'json/node?)]
   [node-kind (env-value env 'json/node-kind)]
   [node-path (env-value env 'json/node-path)]
   [node-offset (env-value env 'json/node-offset)]
   [node-members (env-value env 'json/node-members)]
   [node-items (env-value env 'json/node-items)]
   [node-string (env-value env 'json/node-string)]
   [node-number (env-value env 'json/node-number)]])
(def member-fields
  [[member-key (env-value env 'json/member-key)]
   [member-key-offset (env-value env 'json/member-key-offset)]
   [member-value (env-value env 'json/member-value)]])

(var sweep-failures 0)
(defn sweep-check [what pass?]
  (unless pass?
    (set sweep-failures (+ sweep-failures 1))
    (printf "SWEEP FAIL %s" what)))

(each k substrate-kinds
  (def mapped (get dialect k))
  (sweep-check (string "kind " k)
    (and (= k mapped) (refusal-kind? mapped))))

(each node sweep-nodes
  (each [adapter substrate] node-fields
    (sweep-check (string "node field " (node-kind node))
      (deep= (adapter node) (substrate node)))))
(each m sweep-members
  (each [adapter substrate] member-fields
    (sweep-check "member field"
      (deep= (adapter m) (substrate m)))))

# Both budget paths see the same nodes, the parse-time walk and the tree walk.
(def sweep-parse @[])
(parse "{\"a\":[1,{\"b\":2}]}"
  (fn [n node] (array/push sweep-parse node) :continue))
(def sweep-tree @[])
(walk (get (parse "{\"a\":[1,{\"b\":2}]}") :tree)
  (fn [n node] (array/push sweep-tree node) :continue))
(sweep-check "budget paths"
  (and (= 5 (length sweep-parse))
       (deep= sweep-parse sweep-tree)))

(printf "SWEEP kinds=%d fields=%d paths=%d failures=%d"
        (length substrate-kinds) (+ (length node-fields) (length member-fields))
        2 sweep-failures)
(assert (= 0 sweep-failures) "the class sweep found a straggler")

# The version guard: the dofile's import-time check passes on the real
# module (cell 1), and the exported check refuses a module missing the
# 0.2.0 surface, naming the version (cell 2).
(def surface-check (binding-value 'surface-check))
(cell "surface check accepts the installed janet-json"
  (do (dofile "itf/substrate.janet") true))
(cell "surface check refuses an empty module table, naming the version"
  (do
    (def [state message] (protect (surface-check @{})))
    (def text (string message))
    (and (not state)
         (string/find "janet-json 0.2.0" text)
         (string/find "lacks" text))))

(printf "smoke-substrate cells=%d" cells)
