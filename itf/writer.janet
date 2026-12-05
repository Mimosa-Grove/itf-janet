# itf/writer - the writer: write and write-value, the five gate refusals and
# canonical emission. Public module.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# The writer builds the substrate tree and encodes the document once, so
# every refusal happens before the document's bytes exist and a refused
# write returns no bytes. The emission is canonical by construction: no
# insignificant whitespace, minimal escapes and UTF-8 output come from the
# substrate's tree encoder, and the member order comes from one sort rule.
# The sort key is the same encoder's bytes for the node, so the order rule
# and the emitted bytes cannot drift apart.
#
# The order rule has two halves (the order rule). A record keeps the field order
# its constructor built, and a variant emits `tag` before `value`. Every
# table-backed object sorts its members by rendered form: the trace object,
# each state object, the carried regions and the set and map forms. A
# repeated rendered member name refuses `:invalid-key`, because the emitted
# document would be one this library's own reader refuses.
#
# The five gate refusals run during the same walk (the writer clause): non-canonical
# integer text, a bare number at a value position, a map entry that is not a
# pair, an `#unserializable` value whose text is not a string and a string
# that is not valid UTF-8. The walk also refuses a repeated container as
# `:cycle` and a value at the substrate's depth bound as `:max-depth`; both
# kinds come from the substrate's closed universe, so the writer invents no
# sixth gate kind. No byte offset ever rides on a write refusal, because no
# parser runs on the write path.
#
# The three carried regions emit as plain JSON, where a number is a bare
# number and no value form applies (the value-form clause and the order
# rule). A member whose value is nil is absent and is omitted; a JSON null
# is the keyword `:null` and is emitted. The round-trip promise runs from a
# trace the reader accepts through the writer and back through the reader
# (the round-trip rule): the writer's bytes re-read to the same value.
# Records and carried objects carry their own
# contract from the value module, so a hand-built value outside it is
# refused at the gate rather than repaired.

(import jennystats/json :as json)
(import ./refusal :as refusal)
(import ./substrate :as substrate)

# The substrate's container bound. The root node sits at
# depth 0, so a node at depth 1024 refuses, matching the substrate's encoder.
(def- depth-bound 1024)

# The trace value's members (the trace member rule). Any other member name
# on the trace table is outside the value's contract.
(def- trace-keys [:vars :states :loop :meta :params :extras])

# The five reserved member names of a trace object (the trace member rule).
# An extras name in this set would smuggle a reserved member past the shape
# rules.
(def- five-members ["vars" "states" "loop" "#meta" "params"])

(defn- describe
  "The argument as refusal text. A non-string reports its type, so no
  container address reaches a diagnostic."
  [x]
  (cond
    (string? x) x
    (number? x) (string/format "%v" x)
    (keyword? x) (string x)
    (symbol? x) (string x)
    (nil? x) "nil"
    (string "<" (type x) ">")))

(defn- refuse
  "Raise a refusal at a path. The write path carries no byte offset."
  [kind path text]
  (refusal/raise-refusal kind path nil text))

(defn- refuse-entry
  "Raise an entry refusal. The refused input is the API argument, so it
  carries no path and no offset (the path and offset rule)."
  [x]
  (refusal/raise-refusal :entry nil nil (describe x)))

(defn- path-escape
  "A member name as it appears in a JSON path, escaped as the substrate does."
  [s]
  (def out @"")
  (each b (string/bytes s)
    (case b
      126 (buffer/push-string out "~0")
      47 (buffer/push-string out "~1")
      64 (buffer/push-string out "~2")
      (buffer/push-byte out b)))
  (string out))

(defn- member-path
  "The JSON path of an object member, with the member's ordinal among the
  names that repeat. An emitted object has no repeated name, so the ordinal
  is 0 except in the refusal that reports the repeat."
  [path name ordinal]
  (string path "/" (path-escape name) "@" ordinal))

(defn- item-path
  "The JSON path of an array item."
  [path i]
  (string path "/" i))

