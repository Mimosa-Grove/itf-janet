# itf/reader - the reader: read, decode-trace, decode-value and parse, across
# the four reader stages. Public module.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# The front stages walk the substrate's parsed tree. Each node supplies its
# own path and offset, so every refusal carries the substrate's location.
# The trace-shape stage follows the contract's descent order: the container,
# `vars`, `states` and state coverage, both `#meta` shapes, `loop` and
# `params`. The value stage decodes each expression position into an ITF
# value: a null or a bare number refuses at a non-object node, and an object
# runs the duplicate scan, the hash-shape pass, the constructor dispatch and
# the shape and record readings in that order (the value-decode order). The wire-form
# integers (`loop` and a state `#meta.index`) carry canonical decimal text
# and are checked after the value stage, because a value-form refusal
# precedes an integer-text refusal (the integer-text rule).
#
# The budget is opt-in and caller-owned (the budget clause). A caller's
# callback is consulted once per value node in the substrate's document
# order, root first, with object member names excluded. Any return other
# than `:continue` stops the walk and returns the stopped outcome for the
# node where it stopped. A stopped outcome is a returned value, never a
# refusal. The bytes entries consult the callback through the parse stage
# and the tree entries through the adapter walk, one consultation per node
# either way.

(import ./refusal :as refusal)
(import ./substrate :as substrate)
(import ./value :as value)

(def- five-members ["vars" "states" "loop" "#meta" "params"])

(defn- refuse
  "Raise a refusal at a node's recorded location."
  [kind node text]
  (refusal/raise-refusal kind (substrate/node-path node)
                         (substrate/node-offset node) text))

(defn- object-node?
  "True when the node is a JSON object."
  [node]
  (= :object (substrate/node-kind node)))

(defn- array-node?
  "True when the node is a JSON array."
  [node]
  (= :array (substrate/node-kind node)))

(defn- string-node?
  "True when the node is a JSON string."
  [node]
  (= :string (substrate/node-kind node)))

(defn- number-node?
  "True when the node is a JSON number."
  [node]
  (= :number (substrate/node-kind node)))

(defn- member-of
  "The first member struct whose key is name, or nil."
  [node name]
  (var hit nil)
  (each m (substrate/node-members node)
    (when (and (nil? hit) (= name (substrate/member-key m)))
      (set hit m)))
  hit)

(defn- member-node
  "The value node of the first member named name, or nil."
  [node name]
  (when-let [m (member-of node name)]
    (substrate/member-value m)))

(defn- digit?
  "True when the byte is an ASCII decimal digit."
  [b]
  (and (>= b 48) (<= b 57)))

(defn- decimal-integer-text?
  "True when text matches the decimal integer grammar [-][0-9]+ exactly."
  [text]
  (def bs (string/bytes text))
  (def n (length bs))
  (var i 0)
  (when (and (> n 0) (= 45 (get bs 0)))
    (set i 1))
  (var ok (> n i))
  (while (and ok (< i n))
    (unless (digit? (get bs i))
      (set ok false))
    (set i (+ i 1)))
  ok)

(defn- canonical-integer-text?
  "True when decimal integer text has no leading zero and no negative zero."
  [text]
  (def bs (string/bytes text))
  (def negative (= 45 (get bs 0)))
  (def start (if negative 1 0))
  (def digits (- (length bs) start))
  (cond
    (not (decimal-integer-text? text)) false
    (= digits 1) (not (and negative (= 48 (get bs start))))
    (= 48 (get bs start)) false
    true))

(defn- integral-value?
  "True when the numeric text names an integer value."
  [text]
  (def v (scan-number text))
  (and (number? v) (= v (math/round v))))

(defn- wire-node
  "Check a wire-form node's integer shape and return it. A node that is not
  a number, or a lexeme outside the integer value domain, refuses the shape
  kind. The integer-text rule runs after the value stage (the integer-text rule)."
  [node shape-kind]
  (unless (number-node? node)
    (refuse shape-kind node "not an integer"))
  (def lexeme (substrate/node-number node))
  (unless (or (decimal-integer-text? lexeme) (integral-value? lexeme))
    (refuse shape-kind node lexeme))
  node)

