# test/fixtures/matrix.janet - the two-sided refusal matrix (the refusal cells).
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# One row per reader refusal kind (a trigger row and a non-trigger row), one
# refused-write row per writer refusal kind and one constructor pair for the
# two construct-stage kinds. A trigger row states the input, the verdict, the
# kind, the class and the location the comparison asserts (the JSON path,
# the path prefix of a deep input or the byte offset). A non-trigger row
# states an input where the kind's condition is absent; where every value at
# the position is refused by a sibling kind, the row expects that sibling.
#
# The writer rows carry no byte offset, because no parser runs on the write
# path. The corpus rows are document shapes only: no acceptance-corpus row is
# bound and no corpus expected outcome is cited.

(defn big [text] {:type :bigint :text text})

(defn one-var [value-json]
  (string "{\"vars\":[\"x\"],\"states\":[{\"#meta\":{\"index\":0},\"x\":"
          value-json "}]}"))

(defn deep-array [n]
  (string "{\"vars\":[\"x\"],\"states\":[{\"x\":"
          (string/repeat "[" n) (string/repeat "]" n) "}]}"))

(defn nested-list [n]
  (var v (big "1"))
  (for i 0 n (set v {:type :list :items @[v]}))
  v)

(def cyclic @[])
(array/push cyclic {:type :list :items cyclic})