(defn- digit-byte?
  "True when the byte is an ASCII decimal digit."
  [b]
  (and (>= b 48) (<= b 57)))

(defn- decimal-integer-text?
  "True when text matches the ADR-015 grammar [-][0-9]+ exactly."
  [text]
  (def bs (string/bytes text))
  (def n (length bs))
  (def start (if (and (> n 0) (= 45 (get bs 0))) 1 0))
  (var ok (> n start))
  (var i start)
  (while (and ok (< i n))
    (unless (digit-byte? (get bs i))
      (set ok false))
    (set i (+ i 1)))
  ok)

(defn- canonical-integer-text?
  "True when text is canonical decimal text (the canonical-text rule): the grammar, no
  leading zero except the single value 0, and no negative zero."
  [text]
  (if (not (decimal-integer-text? text))
    false
    (let [bs (string/bytes text)
          n (length bs)
          start (if (= 45 (get bs 0)) 1 0)
          digits (- n start)]
      (if (= 1 digits)
        (not (and (= 1 start) (= 48 (get bs start))))
        (not (= 48 (get bs start)))))))

(defn- string-node-at
  "A string node for text. The substrate validates UTF-8; an invalid string
  is the encode-stage kind, `:unencodable-type`."
  [text path]
  (try
    (json/string-node text)
    ([payload]
     (if (json/refusal? payload)
       (refuse :unencodable-type path (describe text))
       (error payload)))))

(defn- number-node-at
  "A number node for a carried-region number, with the substrate's canonical
  lexeme. A non-finite number is the substrate's encode-stage kind."
  [n path]
  (def lexeme
    (try
      (json/encode n)
      ([payload]
       (if (json/refusal? payload)
         (refuse :non-finite-number path (describe n))
         (error payload)))))
  (json/number-node lexeme))

(defn- wire-node-at
  "A bare-number node for a wire-form integer's decimal text. Text outside
  the grammar refuses `:non-decimal-integer-text` and non-canonical text
  refuses `:non-canonical-integer-text` (the canonical-text rule and the
  order rule)."
  [text path]
  (unless (string? text)
    (refuse :non-decimal-integer-text path (describe text)))
  (unless (decimal-integer-text? text)
    (refuse :non-decimal-integer-text path text))
  (unless (canonical-integer-text? text)
    (refuse :non-canonical-integer-text path text))
  (json/number-node text))

(defn- rendered
  "The canonical bytes of a node, used as a sort key so the order rule and
  the emitted bytes share one formatter."
  [node]
  (json/encode-tree node))

(defn- sort-nodes
  "Nodes in ascending rendered-form order."
  [nodes]
  (def keyed @[])
  (each node nodes
    (array/push keyed @[(rendered node) node]))
  (sort keyed (fn [a b] (< (compare (get a 0) (get b 0)) 0)))
  (map (fn [pair] (get pair 1)) keyed))

(defn- depth-check
  "Refuse a node at the substrate's depth bound. The emitted tree's
  node depth is checked here, so the refusal carries the writer's own path."
  [depth path]
  (when (>= depth depth-bound)
    (refuse :max-depth path (string "node at depth " depth))))

(defn- push-ancestor
  "Record a mutable container on the walk's ancestor stack, refusing a
  repeated container as `:cycle`."
  [x path ancestors]
  (when (not (nil? (index-of x ancestors)))
    (refuse :cycle path (string "cycle closes at " (type x))))
  (array/push ancestors x))

(var emit-value nil)
(var emit-carried nil)

(defn- emit-object
  "An object node from an ordered [name node] list. The members sort by
  rendered name; a repeated rendered name refuses `:invalid-key`."
  [entries path]
  (def keyed @[])
  (each [name node] entries
    (unless (string? name)
      (refuse :invalid-key path (describe name)))
    (array/push keyed @[(rendered (string-node-at name path)) name node]))
  (sort keyed (fn [a b] (< (compare (get a 0) (get b 0)) 0)))
  (def members @[])
  (var previous nil)
  (each [key name node] keyed
    (when (= key previous)
      (refuse :invalid-key (member-path path name 1) name))
    (set previous key)
    (array/push members {:key name :value node}))
  (json/object-node (tuple ;members)))

