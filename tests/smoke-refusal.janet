# tests/smoke-refusal.janet - the refusal cell set for itf/refusal.
# Licence: AGPL-3.0-or-later (see LICENSE).
# Runs from the repository root; run_tests.sh enters it.
# One cell per kind asserts the keyword, the class and the field model. One
# sweep asserts the vocabulary equals the pinned spec constructors. Three
# cells pin the :text model.
(def env (dofile "itf/refusal.janet"))

(defn binding-value [sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def refusal (binding-value 'refusal))
(def raise-refusal (binding-value 'raise-refusal))
(def refusal? (binding-value 'refusal?))
(def refusal-kind (binding-value 'refusal-kind))
(def refusal-path (binding-value 'refusal-path))
(def refusal-offset (binding-value 'refusal-offset))
(def refusal-text (binding-value 'refusal-text))
(def refusal-class (binding-value 'refusal-class))
(def refusal-offset-first (binding-value 'refusal-offset-first))
(def kind? (binding-value 'kind?))
(def class-of (binding-value 'class-of))
(def vocabulary (binding-value 'vocabulary))

(def exported
  '[refusal raise-refusal refusal? refusal-kind refusal-path refusal-offset
    refusal-text refusal-class refusal-offset-first kind? class-of vocabulary])
(defn exported? [sym] (not (nil? (get env sym))))
(assert (all exported? exported)
  "itf/refusal does not export every constructor, accessor and the vocabulary")
(printf "ok itf/refusal exports=%d" (length exported))

(var cells 0)
(defn cell [what pass?]
  (unless pass? (errorf "cell failed: %s" what))
  (set cells (+ cells 1))
  (printf "ok %s" what))

# The class table transcribed from the class allocation.
(def expected-class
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

(defn expected-of [k] (get expected-class k))

(def kinds (vocabulary))

(each k kinds
  (def r (refusal k "/x" 7 (string "text-" k)
                  (if (= k :duplicate-member) 1 nil)))
  (cell (string "kind " k)
    (and (refusal? r)
         (= k (refusal-kind r))
         (= (expected-of k) (refusal-class r))
         (= "/x" (refusal-path r))
         (= 7 (refusal-offset r))
         (= (string "text-" k) (refusal-text r))
         (if (= k :duplicate-member)
           (= 1 (refusal-offset-first r))
           (nil? (refusal-offset-first r))))))

(cell "kind? closes the vocabulary"
  (and (kind? :entry)
       (kind? :ambiguous-record-shape)
       (not (kind? :nope))
       (not (kind? "entry"))))

(cell "refusal refuses an unknown kind"
  (string? (try (do (refusal :nope nil nil "x") false) ([e] e))))

(cell "raise-refusal raises the shared value"
  (let [r (try (raise-refusal :entry nil nil "arg") ([e] e))]
    (and (refusal? r)
         (= :entry (refusal-kind r))
         (= "arg" (refusal-text r)))))

(cell "field model classed"
  (let [r (refusal :json-syntax "/x" 7 "t")]
    (and (= 5 (length r))
         (deep= @["class" "kind" "offset" "path" "text"]
                (sort (map string (keys r)))))))

(cell "field model duplicate"
  (let [r (refusal :duplicate-member "/x" 7 "t" 3)]
    (and (= 6 (length r))
         (deep= @["class" "kind" "offset" "offset-first" "path" "text"]
                (sort (map string (keys r)))))))

(cell "field model class-free"
  (let [r (refusal :entry nil nil "t")]
    (and (= 2 (length r))
         (nil? (refusal-class r))
         (deep= @["kind" "text"] (sort (map string (keys r)))))))

(cell "text model hash-shape member name"
  (= "a" (refusal-text (refusal :hash-shape "/a@1" 9 "a"))))

(cell "text model duplicate repeated name"
  (let [r (refusal :duplicate-member "/a@1" 9 "a" 1)]
    (and (= "a" (refusal-text r))
         (= 1 (refusal-offset-first r)))))

(cell "text model integer lexeme"
  (= "+12" (refusal-text (refusal :non-decimal-integer-text nil nil "+12"))))

# The vocabulary-equality sweep. The four pinned spec files are the model.
# Each constructor token maps to one vocabulary kind; the mapped set must
# equal the vocabulary, and each classOf clause must agree with class-of.
(def token-kind
  {"REntry" :entry
   "RJsonSyntax" :json-syntax
   "RUtf8" :invalid-utf8
   "RMaxDepth" :max-depth
   "RDuplicate" :duplicate-member
   "RNumberOutOfRange" :number-out-of-range
   "RInvalidArgument" :invalid-argument
   "RNonDecimal" :non-decimal-integer-text
   "RNonCanonical" :non-canonical-integer-text
   "RNullValue" :null-value
   "RStructural" :structural-shape
   "RUnserializableShape" :unserializable-shape
   "RAmbiguousRecord" :ambiguous-record-shape
   "RHashShape" :hash-shape
   "RHashUnknown" :hash-shape
   "RHashMulti" :hash-shape
   "RHashBesideMember" :hash-shape
   "RRecordHashField" :hash-shape
   "RBareNumber" :bare-number
   "RBadSetShape" :set-shape
   "RBadTupShape" :tuple-shape
   "RBadMapShape" :map-shape
   "RBigIntNotString" :non-decimal-integer-text
   "KJsonSyntax" :json-syntax
   "KInvalidUtf8" :invalid-utf8
   "KNonFiniteNumber" :non-finite-number
   "KCycle" :cycle
   "KNumberOutOfRange" :number-out-of-range
   "KInvalidArgument" :invalid-argument
   "KInvalidKey" :invalid-key
   "KDuplicateMember" :duplicate-member
   "KMaxDepth" :max-depth
   "KUnencodableType" :unencodable-type
   "RTraceShape" :trace-shape
   "RStateShape" :state-shape
   "RVarsName" :vars-name
   "RStateMeta" :state-meta
   "RLoopShape" :loop-shape
   "RParamsShape" :params-shape
   "RParamElement" :param-element
   "RNonDecimalText" :non-decimal-integer-text
   "RNonCanonicalText" :non-canonical-integer-text
   "WNonCanonicalText" :non-canonical-integer-text
   "WUnencodableType" :unencodable-type
   "WMapShape" :map-shape
   "WUnserializableShape" :unserializable-shape
   "WBareNumber" :bare-number})

(def class-numbers
  {"C1" 1 "C2" 2 "C4" 4 "C6" 6 "C7" 7 "C8" 8 "C9" 9 "C10" 10
   "C14" 14 "C15" 15})

(defn class-number [s]
  (cond
    (= s "NoClass") nil
    (nil? (get class-numbers s)) (errorf "unknown class token %s" s)
    (get class-numbers s)))

(defn type-tokens [text name]
  (def want (string "type " name " ="))
  (var in-block false)
  (def out @[])
  (each line (string/split "\n" text)
    (def t (string/trim line))
    (cond
      (string/has-prefix? want t)
        (set in-block true)
      in-block
        (if (string/has-prefix? "|" t)
          (let [parts (string/split " " (string/trim (string/slice t 1)))]
            (when (not (empty? parts))
              (array/push out (first parts))))
          (unless (or (empty? t) (string/has-prefix? "//" t))
            (set in-block false)))))
  out)

(defn class-clauses [text]
  (var in-block false)
  (def out @{})
  (each line (string/split "\n" text)
    (def t (string/trim line))
    (cond
      (string/has-prefix? "pure def classOf(" t)
        (set in-block true)
      in-block
        (do
          (when (string/has-prefix? "else NoClass" t)
            (set in-block false))
          (def p (string/find "== " t))
          (when (not (nil? p))
            (def close (string/find ")" t p))
            (when (not (nil? close))
              (def tok (string/trim (string/slice t (+ p 3) close)))
              (def cls (string/trim (string/slice t (+ close 1))))
              (put out tok (class-number cls)))))))
  out)

(defn set-form [xs]
  (sort (map string (distinct xs))))

# The spec-mirror sweep needs the pinned specification set, which the
# package ships. A checkout that carries it runs the sweep; a partial copy
# prints an explicit skip and the other refusal cells still run.
(def specs-present? (not (nil? (os/stat "specs/reader_refusals.qnt"))))

(if specs-present?
  (do
    (def reader-text (string (slurp "specs/reader_refusals.qnt")))
    (def value-text (string (slurp "specs/value_forms.qnt")))
    (def trace-text (string (slurp "specs/trace_structure.qnt")))
    (def write-text (string (slurp "specs/writer_determinism.qnt")))

    (def groups
      [{:text reader-text :type "Refusal" :classed true}
       {:text value-text :type "Refusal" :classed true}
       {:text value-text :type "SubKind" :classed false}
       {:text trace-text :type "Refusal" :classed true}
       {:text write-text :type "WriteRefusalKind" :classed true}])

    (var failures 0)
    (def spec-kinds @[])
    (var class-checks 0)
    (each g groups
      (def toks (type-tokens (g :text) (g :type)))
      (def clauses (if (g :classed) (class-clauses (g :text)) @{}))
      (each tok toks
        (unless (= tok "RNone")
          (def k (get token-kind tok))
          (when (nil? k)
            (set failures (+ failures 1))
            (printf "FAIL unmapped constructor %s" tok))
          (when (not (nil? k))
            (array/push spec-kinds k)
            (when (g :classed)
              (set class-checks (+ class-checks 1))
              (def want (get clauses tok))
              (def got (class-of k))
              (unless (= want got)
                (set failures (+ failures 1))
                (printf "FAIL class %s %s want=%v got=%v" tok k want got)))))))

    (unless (deep= (set-form spec-kinds) (set-form kinds))
      (set failures (+ failures 1))
      (printf "FAIL vocabulary spec=%v model=%v"
              (set-form spec-kinds) (set-form kinds)))

    (printf "SWEEP constructors=%d kinds=%d class-checks=%d failures=%d"
            (length spec-kinds) (length (distinct spec-kinds)) class-checks failures)
    (cell "vocabulary equals the pinned spec constructors"
      (= 0 failures)))

  (printf "SPEC MIRROR SKIP: the specification set is not present in this checkout; the sweep did not run"))

(cell "vocabulary is closed and complete"
  (and (= 29 (length kinds)) (all kind? kinds)))

# The class sweep. Every kind is constructed with its full field set; the
# accessors, the field set and the class allocation are checked per kind.
(var sweep-failures 0)
(var classed-count 0)
(each k kinds
  (def r (refusal k "/s" 1 (string "s-" k)
                  (if (= k :duplicate-member) 0 nil)))
  (def cls (class-of k))
  (when (not (nil? cls)) (set classed-count (+ classed-count 1)))
  (unless (and (= k (refusal-kind r))
               (= cls (refusal-class r))
               (= "/s" (refusal-path r))
               (= 1 (refusal-offset r))
               (= (string "s-" k) (refusal-text r))
               (if (= k :duplicate-member)
                 (= 0 (refusal-offset-first r))
                 (nil? (refusal-offset-first r))))
    (set sweep-failures (+ sweep-failures 1))
    (printf "FAIL field set %s" k))
  (unless (or (nil? cls) (and (number? cls) (> cls 0)))
    (set sweep-failures (+ sweep-failures 1))
    (printf "FAIL class allocation %s %v" k cls))
  (def want-keys
    (if (= k :duplicate-member)
      (if (nil? cls)
        @["kind" "offset" "offset-first" "path" "text"]
        @["class" "kind" "offset" "offset-first" "path" "text"])
      (if (nil? cls)
        @["kind" "offset" "path" "text"]
        @["class" "kind" "offset" "path" "text"])))
  (unless (deep= want-keys (sort (map string (keys r))))
    (set sweep-failures (+ sweep-failures 1))
    (printf "FAIL keys %s %v" k (sort (map string (keys r))))))

(cell "class sweep"
  (and (= 0 sweep-failures) (= 15 classed-count)))

(printf "CLASS SWEEP kinds=%d classed=%d free=%d text-cases=3 failures=%d"
        (length kinds) classed-count (- (length kinds) classed-count)
        sweep-failures)
(printf "CLASS SWEEP PASS")

(printf "smoke-refusal cells=%d" cells)