(defn- wire-text
  "The canonical decimal text of a checked wire-form node. A non-decimal
  integer lexeme refuses :non-decimal-integer-text and a non-canonical
  decimal lexeme refuses :non-canonical-integer-text."
  [node]
  (def lexeme (substrate/node-number node))
  (if (decimal-integer-text? lexeme)
    (if (canonical-integer-text? lexeme)
      lexeme
      (refuse :non-canonical-integer-text node lexeme))
    (refuse :non-decimal-integer-text node lexeme)))

(defn- check-vars
  "Check the vars member and return the name array."
  [trace]
  (def vars (member-node trace "vars"))
  (unless vars (refuse :trace-shape trace "vars"))
  (unless (array-node? vars) (refuse :trace-shape vars "vars"))
  (def items (substrate/node-items vars))
  (when (= 0 (length items)) (refuse :vars-name vars "vars"))
  (each item items
    (unless (string-node? item) (refuse :trace-shape item "vars")))
  (each item items
    (def name (substrate/node-string item))
    (when (or (= name "") (= name "#meta"))
      (refuse :vars-name item name)))
  (map substrate/node-string items))

(defn- check-states
  "Check the states member and state coverage, returning the state nodes."
  [trace vars]
  (def states (member-node trace "states"))
  (unless states (refuse :trace-shape trace "states"))
  (unless (array-node? states) (refuse :trace-shape states "states"))
  (def items (substrate/node-items states))
  (each item items
    (unless (object-node? item) (refuse :state-shape item "state")))
  (each item items
    (each name vars
      (unless (member-of item name)
        (refuse :trace-shape item name))))
  items)

(defn- check-trace-meta
  "Check the optional trace #meta shape."
  [trace]
  (when-let [meta (member-node trace "#meta")]
    (unless (object-node? meta) (refuse :trace-shape meta "#meta"))))

(defn- check-state-meta
  "Check a state's optional #meta shape and the index member's integer
  shape. The integer text is checked after the value stage."
  [state]
  (when-let [meta (member-node state "#meta")]
    (unless (object-node? meta) (refuse :state-meta meta "#meta"))
    (when-let [index (member-node meta "index")]
      (wire-node index :state-meta))))

(defn- check-loop
  "Check the optional loop member's integer shape and return its node, or
  nil. The integer text is checked after the value stage."
  [trace]
  (when-let [loop-node (member-node trace "loop")]
    (wire-node loop-node :loop-shape)))

(defn- check-params
  "Check the optional params shape."
  [trace]
  (when-let [params (member-node trace "params")]
    (unless (array-node? params) (refuse :params-shape params "params"))
    (each item (substrate/node-items params)
      (unless (string-node? item)
        (refuse :param-element item "param")))))

(defn- decode-carried
  "Decode a carried-region node, raising the substrate refusal on failure."
  [node]
  (def out (substrate/decode node))
  (if (= :ok (get out :status))
    (get out :value)
    (error (get out :refusal))))

(def- value-form-ranks
  [:number-out-of-range :invalid-argument :duplicate-member :max-depth
   :null-value :bare-number :hash-shape :set-shape :tuple-shape
   :map-shape :unserializable-shape
   :non-decimal-integer-text :non-canonical-integer-text :structural-shape])

(defn- refusal-rank
  "The kind's position in the per-node selection order, or a late default."
  [kind]
  (or (index-of kind value-form-ranks) 99))

(defn- node-content
  "A short text for a node's content, for a refusal payload."
  [node]
  (case (substrate/node-kind node)
    :string (substrate/node-string node)
    :number (substrate/node-number node)
    :true "true"
    :false "false"
    :null "null"
    :array "array"
    :object "object"
    (string (substrate/node-kind node))))