(defn- emit-value-items
  "The value nodes of an items array, one per item, in source order. The
  items array is a container on the ancestor stack, so a value that reaches
  back to it refuses `:cycle`."
  [items path depth ancestors]
  (unless (array? items)
    (refuse :bare-number path (describe items)))
  (push-ancestor items path ancestors)
  (def nodes @[])
  (for i 0 (length items)
    (array/push nodes
                (emit-value (get items i) (item-path path i)
                            (+ depth 1) ancestors)))
  (array/pop ancestors)
  nodes)

(defn- hash-container
  "The one-member object node for a #-prefixed array form."
  [key nodes]
  (json/object-node
    [{:key key :value (json/array-node (tuple ;nodes))}]))

(defn- emit-bigint
  "The #bigint object node. Text outside canonical form refuses rather than
  repairs (the repair refusal)."
  [v path depth]
  (def text (get v :text))
  (unless (string? text)
    (refuse :bare-number path (describe v)))
  (unless (canonical-integer-text? text)
    (refuse :non-canonical-integer-text path text))
  (depth-check (+ depth 1) (member-path path "#bigint" 0))
  (json/object-node
    [{:key "#bigint"
      :value (string-node-at text (member-path path "#bigint" 0))}]))

(defn- emit-unserializable
  "The #unserializable object node. Text that is not a string refuses as the
  shape refusal (the writer clause)."
  [v path depth]
  (def text (get v :text))
  (unless (string? text)
    (refuse :unserializable-shape path (describe text)))
  (depth-check (+ depth 1) (member-path path "#unserializable" 0))
  (json/object-node
    [{:key "#unserializable"
      :value (string-node-at text (member-path path "#unserializable" 0))}]))

(defn- emit-variant
  "The variant object node, with `tag` before `value`."
  [v path depth ancestors]
  (def tag (get v :tag))
  (unless (string? tag)
    (refuse :bare-number path (describe v)))
  (depth-check (+ depth 1) (member-path path "tag" 0))
  (json/object-node
    [{:key "tag" :value (string-node-at tag (member-path path "tag" 0))}
     {:key "value"
      :value (emit-value (get v :value) (member-path path "value" 0)
                         (+ depth 1) ancestors)}]))

(defn- emit-record
  "The record object node, with the fields in insertion order. A repeated
  rendered field name refuses `:invalid-key`."
  [v path depth ancestors]
  (def fields (get v :fields))
  (unless (array? fields)
    (refuse :bare-number path (describe v)))
  (def members @[])
  (def seen @{})
  (for i 0 (length fields)
    (def field (get fields i))
    (unless (and (indexed? field)
                 (= 2 (length field))
                 (string? (get field 0)))
      (refuse :invalid-key path (describe field)))
    (def name (get field 0))
    (when (get seen name)
      (refuse :invalid-key (member-path path name 1) name))
    (put seen name true)
    (array/push members
                {:key name
                 :value (emit-value (get field 1) (member-path path name 0)
                                    (+ depth 1) ancestors)}))
  (json/object-node (tuple ;members)))

(defn- emit-map
  "The #map object node. An entry that is not a pair refuses `:map-shape`,
  and the entries sort by rendered form."
  [v path depth ancestors]
  (def entries (get v :entries))
  (unless (array? entries)
    (refuse :bare-number path (describe v)))
  (depth-check (+ depth 1) (member-path path "#map" 0))
  (def nodes @[])
  (for i 0 (length entries)
    (def entry (get entries i))
    (unless (and (indexed? entry) (= 2 (length entry)))
      (refuse :map-shape (item-path path i) "#map"))
    (depth-check (+ depth 2) (item-path path i))
    (def key (emit-value (get entry 0) (string (item-path path i) "/0")
                         (+ depth 3) ancestors))
    (def value (emit-value (get entry 1) (string (item-path path i) "/1")
                           (+ depth 3) ancestors))
    (array/push nodes (json/array-node (tuple key value))))
  (json/object-node
    [{:key "#map" :value (json/array-node (tuple ;(sort-nodes nodes)))}]))

