# tests/smoke-value.janet - the constructor cell set for itf/value.
# Licence: AGPL-3.0-or-later (see LICENSE).
# Runs from the repository root; run_tests.sh enters it.
# Each of the eleven forms carries an accept cell and a refuse cell (the
# constructor cells), then one sweep asserts the value predicate over the
# eleven and refuses foreign shapes.
(def env (dofile "itf/value.janet"))

(defn binding-value [sym]
  (def b (get env sym))
  (if (and (table? b) (not (nil? (get b :value)))) (get b :value) b))

(def bool-value (binding-value 'bool))
(def string-value (binding-value 'string))
(def bigint-value (binding-value 'bigint-of-text))
(def list-value (binding-value 'list))
(def tuple-value (binding-value 'tuple))
(def set-value (binding-value 'set))
(def map-value (binding-value 'map))
(def record-value (binding-value 'record))
(def variant-value (binding-value 'variant))
(def unit-value (binding-value 'unit))
(def unserializable-value (binding-value 'unserializable))
(def value? (binding-value 'value?))

(def exported
  '[bool string bigint-of-text list tuple set map record variant unit
    unserializable value?])
(defn exported? [sym] (not (nil? (get env sym))))
(assert (all exported? exported)
  "itf/value does not export every constructor and the value predicate")
(printf "ok itf/value exports=%d" (length exported))

(var cells 0)
(defn cell [what pass?]
  (unless pass? (errorf "cell failed: %s" what))
  (set cells (+ cells 1))
  (printf "ok %s" what))

(defn refusal-kind [thunk]
  (def r (try (do (thunk) nil) ([e] e)))
  (if (struct? r) (get r :kind) r))

(cell "boolean accept" (= true (bool-value true)))
(cell "boolean refuse" (= :invalid-argument (refusal-kind |(bool-value 1))))

(cell "string accept" (= "abc" (string-value "abc")))
(cell "string refuse" (= :invalid-argument (refusal-kind |(string-value 1))))

(cell "bigint accept"
  (and (= {:type :bigint :text "-12"} (bigint-value "-12"))
       (= "007" (get (bigint-value "007") :text))))
(cell "bigint refuse"
  (and (= :non-decimal-integer-text (refusal-kind |(bigint-value "+12")))
       (= :non-decimal-integer-text (refusal-kind |(bigint-value "")))
       (= :non-decimal-integer-text (refusal-kind |(bigint-value 12)))))

(cell "list accept"
  (deep= {:type :list :items @[true "x"]} (list-value @[true "x"])))
(cell "list refuse"
  (and (= :invalid-argument (refusal-kind |(list-value "x")))
       (= :invalid-argument (refusal-kind |(list-value @[nil])))))

(cell "tuple accept"
  (deep= {:type :tuple :items @[true "x"]} (tuple-value @[true "x"])))
(cell "tuple refuse"
  (and (= :invalid-argument (refusal-kind |(tuple-value "x")))
       (= :invalid-argument (refusal-kind |(tuple-value @[nil])))))

(cell "set accept"
  (deep= {:type :set :items @[true "x"]} (set-value @[true "x"])))
(cell "set refuse"
  (and (= :invalid-argument (refusal-kind |(set-value "x")))
       (= :invalid-argument (refusal-kind |(set-value @[nil])))))

(cell "map accept"
  (deep= {:type :map :entries @[@[true "x"]]} (map-value @[@[true "x"]])))
(cell "map refuse"
  (and (= :map-shape (refusal-kind |(map-value @[@[true]])))
       (= :map-shape (refusal-kind |(map-value @[@[true "x" 1]])))
       (= :map-shape (refusal-kind |(map-value @[@[true nil]])))
       (= :map-shape (refusal-kind |(map-value "x")))))

(cell "record accept"
  (and (deep= {:type :record :fields @[["b" true] ["a" "x"]]}
              (record-value @[["b" true] ["a" "x"]]))
       (= :record (get (record-value @[]) :type))
       (= :record (get (record-value @[["tag" true]]) :type))
       (= :record (get (record-value @[["tag" "T"]]) :type))))
(cell "record refuse"
  (and (= :ambiguous-record-shape
          (refusal-kind |(record-value @[["tag" "UNIT"]])))
       (= :ambiguous-record-shape
          (refusal-kind |(record-value @[["tag" "T"] ["value" true]])))
       (= :ambiguous-record-shape
          (refusal-kind |(record-value @[["value" true] ["tag" "T"]])))
       (= :invalid-argument (refusal-kind |(record-value @[[1 true]])))))

(cell "variant accept"
  (deep= {:type :variant :tag "T" :value true} (variant-value "T" true)))
(cell "variant refuse"
  (and (= :invalid-argument (refusal-kind |(variant-value 1 true)))
       (= :invalid-argument (refusal-kind |(variant-value "T" nil)))
       (= :ambiguous-record-shape
          (refusal-kind |(record-value @[["tag" "T"] ["value" true]])))))

(cell "unit accept" (= {:type :unit} (unit-value)))
(cell "unit refuse"
  (and (= :ambiguous-record-shape
          (refusal-kind |(record-value @[["tag" "UNIT"]])))))

(cell "unserializable accept"
  (= {:type :unserializable :text "NaN"} (unserializable-value "NaN")))
(cell "unserializable refuse"
  (= :invalid-argument (refusal-kind |(unserializable-value 1))))

(cell "value? accepts all eleven"
  (and (value? true)
       (value? "s")
       (value? (bigint-value "0"))
       (value? (list-value @[]))
       (value? (tuple-value @[]))
       (value? (set-value @[]))
       (value? (map-value @[]))
       (value? (record-value @[]))
       (value? (variant-value "T" true))
       (value? (unit-value))
       (value? (unserializable-value "x"))))
(cell "value? refuses foreign shapes"
  (and (not (value? @[]))
       (not (value? {:type :nope}))
       (not (value? {:type :unit :extra 1}))
       (not (value? {:type :list :items @[nil]}))
       (not (value? nil))))

(printf "smoke-value cells=%d" cells)