(defn- non-finite-lexeme?
  "True when a JSON number lexeme sits outside the double range."
  [lexeme]
  (def v (scan-number lexeme))
  (or (not= v v) (not (< (math/abs v) math/inf))))

(defn- check-duplicates
  "Refuse the first repeated member name of an object node. The refusal
  carries the second occurrence's value path and key offset and the first
  key offset."
  [node]
  (when (object-node? node)
    (def seen @{})
    (each m (substrate/node-members node)
      (def key (substrate/member-key m))
      (def first-off (get seen key))
      (if (nil? first-off)
        (put seen key (substrate/member-key-offset m))
        (refusal/raise-refusal :duplicate-member
                               (substrate/node-path (substrate/member-value m))
                               (substrate/member-key-offset m) key
                               (or first-off 0))))))

(defn- member-in
  "The first member struct in a member list whose key is name, or nil."
  [ms name]
  (var hit nil)
  (each m ms
    (when (and (nil? hit) (= name (substrate/member-key m)))
      (set hit m)))
  hit)

(var decode-node nil)
(var decode-object nil)

(defn- decode-items
  "Decode an array node's items in source order."
  [node canonical?]
  (def items @[])
  (each item (substrate/node-items node)
    (array/push items (decode-node item canonical?)))
  items)

(defn- decode-map
  "Decode a #map value node: an array of two-element arrays."
  [node v canonical?]
  (unless (array-node? v) (refuse :map-shape node "#map"))
  (def entries @[])
  (each item (substrate/node-items v)
    (def pair (if (array-node? item) (substrate/node-items item) nil))
    (unless (and pair (= 2 (length pair)))
      (refuse :map-shape node "#map"))
    (array/push entries @[(decode-node (get pair 0) canonical?)
                          (decode-node (get pair 1) canonical?)]))
  (value/map entries))

(defn- decode-hash
  "Decode the one leading-# member of an object node."
  [node m canonical?]
  (def key (substrate/member-key m))
  (def v (substrate/member-value m))
  (case key
    "#bigint"
    (do
      (unless (string-node? v)
        (refuse :non-decimal-integer-text node (node-content v)))
      (def text (substrate/node-string v))
      (unless (decimal-integer-text? text)
        (refuse :non-decimal-integer-text node text))
      (when (and canonical? (not (canonical-integer-text? text)))
        (refuse :non-canonical-integer-text node text))
      (value/bigint-of-text text))
    "#set"
    (if (array-node? v)
      (value/set (decode-items v canonical?))
      (refuse :set-shape node key))
    "#tup"
    (if (array-node? v)
      (value/tuple (decode-items v canonical?))
      (refuse :tuple-shape node key))
    "#map" (decode-map node v canonical?)
    "#unserializable"
    (if (string-node? v)
      (value/unserializable (substrate/node-string v))
      (refuse :unserializable-shape node key))
    (refuse :hash-shape node key)))

(defn- variant-members?
  "True when the member list is exactly tag and value with a string tag."
  [ms]
  (and (= 2 (length ms))
       (when-let [tag (member-in ms "tag")]
         (and (not (nil? (member-in ms "value")))
              (string-node? (substrate/member-value tag))))))

(defn- unit-members?
  "True when the member list is exactly the one member tag read as UNIT."
  [ms]
  (and (= 1 (length ms))
       (let [m (first ms)]
         (and (= "tag" (substrate/member-key m))
              (string-node? (substrate/member-value m))
              (= "UNIT" (substrate/node-string (substrate/member-value m)))))))

(defn- shape-members?
  "True when the member list is exactly the three members s, e and c."
  [ms]
  (and (= 3 (length ms))
       (not (nil? (member-in ms "s")))
       (not (nil? (member-in ms "e")))
       (not (nil? (member-in ms "c")))))

(defn- decode-variant
  "Decode a two-member tag/value object as the variant form."
  [ms canonical?]
  (def tag (member-in ms "tag"))
  (def val (member-in ms "value"))
  (value/variant (substrate/node-string (substrate/member-value tag))
                 (decode-node (substrate/member-value val) canonical?)))