(set emit-value
  (fn emit-value [v path depth ancestors]
    (when (>= depth depth-bound)
      (refuse :max-depth path (string "node at depth " depth)))
    (cond
      (boolean? v) (if v (json/true-node) (json/false-node))
      (string? v) (string-node-at v path)
      (struct? v)
      (case (get v :type)
        :bigint (emit-bigint v path depth)
        :list (json/array-node
                (tuple ;(emit-value-items (get v :items) path depth ancestors)))
        :tuple (do
                 (depth-check (+ depth 1) (member-path path "#tup" 0))
                 (hash-container
                   "#tup"
                   (emit-value-items (get v :items) path (+ depth 1) ancestors)))
        :set (do
               (depth-check (+ depth 1) (member-path path "#set" 0))
               (hash-container
                 "#set"
                 (sort-nodes
                   (emit-value-items (get v :items) path (+ depth 1) ancestors))))
        :map (emit-map v path depth ancestors)
        :record (emit-record v path depth ancestors)
        :variant (emit-variant v path depth ancestors)
        :unit (do
                (depth-check (+ depth 1) (member-path path "tag" 0))
                (json/object-node
                  [{:key "tag"
                    :value (string-node-at "UNIT" (member-path path "tag" 0))}]))
        :unserializable (emit-unserializable v path depth)
        (refuse :bare-number path (describe v)))
      (refuse :bare-number path (describe v)))))

(defn- emit-carried-array
  "The array node of a carried-region array or tuple."
  [xs path depth ancestors]
  (def nodes @[])
  (for i 0 (length xs)
    (array/push nodes
                (emit-carried (get xs i) (item-path path i)
                              (+ depth 1) ancestors)))
  (json/array-node (tuple ;nodes)))

(defn- emit-carried-object
  "The object node of a carried-region object. The substrate's value encoder
  accepts a string or a keyword key, so both are member names here; a key of
  another type refuses `:invalid-key`."
  [v path depth ancestors]
  (def entries @[])
  (each [k value] (pairs v)
    (def name (cond
                (string? k) k
                (keyword? k) (string k)
                (refuse :invalid-key path (describe k))))
    (array/push entries
                [name (emit-carried value (member-path path name 0)
                                    (+ depth 1) ancestors)]))
  (emit-object entries path))

(set emit-carried
  (fn emit-carried [v path depth ancestors]
    (when (>= depth depth-bound)
      (refuse :max-depth path (string "node at depth " depth)))
    (cond
      (table? v)
      (do
        (push-ancestor v path ancestors)
        (def node (emit-carried-object v path depth ancestors))
        (array/pop ancestors)
        node)
      (struct? v) (emit-carried-object v path depth ancestors)
      (array? v)
      (do
        (push-ancestor v path ancestors)
        (def node (emit-carried-array v path depth ancestors))
        (array/pop ancestors)
        node)
      (tuple? v) (emit-carried-array v path depth ancestors)
      (number? v) (number-node-at v path)
      (or (string? v) (buffer? v)) (string-node-at (string v) path)
      (boolean? v) (if v (json/true-node) (json/false-node))
      (nil? v) (json/null-node)
      (keyword? v)
      (if (= v :null)
        (json/null-node)
        (string-node-at (string v) path))
      (refuse :unencodable-type path (describe v)))))

(defn- emit-vars
  "The `vars` array node. A vars name is a non-empty string other than
  `#meta` (the trace-structure clause)."
  [vars path]
  (unless (array? vars)
    (refuse :trace-shape path "vars"))
  (when (= 0 (length vars))
    (refuse :vars-name path "vars"))
  (def nodes @[])
  (for i 0 (length vars)
    (def name (get vars i))
    (unless (string? name)
      (refuse :trace-shape (item-path path i) "vars"))
    (when (or (= name "") (= name "#meta"))
      (refuse :vars-name (item-path path i) name))
    (array/push nodes (string-node-at name (item-path path i))))
  (json/array-node (tuple ;nodes)))

