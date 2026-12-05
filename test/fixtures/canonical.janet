# test/fixtures/canonical.janet - the canonical fixture set (the byte identity).
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
#
# Every fixture states its wire input (`text`), the canonical bytes the
# writer emits (`bytes`), the value the first read returns (`value`) and
# the value the emitted bytes re-read to (`reread`). The bytes follow
# the writer clause: no insignificant whitespace, record fields in source
# order, `tag` before `value`, sets and map entries sorted by rendered
# form, minimal escapes and raw UTF-8. A set or a map normalises its order
# on the write, so its `reread` carries the canonical order while its
# `value` carries the source order.
#
# `surface` is :value for one expression-position value and :trace for a
# whole trace document. The families are `forms` (the eleven value
# forms), `composites` (nested containers), `regions` (the trace and
# state metadata, the loop and params positions and the extras
# flattening) and `corpus` (the producer-trace and hand-verified
# document shapes, with no acceptance-corpus row bound).

(defn big [text] {:type :bigint :text text})

# The deep composite's two forms differ only in the set order the write
# normalises: the source keeps the constructor order and the canonical form
# sorts the tuple last.
(def deep-tuple
  {:type :tuple :items @[{:type :list :items @[(big "5")]}]})
(defn deep-mix [items]
  {:type :map :entries @[@[(big "1") {:type :set :items items}]]})
(def deep-mix-source (deep-mix @[deep-tuple true]))
(def deep-mix-canonical (deep-mix @[true deep-tuple]))