(defn- decode-record
  "Decode an object's members as record fields in source order."
  [ms canonical?]
  (def fields @[])
  (each m ms
    (array/push fields @[(substrate/member-key m)
                         (decode-node (substrate/member-value m) canonical?)]))
  (value/record fields))

(defn- bigint-form?
  "True when the value is the bigint form."
  [v]
  (and (struct? v) (= :bigint (get v :type))))

(defn- shape-member-value?
  "True when a decoded {s,e,c} member carries the structural form."
  [key v]
  (case key
    "s" (bigint-form? v)
    "e" (bigint-form? v)
    "c" (and (struct? v)
             (= :list (get v :type))
             (array? (get v :items))
             (all bigint-form? (get v :items)))
    true))

(defn- attempt-decode
  "Decode one shape member, returning {:ok value} or {:refused refusal}."
  [node]
  (try
    {:ok (decode-node node false)}
    ([payload]
     (if (refusal/refusal? payload)
       {:refused payload}
       (error payload)))))

(defn- decode-shape
  "Decode the exact {s,e,c} object as an ordered record. The member text
  and value-form checks run first, and the shape-only structural refusal
  fires only when no text defect competes (the structural rule)."
  [node ms]
  (def decoded @[])
  (each m ms
    (array/push decoded [m (attempt-decode (substrate/member-value m))]))
  (var best nil)
  (each [m r] decoded
    (when-let [p (get r :refused)]
      (when (or (nil? best)
                (< (refusal-rank (get p :kind)) (refusal-rank (get best :kind))))
        (set best p))))
  (when best (error best))
  (each [m r] decoded
    (def key (substrate/member-key m))
    (unless (shape-member-value? key (get r :ok))
      (refuse :structural-shape node key)))
  (def fields @[])
  (each [m r] decoded
    (array/push fields @[(substrate/member-key m) (get r :ok)]))
  (value/record fields))

(set decode-object
  (fn decode-object [node canonical?]
    (check-duplicates node)
    (def ms (substrate/node-members node))
    (def hashed @[])
    (each m ms
      (when (string/has-prefix? "#" (substrate/member-key m))
        (array/push hashed m)))
    (def hash-count (length hashed))
    (cond
      (> hash-count 1)
      (refuse :hash-shape node (substrate/member-key (get hashed 1)))
      (and (= hash-count 1) (> (length ms) 1))
      (refuse :hash-shape node (substrate/member-key (get hashed 0)))
      (= hash-count 1) (decode-hash node (get hashed 0) canonical?)
      (variant-members? ms) (decode-variant ms canonical?)
      (unit-members? ms) (value/unit)
      (shape-members? ms) (decode-shape node ms)
      (decode-record ms canonical?))))

(set decode-node
  (fn decode-node [node canonical?]
    (case (substrate/node-kind node)
      :null (refuse :null-value node "null")
      :true true
      :false false
      :string (value/string (substrate/node-string node))
      :number (do
                (def lexeme (substrate/node-number node))
                (when (non-finite-lexeme? lexeme)
                  (refuse :number-out-of-range node lexeme))
                (refuse :bare-number node lexeme))
      :array (value/list (decode-items node canonical?))
      :object (decode-object node canonical?)
      (refuse :invalid-argument node (string (substrate/node-kind node))))))

(defn- decode-state
  "Decode one state object. A vars member carries an ITF value at an
  expression position; every other member is a carried region of plain
  decoded JSON. The #meta index text lands after the value stage."
  [state vars]
  (check-duplicates state)
  (def table @{})
  (each m (substrate/node-members state)
    (def key (substrate/member-key m))
    (unless (= key "#meta")
      (put table key
           (if (nil? (index-of key vars))
             (decode-carried (substrate/member-value m))
             (decode-node (substrate/member-value m) true)))))
  (when-let [meta-node (member-node state "#meta")]
    (put table :meta (decode-carried meta-node)))
  table)