(defn- emit-params
  "The `params` array node. Every element is a string; an empty string is
  valid (the trace-structure clause)."
  [params path]
  (unless (array? params)
    (refuse :params-shape path "params"))
  (def nodes @[])
  (for i 0 (length params)
    (def name (get params i))
    (unless (string? name)
      (refuse :param-element (item-path path i) "param"))
    (array/push nodes (string-node-at name (item-path path i))))
  (json/array-node (tuple ;nodes)))

(defn- emit-state-meta
  "The `#meta` object node of a state value. The `index` member is bare
  integer text on the value and emits as a bare number; every other member
  is a carried region (the trace-structure clause and the writer clause)."
  [meta path depth ancestors]
  (unless (or (table? meta) (struct? meta))
    (refuse :state-meta path "#meta"))
  (def entries @[])
  (each [k value] (pairs meta)
    (def name (cond
                (string? k) k
                (keyword? k) (string k)
                (refuse :invalid-key path (describe k))))
    (def member-path-at (member-path path name 0))
    (array/push entries
                [name (if (= name "index")
                        (wire-node-at value member-path-at)
                        (emit-carried value member-path-at
                                      (+ depth 1) ancestors))]))
  (emit-object entries path))

(defn- emit-state
  "The object node of a state value. A vars member is an expression position;
  every other member is a carried region. A state that omits a vars name
  refuses `:trace-shape` (the trace-structure clause). A nil member is
  absent and omitted."
  [state path depth ancestors vars]
  (unless (or (table? state) (struct? state))
    (refuse :state-shape path "state"))
  (push-ancestor state path ancestors)
  (def entries @[])
  (def present @{})
  (each [k value] (pairs state)
    (cond
      (= k :meta)
      (when (not (nil? value))
        (array/push entries
                    ["#meta" (emit-state-meta value (member-path path "#meta" 0)
                                               (+ depth 1) ancestors)]))
      (or (string? k) (keyword? k))
      (do
        (def name (if (keyword? k) (string k) k))
        (when (= name "#meta")
          (refuse :invalid-key (member-path path "#meta" 0) name))
        (put present name true)
        (when (not (nil? value))
          (def member-path-at (member-path path name 0))
          (array/push entries
                      [name (if (nil? (index-of name vars))
                              (emit-carried value member-path-at
                                            (+ depth 1) ancestors)
                              (emit-value value member-path-at
                                          (+ depth 1) ancestors))])))
      (refuse :invalid-key path (describe k))))
  (each name vars
    (unless (get present name)
      (refuse :trace-shape path name)))
  (def node (emit-object entries path))
  (array/pop ancestors)
  node)