(def canonical
  @[
    # ---- the eleven value forms (the form cells) --------------------------
    {:id "form-bool" :family "forms" :surface :value
     :text "true" :bytes "true"
     :value true :reread true}
    {:id "form-string" :family "forms" :surface :value
     :text "\"a\\\"b\"" :bytes "\"a\\\"b\""
     :value "a\"b" :reread "a\"b"}
    {:id "form-bigint" :family "forms" :surface :value
     :text "{\"#bigint\":\"-12\"}" :bytes "{\"#bigint\":\"-12\"}"
     :value (big "-12") :reread (big "-12")}
    {:id "form-list" :family "forms" :surface :value
     :text "[true,\"x\"]" :bytes "[true,\"x\"]"
     :value {:type :list :items @[true "x"]}
     :reread {:type :list :items @[true "x"]}}
    {:id "form-tuple" :family "forms" :surface :value
     :text "{\"#tup\":[true]}" :bytes "{\"#tup\":[true]}"
     :value {:type :tuple :items @[true]}
     :reread {:type :tuple :items @[true]}}
    {:id "form-set" :family "forms" :surface :value
     :text "{\"#set\":[\"b\",\"a\"]}" :bytes "{\"#set\":[\"a\",\"b\"]}"
     :value {:type :set :items @["b" "a"]}
     :reread {:type :set :items @["a" "b"]}}
    {:id "form-map" :family "forms" :surface :value
     :text "{\"#map\":[[\"b\",{\"#bigint\":\"2\"}],[\"a\",{\"#bigint\":\"1\"}]]}"
     :bytes "{\"#map\":[[\"a\",{\"#bigint\":\"1\"}],[\"b\",{\"#bigint\":\"2\"}]]}"
     :value {:type :map
             :entries @[@["b" (big "2")] @["a" (big "1")]]}
     :reread {:type :map
              :entries @[@["a" (big "1")] @["b" (big "2")]]}}
    {:id "form-record" :family "forms" :surface :value
     :text "{\"b\":true,\"a\":\"x\"}" :bytes "{\"b\":true,\"a\":\"x\"}"
     :value {:type :record :fields @[@["b" true] @["a" "x"]]}
     :reread {:type :record :fields @[@["b" true] @["a" "x"]]}}
    {:id "form-variant" :family "forms" :surface :value
     :text "{\"value\":true,\"tag\":\"T\"}"
     :bytes "{\"tag\":\"T\",\"value\":true}"
     :value {:type :variant :tag "T" :value true}
     :reread {:type :variant :tag "T" :value true}}
    {:id "form-unit" :family "forms" :surface :value
     :text "{\"tag\":\"UNIT\"}" :bytes "{\"tag\":\"UNIT\"}"
     :value {:type :unit} :reread {:type :unit}}
    {:id "form-unserializable" :family "forms" :surface :value
     :text "{\"#unserializable\":\"NaN\"}"
     :bytes "{\"#unserializable\":\"NaN\"}"
     :value {:type :unserializable :text "NaN"}
     :reread {:type :unserializable :text "NaN"}}

    # ---- composite shapes ------------------------------------------------
    {:id "composite-nested-record" :family "composites" :surface :value
     :text "{\"a\":{\"z\":true,\"y\":{\"b\":false}}}"
     :bytes "{\"a\":{\"z\":true,\"y\":{\"b\":false}}}"
     :value {:type :record
             :fields @[@["a"
                         {:type :record
                          :fields @[@["z" true]
                                    @["y" {:type :record
                                           :fields @[@["b" false]]}]]}]]}
     :reread {:type :record
              :fields @[@["a"
                          {:type :record
                           :fields @[@["z" true]
                                     @["y" {:type :record
                                            :fields @[@["b" false]]}]]}]]}}
    {:id "composite-set-of-maps" :family "composites" :surface :value
     :text (string "{\"#set\":[{\"#map\":[[{\"#bigint\":\"2\"},false]]},"
                   "{\"#map\":[[{\"#bigint\":\"1\"},true]]}]}")
     :bytes (string "{\"#set\":[{\"#map\":[[{\"#bigint\":\"1\"},true]]},"
                    "{\"#map\":[[{\"#bigint\":\"2\"},false]]}]}")
     :value {:type :set
             :items @[{:type :map :entries @[@[(big "2") false]]}
                      {:type :map :entries @[@[(big "1") true]]}]}
     :reread {:type :set
              :items @[{:type :map :entries @[@[(big "1") true]]}
                       {:type :map :entries @[@[(big "2") false]]}]}}
    {:id "composite-maps-of-list" :family "composites" :surface :value
     :text "{\"#map\":[[\"z\",[true]],[\"a\",[false,{\"#bigint\":\"1\"}]]]}"
     :bytes "{\"#map\":[[\"a\",[false,{\"#bigint\":\"1\"}]],[\"z\",[true]]]}"
     :value {:type :map
             :entries @[@["z" {:type :list :items @[true]}]
                        @["a" {:type :list :items @[false (big "1")]}]]}
     :reread {:type :map
              :entries @[@["a" {:type :list :items @[false (big "1")]}]
                         @["z" {:type :list :items @[true]}]]}}
    {:id "composite-deep-mix" :family "composites" :surface :value
     :text (string "{\"#map\":[[{\"#bigint\":\"1\"},{\"#set\":["
                   "{\"#tup\":[[{\"#bigint\":\"5\"}]]},true]}]]}")
     :bytes (string "{\"#map\":[[{\"#bigint\":\"1\"},{\"#set\":["
                    "true,{\"#tup\":[[{\"#bigint\":\"5\"}]]}]}]]}")
     :value deep-mix-source
     :reread deep-mix-canonical}

    # ---- the trace regions ----------------------------------------------
    {:id "region-trace-meta" :family "regions" :surface :trace
     :text (string "{\"vars\":[\"x\"],\"states\":[{\"x\":true}],"
                   "\"#meta\":{\"tool\":\"t\",\"deep\":{\"a\":[1,2]}}}")
     :bytes (string "{\"#meta\":{\"deep\":{\"a\":[1,2]},\"tool\":\"t\"},"
                    "\"states\":[{\"x\":true}],\"vars\":[\"x\"]}")
     :value {:vars @["x"]
             :states @[@{"x" true}]
             :meta @{"tool" "t" "deep" @{"a" @[1 2]}}
             :extras @{}}
     :reread {:vars @["x"]
              :states @[@{"x" true}]
              :meta @{"tool" "t" "deep" @{"a" @[1 2]}}
              :extras @{}}}
    {:id "region-state-meta" :family "regions" :surface :trace
     :text (string "{\"vars\":[\"x\"],\"states\":["
                   "{\"x\":true,\"#meta\":{\"index\":7,\"k\":\"v\"}}]}")
     :bytes (string "{\"states\":[{\"#meta\":{\"index\":7,\"k\":\"v\"},"
                    "\"x\":true}],\"vars\":[\"x\"]}")
     :value {:vars @["x"]
             :states @[@{"x" true :meta @{"index" "7" "k" "v"}}]
             :extras @{}}
     :reread {:vars @["x"]
              :states @[@{"x" true :meta @{"index" "7" "k" "v"}}]
              :extras @{}}}
    {:id "region-loop" :family "regions" :surface :trace
     :text "{\"vars\":[\"x\"],\"states\":[{\"x\":true}],\"loop\":12}"
     :bytes "{\"loop\":12,\"states\":[{\"x\":true}],\"vars\":[\"x\"]}"
     :value {:vars @["x"] :states @[@{"x" true}] :loop "12" :extras @{}}
     :reread {:vars @["x"] :states @[@{"x" true}] :loop "12" :extras @{}}}
    {:id "region-params-empty" :family "regions" :surface :trace
     :text "{\"vars\":[\"x\"],\"states\":[],\"params\":[]}"
     :bytes "{\"params\":[],\"states\":[],\"vars\":[\"x\"]}"
     :value {:vars @["x"] :states @[] :params @[] :extras @{}}
     :reread {:vars @["x"] :states @[] :params @[] :extras @{}}}
    {:id "region-params-nonempty" :family "regions" :surface :trace
     :text "{\"vars\":[\"x\"],\"states\":[{\"x\":true}],\"params\":[\"p\",\"\"]}"
     :bytes "{\"params\":[\"p\",\"\"],\"states\":[{\"x\":true}],\"vars\":[\"x\"]}"
     :value {:vars @["x"] :states @[@{"x" true}] :params @["p" ""]
             :extras @{}}
     :reread {:vars @["x"] :states @[@{"x" true}] :params @["p" ""]
              :extras @{}}}
    {:id "region-extras-flatten" :family "regions" :surface :trace
     :text (string "{\"vars\":[\"x\"],\"states\":[{\"x\":true}],"
                   "\"outside\":{\"k\":true}}")
     :bytes (string "{\"outside\":{\"k\":true},\"states\":[{\"x\":true}],"
                    "\"vars\":[\"x\"]}")
     :value {:vars @["x"] :states @[@{"x" true}]
             :extras @{"outside" @{"k" true}}}
     :reread {:vars @["x"] :states @[@{"x" true}]
              :extras @{"outside" @{"k" true}}}}
    {:id "region-absences" :family "regions" :surface :trace
     :text "{\"vars\":[\"x\"],\"states\":[{\"x\":true}]}"
     :bytes "{\"states\":[{\"x\":true}],\"vars\":[\"x\"]}"
     :value {:vars @["x"] :states @[@{"x" true}] :extras @{}}
     :reread {:vars @["x"] :states @[@{"x" true}] :extras @{}}}

    # ---- the corpus document shapes -------------------------------------
    {:id "corpus-producer-shape" :family "corpus" :surface :trace
     :text (string "{\"#meta\":{\"format\":\"ITF\",\"format-description\":"
                   "\"https://apalache-mc.org/docs/adr/015adr-trace.html\","
                   "\"source\":\"shapes/shapes.qnt\",\"status\":\"ok\","
                   "\"timestamp\":1794561478343},"
                   "\"vars\":[\"big\",\"flag\",\"l\",\"m\",\"r\",\"s\",\"t\",\"v\"],"
                   "\"states\":[{\"#meta\":{\"index\":0},"
                   "\"big\":{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"15\"},"
                   "\"c\":[{\"#bigint\":\"90\"},{\"#bigint\":\"7199254740993\"}]},"
                   "\"flag\":true,\"l\":[\"a\"],"
                   "\"m\":{\"#map\":[[{\"#bigint\":\"1\"},\"a\"]]},"
                   "\"r\":{\"a\":{\"#bigint\":\"1\"}},"
                   "\"s\":{\"#set\":[{\"#bigint\":\"2\"},{\"#bigint\":\"1\"}]},"
                   "\"t\":{\"#tup\":[true,false]},"
                   "\"v\":{\"tag\":\"Some\",\"value\":{\"#bigint\":\"3\"}}}]}")
     :bytes (string "{\"#meta\":{\"format\":\"ITF\",\"format-description\":"
                    "\"https://apalache-mc.org/docs/adr/015adr-trace.html\","
                    "\"source\":\"shapes/shapes.qnt\",\"status\":\"ok\","
                    "\"timestamp\":1794561478343},"
                    "\"states\":[{\"#meta\":{\"index\":0},"
                    "\"big\":{\"s\":{\"#bigint\":\"1\"},\"e\":{\"#bigint\":\"15\"},"
                    "\"c\":[{\"#bigint\":\"90\"},{\"#bigint\":\"7199254740993\"}]},"
                    "\"flag\":true,\"l\":[\"a\"],"
                    "\"m\":{\"#map\":[[{\"#bigint\":\"1\"},\"a\"]]},"
                    "\"r\":{\"a\":{\"#bigint\":\"1\"}},"
                    "\"s\":{\"#set\":[{\"#bigint\":\"1\"},{\"#bigint\":\"2\"}]},"
                    "\"t\":{\"#tup\":[true,false]},"
                    "\"v\":{\"tag\":\"Some\",\"value\":{\"#bigint\":\"3\"}}}],"
                    "\"vars\":[\"big\",\"flag\",\"l\",\"m\",\"r\",\"s\",\"t\",\"v\"]}")
     :value {:vars @["big" "flag" "l" "m" "r" "s" "t" "v"]
             :states @[@{"big" {:type :record
                                :fields @[@["s" (big "1")] @["e" (big "15")]
                                          @["c" {:type :list
                                                 :items @[(big "90")
                                                          (big "7199254740993")]}]]}
                         "flag" true
                         "l" {:type :list :items @["a"]}
                         "m" {:type :map :entries @[@[(big "1") "a"]]}
                         "r" {:type :record :fields @[@["a" (big "1")]]}
                         "s" {:type :set :items @[(big "2") (big "1")]}
                         "t" {:type :tuple :items @[true false]}
                         "v" {:type :variant :tag "Some" :value (big "3")}
                         :meta @{"index" "0"}}]
             :meta @{"format" "ITF"
                     "format-description"
                     "https://apalache-mc.org/docs/adr/015adr-trace.html"
                     "source" "shapes/shapes.qnt"
                     "status" "ok"
                     "timestamp" 1794561478343}
             :extras @{}}
     :reread {:vars @["big" "flag" "l" "m" "r" "s" "t" "v"]
              :states @[@{"big" {:type :record
                                 :fields @[@["s" (big "1")] @["e" (big "15")]
                                           @["c" {:type :list
                                                  :items @[(big "90")
                                                           (big "7199254740993")]}]]}
                          "flag" true
                          "l" {:type :list :items @["a"]}
                          "m" {:type :map :entries @[@[(big "1") "a"]]}
                          "r" {:type :record :fields @[@["a" (big "1")]]}
                          "s" {:type :set :items @[(big "1") (big "2")]}
                          "t" {:type :tuple :items @[true false]}
                          "v" {:type :variant :tag "Some" :value (big "3")}
                          :meta @{"index" "0"}}]
              :meta @{"format" "ITF"
                      "format-description"
                      "https://apalache-mc.org/docs/adr/015adr-trace.html"
                      "source" "shapes/shapes.qnt"
                      "status" "ok"
                      "timestamp" 1794561478343}
              :extras @{}}}
    {:id "corpus-hand-verified-shape" :family "corpus" :surface :trace
     :text (string "{\"states\":[{\"#meta\":{\"index\":0},"
                   "\"x\":{\"c\":[{\"#bigint\":\"92233\"},"
                   "{\"#bigint\":\"72036854775807\"}],"
                   "\"e\":{\"#bigint\":\"18\"},"
                   "\"s\":{\"#bigint\":\"1\"}}}],\"vars\":[\"x\"]}")
     :bytes (string "{\"states\":[{\"#meta\":{\"index\":0},"
                    "\"x\":{\"c\":[{\"#bigint\":\"92233\"},"
                    "{\"#bigint\":\"72036854775807\"}],"
                    "\"e\":{\"#bigint\":\"18\"},"
                    "\"s\":{\"#bigint\":\"1\"}}}],\"vars\":[\"x\"]}")
     :value {:vars @["x"]
             :states @[@{"x" {:type :record
                              :fields @[@["c" {:type :list
                                               :items @[(big "92233")
                                                        (big "72036854775807")]}]
                                        @["e" (big "18")]
                                        @["s" (big "1")]]}
                         :meta @{"index" "0"}}]
             :extras @{}}
     :reread {:vars @["x"]
              :states @[@{"x" {:type :record
                               :fields @[@["c" {:type :list
                                                :items @[(big "92233")
                                                         (big "72036854775807")]}]
                                         @["e" (big "18")]
                                         @["s" (big "1")]]}
                          :meta @{"index" "0"}}]
              :extras @{}}}
    ])

canonical
