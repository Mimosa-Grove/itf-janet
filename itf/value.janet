# itf/value - the ITF value model: the eleven forms, the validated
# constructors, the record claim and the form tags. Public module.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# Every tagged form is an immutable struct whose :type keyword names the
# form. The boolean and string forms are Janet's own values. Containers
# carry arrays, never tuples, so deep= compares them by content. A
# constructor stores the array it receives, and the caller owns that array.

(import ./refusal :as refusal)

(defn- render
  "The argument as text for a refusal payload."
  [x]
  (if (string? x) x (string/format "%q" x)))

(defn- refuse
  "Raise a construction refusal through the shared refusal model."
  [kind x]
  (refusal/raise-refusal kind nil nil (render x)))

(defn- digit-byte?
  "True when the byte is an ASCII decimal digit."
  [b]
  (and (>= b 48) (<= b 57)))

(defn- grammar-text?
  "True when text matches the ADR-015 grammar [-][0-9]+ exactly."
  [text]
  (def bs (string/bytes text))
  (def n (length bs))
  (var i 0)
  (when (and (> n 0) (= 45 (get bs 0)))
    (set i 1))
  (var ok (> n i))
  (while (and ok (< i n))
    (unless (digit-byte? (get bs i))
      (set ok false))
    (set i (+ i 1)))
  ok)

(defn- field-names
  "The field names of a validated field list."
  [fields]
  (seq [f :in fields] (get f 0)))

(defn- tag-value
  "The value of the field named tag, or nil."
  [fields]
  (var found nil)
  (each f fields
    (when (= "tag" (get f 0))
      (set found (get f 1))))
  found)

(defn- claimed-shape
  "The member set the record constructor refuses, or nil."
  [fields]
  (def names (field-names fields))
  (cond
    (and (= 1 (length fields))
         (= "tag" (first names))
         (= "UNIT" (tag-value fields)))
    "tag=UNIT"
    (and (= 2 (length fields))
         (not (nil? (index-of "tag" names)))
         (not (nil? (index-of "value" names)))
         (string? (tag-value fields)))
    "tag/value"))

(defn value?
  "True when the argument is one of the eleven ITF value forms."
  [v]
  (cond
    (boolean? v) true
    (string? v) true
    (struct? v)
    (let [t (get v :type)]
      (case t
        :bigint (and (= 2 (length v)) (string? (get v :text)))
        :list (and (= 2 (length v))
                   (array? (get v :items))
                   (all (fn [x] (value? x)) (get v :items)))
        :tuple (and (= 2 (length v))
                    (array? (get v :items))
                    (all (fn [x] (value? x)) (get v :items)))
        :set (and (= 2 (length v))
                  (array? (get v :items))
                  (all (fn [x] (value? x)) (get v :items)))
        :map (and (= 2 (length v))
                  (array? (get v :entries))
                  (all (fn [e]
                         (and (indexed? e)
                              (= 2 (length e))
                              (value? (get e 0))
                              (value? (get e 1))))
                       (get v :entries)))
        :record (and (= 2 (length v))
                     (array? (get v :fields))
                     (all (fn [f]
                            (and (indexed? f)
                                 (= 2 (length f))
                                 (string? (get f 0))
                                 (value? (get f 1))))
                          (get v :fields)))
        :variant (and (= 3 (length v))
                      (string? (get v :tag))
                      (value? (get v :value)))
        :unit (= 1 (length v))
        :unserializable (and (= 2 (length v)) (string? (get v :text)))
        false))
    false))

(defn bool
  "Construct the boolean form. Refuses a non-boolean argument."
  [b]
  (unless (boolean? b) (refuse :invalid-argument b))
  b)

(defn string
  "Construct the string form. Refuses a non-string argument."
  [s]
  (unless (string? s) (refuse :invalid-argument s))
  s)

(defn bigint-of-text
  "Construct the #bigint form; enforce [-][0-9]+, leave canonicality to the caller."
  [text]
  (unless (and (string? text) (grammar-text? text))
    (refuse :non-decimal-integer-text text))
  {:type :bigint :text text})

(defn list
  "Construct the list form from an array of values."
  [items]
  (unless (and (array? items) (all value? items))
    (refuse :invalid-argument items))
  {:type :list :items items})

(defn tuple
  "Construct the #tup form from an array of values."
  [items]
  (unless (and (array? items) (all value? items))
    (refuse :invalid-argument items))
  {:type :tuple :items items})

(defn set
  "Construct the #set form from an array of values."
  [items]
  (unless (and (array? items) (all value? items))
    (refuse :invalid-argument items))
  {:type :set :items items})

(defn map
  "Construct the #map form from [key value] pairs; a non-pair entry refuses :map-shape."
  [entries]
  (unless (and (array? entries)
               (all (fn [e]
                      (and (indexed? e)
                           (= 2 (length e))
                           (value? (get e 0))
                           (value? (get e 1))))
                    entries))
    (refuse :map-shape entries))
  {:type :map :entries entries})

(defn record
  "Construct the record form; the unit and variant sets refuse :ambiguous-record-shape."
  [fields]
  (unless (and (array? fields)
               (all (fn [f]
                      (and (indexed? f)
                           (= 2 (length f))
                           (string? (get f 0))
                           (value? (get f 1))))
                    fields))
    (refuse :invalid-argument fields))
  (when (claimed-shape fields)
    (refuse :ambiguous-record-shape
            (string/join (field-names fields) " ")))
  {:type :record :fields fields})

(defn variant
  "Construct the variant form from a string tag and a value."
  [tag value]
  (unless (string? tag) (refuse :invalid-argument tag))
  (unless (value? value) (refuse :invalid-argument value))
  {:type :variant :tag tag :value value})

(defn unit
  "Construct the unit form."
  []
  {:type :unit})

(defn unserializable
  "Construct the #unserializable form from its text."
  [text]
  (unless (string? text) (refuse :invalid-argument text))
  {:type :unserializable :text text})