(defn- emit-trace
  "The trace object node. The five reserved members keep their emitted names,
  and `:extras` flattens into top-level members. Every member sorts by
  rendered form; a collision between two members refuses `:invalid-key`."
  [trace]
  (unless (or (table? trace) (struct? trace))
    (refuse-entry trace))
  (each [k _] (pairs trace)
    (unless (and (keyword? k) (not (nil? (index-of k trace-keys))))
      (refuse :invalid-key
              (member-path "" (if (keyword? k) (string k) "#member") 0)
              (describe k))))
  (def ancestors @[])
  (push-ancestor trace "" ancestors)
  (def vars (get trace :vars))
  (def states (get trace :states))
  (when (nil? vars)
    (refuse :trace-shape "" "vars"))
  (when (nil? states)
    (refuse :trace-shape "" "states"))
  (def vars-node (emit-vars vars (member-path "" "vars" 0)))
  (def states-path (member-path "" "states" 0))
  (unless (array? states)
    (refuse :trace-shape states-path "states"))
  (def state-nodes @[])
  (for i 0 (length states)
    (array/push state-nodes
                (emit-state (get states i) (item-path states-path i)
                            2 ancestors vars)))
  (def entries @[["vars" vars-node]
                 ["states" (json/array-node (tuple ;state-nodes))]])
  (when-let [loop-text (get trace :loop)]
    (array/push entries
                ["loop" (wire-node-at loop-text (member-path "" "loop" 0))]))
  (when-let [meta (get trace :meta)]
    (unless (or (table? meta) (struct? meta))
      (refuse :trace-shape (member-path "" "#meta" 0) "#meta"))
    (array/push entries
                ["#meta" (emit-carried meta (member-path "" "#meta" 0)
                                       1 ancestors)]))
  (when-let [params (get trace :params)]
    (array/push entries
                ["params" (emit-params params (member-path "" "params" 0))]))
  (def present @{"vars" true "states" true})
  (when (not (nil? (get trace :loop))) (put present "loop" true))
  (when (not (nil? (get trace :meta))) (put present "#meta" true))
  (when (not (nil? (get trace :params))) (put present "params" true))
  (when-let [extras (get trace :extras)]
    (unless (or (table? extras) (struct? extras))
      (refuse :trace-shape (member-path "" "extras" 0) "extras"))
    (each [k value] (pairs extras)
      (def name (cond
                  (string? k) k
                  (keyword? k) (string k)
                  (refuse :invalid-key (member-path "" "extras" 0)
                          (describe k))))
      (when (and (not (nil? (index-of name five-members)))
                 (not (get present name)))
        (refuse :invalid-key (member-path "" name 0) name))
      (array/push entries
                  [name (emit-carried value (member-path "" name 0)
                                      1 ancestors)])))
  (def node (emit-object entries ""))
  (array/pop ancestors)
  node)

(defn- substrate-refusal
  "The itf-janet refusal for a substrate refusal, through the dialect map.
  A kind with no entry is a defect, not a pass-through."
  [r]
  (def kind (json/refusal-kind r))
  (def itf-kind (get substrate/dialect kind))
  (unless itf-kind
    (errorf "no dialect entry for substrate kind %q" kind))
  (refusal/refusal itf-kind
                   (json/refusal-path r)
                   (json/refusal-offset r)
                   (json/refusal-text r)
                   (if (= itf-kind :duplicate-member)
                     (json/refusal-offset-first r)
                     nil)))

(defn- refusal-outcome
  "The refused outcome for a caught payload. A non-refusal error re-raises,
  because only the writer's own refusals are translated."
  [payload]
  (cond
    (refusal/refusal? payload) {:status :refused :refusal payload}
    (json/refusal? payload)
    {:status :refused :refusal (substrate-refusal payload)}
    (error payload)))

(defn- writer-outcome
  "Run an emission and return its bytes, or the refused outcome."
  [thunk]
  (try
    (thunk)
    ([payload] (refusal-outcome payload))))

(defn write
  "Write a trace value as canonical bytes. Returns the bytes string, or
  {:status :refused :refusal r} when the value is outside the contract. The
  gates run before the bytes exist, so a refused write produces none. The
  gate kinds are :non-canonical-integer-text, :bare-number, :map-shape,
  :unserializable-shape and :unencodable-type; :cycle, :max-depth,
  :invalid-key and :non-finite-number come from the substrate's kind
  universe. Before the gates the trace-shape checks can return :entry,
  :trace-shape, :state-shape, :vars-name, :state-meta, :params-shape,
  :param-element and :non-decimal-integer-text."
  [trace]
  (writer-outcome
    (fn [] (json/encode-tree (emit-trace trace)))))

(defn write-value
  "Write one value at an expression position as canonical bytes. Returns the
  bytes string, or {:status :refused :refusal r} when the value is outside
  the contract. A value outside the eleven forms refuses :bare-number."
  [v]
  (writer-outcome
    (fn [] (json/encode-tree (emit-value v "" 0 @[])))))
