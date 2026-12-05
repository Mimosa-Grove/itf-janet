# itf/refusal - the refusal vocabulary: the closed kind set, the format
# class table and the shared refusal field model. Internal unit, not part
# of the declared surface.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# A refusal is a struct with :kind, :path, :offset, :text and :class, plus
# :offset-first on a duplicate member. Janet drops a nil-valued struct key,
# so an absent path, offset or class reads as nil through its accessor.

(def kind-list
  [:entry
   :json-syntax :invalid-utf8 :non-finite-number :cycle
   :number-out-of-range :invalid-argument :invalid-key
   :duplicate-member :max-depth :unencodable-type
   :trace-shape :vars-name :state-shape :state-meta :loop-shape
   :params-shape :param-element
   :null-value :bare-number :hash-shape :set-shape :tuple-shape
   :map-shape :unserializable-shape
   :non-decimal-integer-text :non-canonical-integer-text
   :structural-shape :ambiguous-record-shape])

(def classed
  {:json-syntax 1
   :invalid-utf8 14
   :duplicate-member 2
   :trace-shape 2
   :vars-name 15
   :state-shape 4
   :state-meta 6
   :loop-shape 7
   :params-shape 8
   :param-element 8
   :hash-shape 9
   :bare-number 10
   :set-shape 10
   :tuple-shape 10
   :map-shape 10})

(defn vocabulary
  "The closed refusal kind vocabulary, in family order."
  []
  kind-list)

(defn kind?
  "True when the argument is a kind in the closed vocabulary."
  [k]
  (not (nil? (index-of k kind-list))))

(defn class-of
  "The format class number for a kind, or nil for a class-free kind."
  [k]
  (get classed k))

(defn refusal
  "Build a refusal value from its kind and fields. The class is assigned
  from the kind. A duplicate-member refusal requires its first key offset."
  [kind &opt path offset text offset-first]
  (unless (kind? kind)
    (errorf "unknown refusal kind %q" kind))
  (unless (string? text)
    (error "a refusal requires its offending text as a string"))
  (when (and (= kind :duplicate-member) (nil? offset-first))
    (error "a duplicate-member refusal requires its first key offset"))
  (def r {:kind kind
          :path path
          :offset offset
          :text text
          :class (class-of kind)})
  (if (= kind :duplicate-member)
    {:kind kind
     :path path
     :offset offset
     :text text
     :class (class-of kind)
     :offset-first offset-first}
    r))

(defn raise-refusal
  "Build a refusal value and raise it as the error payload."
  [kind &opt path offset text offset-first]
  (error (refusal kind path offset text offset-first)))

(defn refusal-kind
  "The refusal's kind keyword."
  [r]
  (get r :kind))

(defn refusal-path
  "The refusal's JSON path, or nil when its input supplies none."
  [r]
  (get r :path))

(defn refusal-offset
  "The refusal's 0-based byte offset, or nil when no parser supplied one."
  [r]
  (get r :offset))

(defn refusal-text
  "The refusal's offending content."
  [r]
  (get r :text))

(defn refusal-class
  "The refusal's format class number, or nil for a class-free kind."
  [r]
  (get r :class))

(defn refusal-offset-first
  "The duplicate member's first key offset, or nil on every other kind."
  [r]
  (get r :offset-first))

(defn refusal?
  "True when the argument is a refusal value in the closed vocabulary."
  [x]
  (and (struct? x)
       (kind? (get x :kind))
       (string? (get x :text))))
