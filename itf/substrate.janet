# itf/substrate - the janet-json adapter: the parse, decode and walk
# wrappers, the node facts, the refusal dialect map and the depth bound.
# Internal unit, not part of the declared surface.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# The adapter owns transport, not interpretation. A node fact returns the
# substrate's value unchanged, a refusal becomes an itf-janet refusal value,
# and a stop becomes the visit table the reader consumes.

(import jennystats/json :as json)
(import ./refusal :as refusal)

# The version guard: the substrate's contract is janet-json 0.2.0 or
# later. An older module lacks the node-fact surface, and the failure
# mode must be a named error at import, not a mystery failure mid-read.
# The dependency exposes no version symbol, so the surface itself is the
# version check: every symbol the adapter and the writer consume.
(def- required-surface
  @['json/parse 'json/decode 'json/encode 'json/encode-tree
    'json/node? 'json/node-kind 'json/node-path 'json/node-offset
    'json/node-members 'json/node-items 'json/node-string 'json/node-number
    'json/member-key 'json/member-key-offset 'json/member-value
    'json/refusal? 'json/refusal-kind 'json/refusal-path 'json/refusal-offset
    'json/refusal-text 'json/refusal-offset-first
    'json/number-node 'json/string-node 'json/object-node 'json/array-node
    'json/true-node 'json/false-node 'json/null-node])

(defn surface-check
  "The 0.2.0 surface's presence in a janet-json module table (the keys are
  the module's prefixed names, as janet registers them), or a named error
  naming the missing symbols. Exported for the guard cell; the substrate
  module is internal, so this is not public surface."
  [m]
  (def missing (seq [s :in required-surface :when (nil? (get m s))] (string s)))
  (unless (empty? missing)
    (error (string "itf/substrate requires janet-json 0.2.0 or later; "
                   "the installed module lacks: "
                   (string/join missing ", "))))
  :ok)

(surface-check (import jennystats/json))

# The substrate's container bound, transcribed from janet-json 0.2.0. The
# bound cell proves it against the substrate: 1024 nested arrays parse.
(def depth-bound 1024)

# The substrate's closed kind universe in rank order. A lower rank selects
# when one input satisfies more than one condition.
(def kind-order
  [:json-syntax :invalid-utf8 :non-finite-number :cycle
   :number-out-of-range :invalid-argument :invalid-key
   :duplicate-member :max-depth :unencodable-type])

# The dialect map: one entry per substrate kind, the substrate's kind on the
# left and the itf-janet kind on the right. The six reader-reachable kinds
# keep their names, and the four encode-only kinds keep theirs on the write
# path. The class is assigned by itf/refusal from the kind, because the
# substrate carries no class field.
(def dialect
  {:json-syntax :json-syntax
   :invalid-utf8 :invalid-utf8
   :non-finite-number :non-finite-number
   :cycle :cycle
   :number-out-of-range :number-out-of-range
   :invalid-argument :invalid-argument
   :invalid-key :invalid-key
   :duplicate-member :duplicate-member
   :max-depth :max-depth
   :unencodable-type :unencodable-type})

# Node facts, passed through unchanged. A caller reads the substrate's own
# path, offset, member and lexeme values, with no added interpretation.
(def node? json/node?)
(def node-kind json/node-kind)
(def node-path json/node-path)
(def node-offset json/node-offset)
(def node-members json/node-members)
(def node-items json/node-items)
(def node-string json/node-string)
(def node-number json/node-number)
(def member-key json/member-key)
(def member-key-offset json/member-key-offset)
(def member-value json/member-value)

(defn- render
  "The argument as text for an entry refusal payload."
  [x]
  (if (string? x) x (string/format "%q" x)))

(defn- bytes-family?
  "True when x is in the bytes family the substrate accepts: a string,
  buffer, keyword or symbol."
  [x]
  (or (string? x) (buffer? x) (keyword? x) (symbol? x)))

(defn- entry-refusal
  "An :entry refusal for an argument outside an entry point's domain."
  [x]
  (refusal/refusal :entry nil nil (render x)))

(defn- convert-refusal
  "The itf-janet refusal for a substrate refusal. The dialect map is closed:
  a substrate kind with no entry is a defect, not a pass-through."
  [r]
  (def kind (json/refusal-kind r))
  (def itf-kind (get dialect kind))
  (unless itf-kind
    (errorf "no dialect entry for substrate kind %q" kind))
  (refusal/refusal itf-kind
                   (json/refusal-path r)
                   (json/refusal-offset r)
                   (json/refusal-text r)
                   (if (= itf-kind :duplicate-member)
                     (json/refusal-offset-first r)
                     nil)))

(defn- stop->visit
  "The visit table for a substrate stop payload."
  [stop]
  {:nodes (get stop :count)
   :path (get stop :path)
   :offset (get stop :offset)})

(defn- outcome-of
  "Run a substrate call and convert a raised refusal into a tagged outcome.
  A non-refusal error re-raises, because only the substrate's refusals are
  translated."
  [thunk]
  (try
    (thunk)
    ([e]
     (if (json/refusal? e)
       {:status :refused :refusal (convert-refusal e)}
       (error e)))))

(defn parse
  "Parse JSON bytes into the substrate tree. Returns {:status :ok :tree t},
  {:status :stopped :visit v} or {:status :refused :refusal r}. The
  optional budget callback is consulted once per value node in document
  order as (budget count node); :continue continues and any other value
  stops."
  [input &opt budget]
  (def bad
    (cond
      (not (bytes-family? input)) (entry-refusal input)
      (and (not (nil? budget)) (not (function? budget)))
      (entry-refusal budget)))
  (if bad
    {:status :refused :refusal bad}
    (outcome-of
      (fn []
        (def out (json/parse input budget))
        (if (= :value (get out 0))
          {:status :ok :tree (get out 1)}
          {:status :stopped :visit (stop->visit (get out 1))})))))

(defn decode
  "Decode bytes or a tree node into Janet values. Returns {:status :ok
  :value v} or {:status :refused :refusal r}."
  [input]
  (def bad
    (unless (or (json/node? input) (bytes-family? input))
      (entry-refusal input)))
  (if bad
    {:status :refused :refusal bad}
    (outcome-of
      (fn [] {:status :ok :value (json/decode input)}))))

(defn- walk-tree
  "Walk a tree in the substrate's document order, consulting budget once per
  value node before its children. Returns the visit table of the stopping
  node, or nil when the walk completes."
  [tree budget]
  (var nodes 0)
  (var stop nil)
  (def visit
    (fn visit [node]
      (when (nil? stop)
        (set nodes (+ nodes 1))
        (when (and budget (not (= :continue (budget nodes node))))
          (set stop {:nodes nodes
                     :path (json/node-path node)
                     :offset (json/node-offset node)}))
        (when (nil? stop)
          (case (json/node-kind node)
            :object
            (each m (json/node-members node)
              (visit (json/member-value m)))
            :array
            (each item (json/node-items node)
              (visit item)))))))
  (visit tree)
  stop)

(defn walk
  "Walk a parsed tree in document order, consulting the optional budget
  callback once per value node. Returns {:status :ok} when the walk
  completes or {:status :stopped :visit v} when the callback stops it."
  [tree &opt budget]
  (def bad
    (cond
      (not (json/node? tree)) (entry-refusal tree)
      (and (not (nil? budget)) (not (function? budget)))
      (entry-refusal budget)))
  (if bad
    {:status :refused :refusal bad}
    (let [stop (walk-tree tree budget)]
      (if stop
        {:status :stopped :visit stop}
        {:status :ok}))))