(def matrix
  @[
    # ---- reader trigger rows --------------------------------------------
    {:id "reader-entry" :family "reader" :side :reader :role :trigger
     :for :entry :verdict :refuse :call :read-arg :arg 123
     :expect {:kind :entry :class nil :path nil :offset nil}}
    {:id "reader-json-syntax" :family "reader" :side :reader :role :trigger
     :for :json-syntax :verdict :refuse :call :parse :text "{"
     :expect {:kind :json-syntax :class 1 :path nil :offset 1}}
    {:id "reader-invalid-utf8" :family "reader" :side :reader :role :trigger
     :for :invalid-utf8 :verdict :refuse :call :read
     :text (string "\"" (string/from-bytes 255) "\"")
     :expect {:kind :invalid-utf8 :class 14 :path nil :offset 1}}
    {:id "reader-max-depth" :family "reader" :side :reader :role :trigger
     :for :max-depth :verdict :refuse :call :read :text (deep-array 1025)
     :expect {:kind :max-depth :class nil
              :path-prefix "/states@0/0/x@0/" :offset 1050}}
    {:id "reader-duplicate-member" :family "reader" :side :reader
     :role :trigger :for :duplicate-member :verdict :refuse :call :read
     :text (one-var "{\"a\":true,\"a\":false}")
     :expect {:kind :duplicate-member :class 2
              :path "/states@0/0/x@0/a@1" :offset 59}}
    {:id "reader-number-out-of-range" :family "reader" :side :reader
     :role :trigger :for :number-out-of-range :verdict :refuse :call :read
     :text (one-var "1e400")
     :expect {:kind :number-out-of-range :class nil
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-null-value" :family "reader" :side :reader :role :trigger
     :for :null-value :verdict :refuse :call :read :text (one-var "null")
     :expect {:kind :null-value :class nil
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-bare-number" :family "reader" :side :reader :role :trigger
     :for :bare-number :verdict :refuse :call :read :text (one-var "3")
     :expect {:kind :bare-number :class 10
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-hash-shape" :family "reader" :side :reader :role :trigger
     :for :hash-shape :verdict :refuse :call :read
     :text (one-var "{\"#foo\":\"1\"}")
     :expect {:kind :hash-shape :class 9
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-set-shape" :family "reader" :side :reader :role :trigger
     :for :set-shape :verdict :refuse :call :read
     :text (one-var "{\"#set\":1}")
     :expect {:kind :set-shape :class 10
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-tuple-shape" :family "reader" :side :reader :role :trigger
     :for :tuple-shape :verdict :refuse :call :read
     :text (one-var "{\"#tup\":1}")
     :expect {:kind :tuple-shape :class 10
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-map-shape" :family "reader" :side :reader :role :trigger
     :for :map-shape :verdict :refuse :call :read
     :text (one-var "{\"#map\":[[{\"#bigint\":\"1\"}]]}")
     :expect {:kind :map-shape :class 10
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-unserializable-shape" :family "reader" :side :reader
     :role :trigger :for :unserializable-shape :verdict :refuse :call :read
     :text (one-var "{\"#unserializable\":1}")
     :expect {:kind :unserializable-shape :class nil
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-non-decimal-integer-text" :family "reader" :side :reader
     :role :trigger :for :non-decimal-integer-text :verdict :refuse
     :call :read :text (one-var "{\"#bigint\":\"+1\"}")
     :expect {:kind :non-decimal-integer-text :class nil
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-non-canonical-integer-text" :family "reader" :side :reader
     :role :trigger :for :non-canonical-integer-text :verdict :refuse
     :call :read :text (one-var "{\"#bigint\":\"007\"}")
     :expect {:kind :non-canonical-integer-text :class nil
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-structural-shape" :family "reader" :side :reader
     :role :trigger :for :structural-shape :verdict :refuse :call :read
     :text (one-var "{\"s\":true,\"e\":{\"#bigint\":\"0\"},\"c\":[]}")
     :expect {:kind :structural-shape :class nil
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-trace-shape" :family "reader" :side :reader :role :trigger
     :for :trace-shape :verdict :refuse :call :read :text "[]"
     :expect {:kind :trace-shape :class 2 :path "" :offset 0}}
    {:id "reader-vars-name" :family "reader" :side :reader :role :trigger
     :for :vars-name :verdict :refuse :call :read
     :text "{\"vars\":[],\"states\":[]}"
     :expect {:kind :vars-name :class 15 :path "/vars@0" :offset 8}}
    {:id "reader-state-shape" :family "reader" :side :reader :role :trigger
     :for :state-shape :verdict :refuse :call :read
     :text "{\"vars\":[\"x\"],\"states\":[1]}"
     :expect {:kind :state-shape :class 4 :path "/states@0/0" :offset 24}}
    {:id "reader-state-meta" :family "reader" :side :reader :role :trigger
     :for :state-meta :verdict :refuse :call :read
     :text "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":1}]}"
     :expect {:kind :state-meta :class 6
              :path "/states@0/0/#meta@0" :offset 42}}
    {:id "reader-loop-shape" :family "reader" :side :reader :role :trigger
     :for :loop-shape :verdict :refuse :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"loop\":\"p\"}"
     :expect {:kind :loop-shape :class 7 :path "/loop@0" :offset 33}}
    {:id "reader-params-shape" :family "reader" :side :reader :role :trigger
     :for :params-shape :verdict :refuse :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"params\":1}"
     :expect {:kind :params-shape :class 8 :path "/params@0" :offset 35}}
    {:id "reader-param-element" :family "reader" :side :reader :role :trigger
     :for :param-element :verdict :refuse :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"params\":[1]}"
     :expect {:kind :param-element :class 8 :path "/params@0/0" :offset 36}}

    # ---- reader non-trigger rows ----------------------------------------
    {:id "reader-nontrigger-entry" :family "reader" :side :reader
     :role :non-trigger :for :entry :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[]}"}
    {:id "reader-nontrigger-json-syntax" :family "reader" :side :reader
     :role :non-trigger :for :json-syntax :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[]}"}
    {:id "reader-nontrigger-invalid-utf8" :family "reader" :side :reader
     :role :non-trigger :for :invalid-utf8 :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"#meta\":{\"m\":\"é\"}}"}
    {:id "reader-nontrigger-max-depth" :family "reader" :side :reader
     :role :non-trigger :for :max-depth :verdict :accept :call :read
     :text (deep-array 8)}
    {:id "reader-nontrigger-duplicate-member" :family "reader" :side :reader
     :role :non-trigger :for :duplicate-member :verdict :accept :call :read
     :text (one-var "{\"a\":true,\"b\":false}")}
    {:id "reader-nontrigger-number-out-of-range" :family "reader"
     :side :reader :role :non-trigger :for :number-out-of-range
     :verdict :refuse :call :read :text (one-var "12")
     :expect {:kind :bare-number :class 10
              :path "/states@0/0/x@0" :offset 49}}
    {:id "reader-nontrigger-null-value" :family "reader" :side :reader
     :role :non-trigger :for :null-value :verdict :accept :call :read
     :text (one-var "true")}
    {:id "reader-nontrigger-bare-number" :family "reader" :side :reader
     :role :non-trigger :for :bare-number :verdict :accept :call :read
     :text (one-var "{\"#bigint\":\"3\"}")}
    {:id "reader-nontrigger-hash-shape" :family "reader" :side :reader
     :role :non-trigger :for :hash-shape :verdict :accept :call :read
     :text (one-var "{\"#tup\":[]}")}
    {:id "reader-nontrigger-set-shape" :family "reader" :side :reader
     :role :non-trigger :for :set-shape :verdict :accept :call :read
     :text (one-var "{\"#set\":[true]}")}
    {:id "reader-nontrigger-tuple-shape" :family "reader" :side :reader
     :role :non-trigger :for :tuple-shape :verdict :accept :call :read
     :text (one-var "{\"#tup\":[true]}")}
    {:id "reader-nontrigger-map-shape" :family "reader" :side :reader
     :role :non-trigger :for :map-shape :verdict :accept :call :read
     :text (one-var "{\"#map\":[[{\"#bigint\":\"1\"},true]]}")}
    {:id "reader-nontrigger-unserializable-shape" :family "reader"
     :side :reader :role :non-trigger :for :unserializable-shape
     :verdict :accept :call :read
     :text (one-var "{\"#unserializable\":\"t\"}")}
    {:id "reader-nontrigger-non-decimal-integer-text" :family "reader"
     :side :reader :role :non-trigger :for :non-decimal-integer-text
     :verdict :accept :call :read
     :text (one-var "{\"#bigint\":\"12\"}")}
    {:id "reader-nontrigger-non-canonical-integer-text" :family "reader"
     :side :reader :role :non-trigger :for :non-canonical-integer-text
     :verdict :accept :call :read
     :text (one-var "{\"#bigint\":\"0\"}")}
    {:id "reader-nontrigger-structural-shape" :family "reader" :side :reader
     :role :non-trigger :for :structural-shape :verdict :accept :call :read
     :text (one-var "{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"0\"},\"c\":[]}")}
    {:id "reader-nontrigger-trace-shape" :family "reader" :side :reader
     :role :non-trigger :for :trace-shape :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[]}"}
    {:id "reader-nontrigger-vars-name" :family "reader" :side :reader
     :role :non-trigger :for :vars-name :verdict :accept :call :read
     :text "{\"vars\":[\"x\",\"#metadata\"],\"states\":[]}"}
    {:id "reader-nontrigger-state-shape" :family "reader" :side :reader
     :role :non-trigger :for :state-shape :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[{\"x\":true}]}"}
    {:id "reader-nontrigger-state-meta" :family "reader" :side :reader
     :role :non-trigger :for :state-meta :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[{\"x\":true,\"#meta\":{\"index\":-12}}]}"}
    {:id "reader-nontrigger-loop-shape" :family "reader" :side :reader
     :role :non-trigger :for :loop-shape :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"loop\":5}"}
    {:id "reader-nontrigger-params-shape" :family "reader" :side :reader
     :role :non-trigger :for :params-shape :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"params\":[]}"}
    {:id "reader-nontrigger-param-element" :family "reader" :side :reader
     :role :non-trigger :for :param-element :verdict :accept :call :read
     :text "{\"vars\":[\"x\"],\"states\":[],\"params\":[\"\"]}"}

    # ---- corpus-shaped decode-stage rows --------------------------------
    {:id "corpus-decode-bare-number" :family "corpus" :side :reader
     :role :trigger :for :bare-number :verdict :refuse :call :read
     :text "{\"states\":[{\"#meta\":{\"index\":0},\"n\":3}],\"vars\":[\"n\"]}"
     :expect {:kind :bare-number :class 10 :path "/states@0/0/n@0"}}
    {:id "corpus-decode-duplicate" :family "corpus" :side :reader
     :role :trigger :for :duplicate-member :verdict :refuse :call :read
     :text (string "{\"states\":[{\"#meta\":{\"index\":0},"
                   "\"n\":{\"#bigint\":\"0\"},\"n\":{\"#bigint\":\"1\"}}],"
                   "\"vars\":[\"n\"]}")
     :expect {:kind :duplicate-member :class 2 :path "/states@0/0/n@1"}}

    # ---- writer refused-write rows --------------------------------------
    {:id "writer-non-canonical-integer-text" :family "writer" :side :writer
     :role :trigger :for :non-canonical-integer-text :verdict :refuse
     :call :write-value :value (big "007")
     :expect {:kind :non-canonical-integer-text :class nil :path ""
              :offset nil}}
    {:id "writer-bare-number" :family "writer" :side :writer :role :trigger
     :for :bare-number :verdict :refuse :call :write-value :value 42
     :expect {:kind :bare-number :class 10 :path "" :offset nil}}
    {:id "writer-map-shape" :family "writer" :side :writer :role :trigger
     :for :map-shape :verdict :refuse :call :write-value
     :value {:type :map :entries @[true]}
     :expect {:kind :map-shape :class 10 :path "/0" :offset nil}}
    {:id "writer-unserializable-shape" :family "writer" :side :writer
     :role :trigger :for :unserializable-shape :verdict :refuse
     :call :write-value :value {:type :unserializable :text 5}
     :expect {:kind :unserializable-shape :class nil :path "" :offset nil}}
    {:id "writer-unencodable-type" :family "writer" :side :writer
     :role :trigger :for :unencodable-type :verdict :refuse
     :call :write-value :value (string/from-bytes 255)
     :expect {:kind :unencodable-type :class nil :path "" :offset nil}}
    {:id "writer-invalid-key" :family "writer" :side :writer :role :trigger
     :for :invalid-key :verdict :refuse :call :write-value
     :value {:type :record :fields @[@["a" true] @["a" false]]}
     :expect {:kind :invalid-key :class nil :path "/a@1" :offset nil}}
    {:id "writer-invalid-key-extras" :family "writer" :side :writer
     :role :trigger :for :invalid-key :verdict :refuse :call :write
     :value {:vars @["x"] :states @[] :extras @{"vars" 1}}
     :expect {:kind :invalid-key :class nil :path "/vars@1" :offset nil}}
    {:id "writer-cycle" :family "writer" :side :writer :role :trigger
     :for :cycle :verdict :refuse :call :write-value
     :value {:type :list :items cyclic}
     :expect {:kind :cycle :class nil :path "/0" :offset nil}}
    {:id "writer-max-depth" :family "writer" :side :writer :role :trigger
     :for :max-depth :verdict :refuse :call :write-value
     :value (nested-list 1030)
     :expect {:kind :max-depth :class nil :path-prefix "/0/0/0"
              :offset nil}}
    {:id "writer-non-finite-number" :family "writer" :side :writer
     :role :trigger :for :non-finite-number :verdict :refuse :call :write
     :value {:vars @["x"] :states @[] :extras @{"n" math/inf}}
     :expect {:kind :non-finite-number :class nil :path "/n@0" :offset nil}}
    {:id "writer-non-decimal-integer-text" :family "writer" :side :writer
     :role :trigger :for :non-decimal-integer-text :verdict :refuse
     :call :write :value {:vars @["x"] :states @[] :loop "1.5"}
     :expect {:kind :non-decimal-integer-text :class nil :path "/loop@0"
              :offset nil}}
    {:id "writer-entry" :family "writer" :side :writer :role :trigger
     :for :entry :verdict :refuse :call :write :value 5
     :expect {:kind :entry :class nil :path nil :offset nil}}
    {:id "writer-trace-shape" :family "writer" :side :writer :role :trigger
     :for :trace-shape :verdict :refuse :call :write :value {:states @[]}
     :expect {:kind :trace-shape :class 2 :path "" :offset nil}}
    {:id "writer-trace-shape-state" :family "writer" :side :writer
     :role :trigger :for :trace-shape :verdict :refuse :call :write
     :value {:vars @["x"] :states @[@{}]}
     :expect {:kind :trace-shape :class 2 :path "/states@0/0" :offset nil}}
    {:id "writer-vars-name" :family "writer" :side :writer :role :trigger
     :for :vars-name :verdict :refuse :call :write
     :value {:vars @[] :states @[]}
     :expect {:kind :vars-name :class 15 :path "/vars@0" :offset nil}}
    {:id "writer-state-shape" :family "writer" :side :writer :role :trigger
     :for :state-shape :verdict :refuse :call :write
     :value {:vars @["x"] :states @[1]}
     :expect {:kind :state-shape :class 4 :path "/states@0/0" :offset nil}}
    {:id "writer-state-meta" :family "writer" :side :writer :role :trigger
     :for :state-meta :verdict :refuse :call :write
     :value {:vars @["x"] :states @[{"x" true :meta 5}]}
     :expect {:kind :state-meta :class 6 :path "/states@0/0/#meta@0"
              :offset nil}}
    {:id "writer-params-shape" :family "writer" :side :writer :role :trigger
     :for :params-shape :verdict :refuse :call :write
     :value {:vars @["x"] :states @[] :params 5}
     :expect {:kind :params-shape :class 8 :path "/params@0" :offset nil}}
    {:id "writer-param-element" :family "writer" :side :writer
     :role :trigger :for :param-element :verdict :refuse :call :write
     :value {:vars @["x"] :states @[] :params @[1]}
     :expect {:kind :param-element :class 8 :path "/params@0/0"
              :offset nil}}

    # ---- writer accepted (non-trigger) rows -----------------------------
    {:id "writer-nontrigger-non-canonical-integer-text" :family "writer"
     :side :writer :role :non-trigger :for :non-canonical-integer-text
     :verdict :accept :call :write-value :value (big "12")}
    {:id "writer-nontrigger-bare-number" :family "writer" :side :writer
     :role :non-trigger :for :bare-number :verdict :accept
     :call :write-value :value (big "1")}
    {:id "writer-nontrigger-map-shape" :family "writer" :side :writer
     :role :non-trigger :for :map-shape :verdict :accept
     :call :write-value
     :value {:type :map :entries @[@[(big "1") true]]}}
    {:id "writer-nontrigger-unserializable-shape" :family "writer"
     :side :writer :role :non-trigger :for :unserializable-shape
     :verdict :accept :call :write-value
     :value {:type :unserializable :text "NaN"}}
    {:id "writer-nontrigger-unencodable-type" :family "writer" :side :writer
     :role :non-trigger :for :unencodable-type :verdict :accept
     :call :write-value :value "héllo"}
    {:id "writer-nontrigger-invalid-key" :family "writer" :side :writer
     :role :non-trigger :for :invalid-key :verdict :accept
     :call :write-value
     :value {:type :record :fields @[@["a" true] @["b" false]]}}
    {:id "writer-nontrigger-cycle" :family "writer" :side :writer
     :role :non-trigger :for :cycle :verdict :accept
     :call :write-value :value {:type :list :items @[true]}}
    {:id "writer-nontrigger-max-depth" :family "writer" :side :writer
     :role :non-trigger :for :max-depth :verdict :accept
     :call :write-value :value (nested-list 10)}
    {:id "writer-nontrigger-non-finite-number" :family "writer"
     :side :writer :role :non-trigger :for :non-finite-number
     :verdict :accept :call :write
     :value {:vars @["x"] :states @[] :extras @{"n" 12}}}
    {:id "writer-nontrigger-non-decimal-integer-text" :family "writer"
     :side :writer :role :non-trigger :for :non-decimal-integer-text
     :verdict :accept :call :write
     :value {:vars @["x"] :states @[] :loop "12"}}
    {:id "writer-nontrigger-entry" :family "writer" :side :writer
     :role :non-trigger :for :entry :verdict :accept :call :write
     :value {:vars @["x"] :states @[]}}
    {:id "writer-nontrigger-trace-shape" :family "writer" :side :writer
     :role :non-trigger :for :trace-shape :verdict :accept :call :write
     :value {:vars @["x"] :states @[]}}
    {:id "writer-nontrigger-vars-name" :family "writer" :side :writer
     :role :non-trigger :for :vars-name :verdict :accept :call :write
     :value {:vars @["x"] :states @[]}}
    {:id "writer-nontrigger-state-shape" :family "writer" :side :writer
     :role :non-trigger :for :state-shape :verdict :accept :call :write
     :value {:vars @["x"] :states @[@{"x" true}]}}
    {:id "writer-nontrigger-state-meta" :family "writer" :side :writer
     :role :non-trigger :for :state-meta :verdict :accept :call :write
     :value {:vars @["x"] :states @[@{"x" true :meta @{"index" "0"}}]}}
    {:id "writer-nontrigger-params-shape" :family "writer" :side :writer
     :role :non-trigger :for :params-shape :verdict :accept :call :write
     :value {:vars @["x"] :states @[] :params @[]}}
    {:id "writer-nontrigger-param-element" :family "writer" :side :writer
     :role :non-trigger :for :param-element :verdict :accept :call :write
     :value {:vars @["x"] :states @[] :params @[""]}}

    # ---- constructor rows -----------------------------------------------
    {:id "construct-invalid-argument" :family "constructor"
     :side :constructor :role :trigger :for :invalid-argument
     :verdict :refuse :call :construct :constructor :bool :arg @[1]
     :expect {:kind :invalid-argument :class nil :path nil :offset nil}}
    {:id "construct-ambiguous-record-shape" :family "constructor"
     :side :constructor :role :trigger :for :ambiguous-record-shape
     :verdict :refuse :call :construct :constructor :record
     :arg @[@[@["tag" "UNIT"]]]
     :expect {:kind :ambiguous-record-shape :class nil :path nil
              :offset nil}}
    {:id "construct-nontrigger-invalid-argument" :family "constructor"
     :side :constructor :role :non-trigger :for :invalid-argument
     :verdict :accept :call :construct :constructor :bool :arg @[true]}
    {:id "construct-nontrigger-ambiguous-record-shape" :family "constructor"
     :side :constructor :role :non-trigger :for :ambiguous-record-shape
     :verdict :accept :call :construct :constructor :record
     :arg @[@[@["a" true]]]}
    ])

matrix