(defn- check-trace
  "Run the trace-shape stage and the value stage, returning the trace value."
  [trace]
  (unless (object-node? trace) (refuse :trace-shape trace "trace"))
  (def vars (check-vars trace))
  (def states (check-states trace vars))
  (check-trace-meta trace)
  (each state states (check-state-meta state))
  (def loop-node (check-loop trace))
  (check-params trace)
  (check-duplicates trace)
  (def state-values (map (fn [state] (decode-state state vars)) states))
  (def extras @{})
  (each m (substrate/node-members trace)
    (def key (substrate/member-key m))
    (when (nil? (index-of key five-members))
      (put extras key (decode-carried (substrate/member-value m)))))
  (def meta-node (member-node trace "#meta"))
  (def params-node (member-node trace "params"))
  (def trace-meta (if meta-node (decode-carried meta-node)))
  (def params (if params-node (decode-carried params-node)))
  (for i 0 (length state-values)
    (def state (get states i))
    (def table (get state-values i))
    (when-let [meta-node (member-node state "#meta")]
      (when-let [index (member-node meta-node "index")]
        (put (get table :meta) "index" (wire-text index)))))
  {:vars vars
   :states state-values
   :loop (if loop-node (wire-text loop-node))
   :meta trace-meta
   :params params
   :extras extras})

(defn- refusal-outcome
  "The refused outcome for a caught payload; a non-refusal re-raises."
  [payload]
  (if (refusal/refusal? payload)
    {:status :refused :refusal payload}
    (error payload)))

(defn- shape-outcome
  "Run the trace-shape stage over a tree and return the tagged outcome."
  [tree]
  (try
    {:status :ok :trace (check-trace tree)}
    ([payload] (refusal-outcome payload))))

(defn parse
  "Parse JSON bytes into the substrate tree. Returns {:status :ok :tree t},
  {:status :stopped :visit v} or {:status :refused :refusal r}. The entry
  checks belong to the substrate adapter; a value outside its domain and a
  non-function options argument refuse as :entry. An options function is
  the budget callback, consulted once per value node in document order;
  any return other than :continue returns the stopped outcome."
  [input &opt options]
  (substrate/parse input options))

(defn decode-trace
  "Check a parsed trace tree and return its trace value. Returns
  {:status :ok :trace t}, {:status :stopped :visit v} or {:status :refused
  :refusal r}. An options function is the budget callback, consulted once
  per value node in document order before the trace-shape and value
  stages; any return other than :continue returns the stopped outcome
  before either stage."
  [tree &opt options]
  (def walked (substrate/walk tree options))
  (if (= :ok (get walked :status))
    (shape-outcome tree)
    walked))

(defn decode-value
  "Run the value stage on one parsed node at an expression position. Returns
  {:status :ok :value v}, {:status :stopped :visit v} or {:status :refused
  :refusal r}. An options function is the budget callback, consulted once
  per value node of the node's subtree in document order before the value
  stage; any return other than :continue returns the stopped outcome."
  [node &opt options]
  (def walked (substrate/walk node options))
  (if (= :ok (get walked :status))
    (try
      {:status :ok :value (decode-node node true)}
      ([payload] (refusal-outcome payload)))
    walked))

(defn read
  "Read a trace from JSON bytes or a parsed tree. A tree input skips the
  parse stage. Returns {:status :ok :trace t}, {:status :stopped :visit v}
  or {:status :refused :refusal r}. An options function is the budget
  callback, consulted once per value node in document order; the bytes
  input consults it during the parse stage and the tree input during the
  adapter walk. Any return other than :continue returns the stopped
  outcome before any refusal."
  [input &opt options]
  (if (substrate/node? input)
    (decode-trace input options)
    (do
      (def parsed (substrate/parse input options))
      (if (= :ok (get parsed :status))
        (shape-outcome (get parsed :tree))
        parsed))))
