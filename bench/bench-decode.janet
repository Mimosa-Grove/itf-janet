# bench/bench-decode.janet - the decode and budget-callback cost per node.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README and
# docs/benchmarks.md.
#
# The bench builds two inputs: a golden trace that carries every value form
# in every state, and one composite trace whose single variable is a map of
# many entries. It reads each input once with a counting budget callback for
# the node count, then times the plain read and the budget read over a fixed
# number of runs and reports the best wall time per node.

(import ../itf/reader :as reader)

(def args (slice (dyn *args*) 1))

(defn arg-or [i d]
  (def v (get args i))
  (if (nil? v) d (scan-number v)))

(def states (arg-or 0 2000))
(def runs (arg-or 1 5))
(def entries (arg-or 2 20000))

(def vars "[\"b\",\"s\",\"i\",\"l\",\"t\",\"st\",\"m\",\"r\",\"v\",\"u\",\"z\"]")

(defn state-text [i]
  (string
    "{\"#meta\":{\"index\":" i "},\"b\":true,\"s\":\"x\","
    "\"i\":{\"#bigint\":\"1\"},\"l\":[true,false],"
    "\"t\":{\"#tup\":[true]},"
    "\"st\":{\"#set\":[{\"#bigint\":\"1\"},{\"#bigint\":\"2\"}]},"
    "\"m\":{\"#map\":[[{\"#bigint\":\"1\"},true]]},"
    "\"r\":{\"a\":true,\"b\":false},"
    "\"v\":{\"tag\":\"T\",\"value\":true},"
    "\"u\":{\"tag\":\"UNIT\"},"
    "\"z\":{\"#unserializable\":\"NaN\"}}"))

(defn golden-bytes []
  (def b (buffer "{\"vars\":" vars ",\"states\":["))
  (for i 0 states
    (when (> i 0) (buffer/push-string b ","))
    (buffer/push-string b (state-text i)))
  (buffer/push-string b "]}"))

(defn composite-bytes []
  (def b (buffer "{\"vars\":[\"m\"],\"states\":[{\"m\":{\"#map\":["))
  (for i 0 entries
    (when (> i 0) (buffer/push-string b ","))
    (buffer/push-string b
      (string "[\"k" i "\",[true,false,{\"#bigint\":\"0\"}]]")))
  (buffer/push-string b "]}}]}"))

(defn count-nodes [bytes]
  (var seen 0)
  (def out (reader/read bytes (fn [count node] (set seen count) :continue)))
  (unless (= :ok (get out :status))
    (errorf "the counting read did not complete: %v" (get out :status)))
  seen)

(defn best-time [f n]
  (var best 1e18)
  (for i 0 n
    (def t0 (os/clock))
    (def out (f))
    (def dt (- (os/clock) t0))
    (unless (= :ok (get out :status))
      (errorf "a timed read did not complete: %v" (get out :status)))
    (when (< dt best) (set best dt)))
  best)

(def continue-cb (fn [count node] :continue))

(defn report [name bytes]
  (def nodes (count-nodes bytes))
  (def plain (best-time (fn [] (reader/read bytes)) runs))
  (def with-cb (best-time (fn [] (reader/read bytes continue-cb)) runs))
  (def per-node (* 1e9 (/ plain nodes)))
  (def per-node-cb (* 1e9 (/ with-cb nodes)))
  (def callback (* 1e9 (/ (- with-cb plain) nodes)))
  (printf "%s nodes=%d best-plain=%.6fs best-budget=%.6fs"
          name nodes plain with-cb)
  (printf "%s decode-ns-per-node=%.2f budget-ns-per-node=%.2f callback-ns-per-node=%.2f"
          name per-node per-node-cb callback)
  {:label name :nodes nodes :plain per-node :budget per-node-cb
   :callback callback :best-plain plain :best-budget with-cb})

(defn proc-field [path prefix]
  (try
    (do
      (def text (string (slurp path)))
      (var value "unknown")
      (each line (string/split "\n" text)
        (when (string/has-prefix? prefix line)
          (when (= value "unknown")
            (set value (string/trim (last (string/split ":" line)))))))
      value)
    ([_] "unknown")))

(def cpu-line (proc-field "/proc/cpuinfo" "model name"))
(def mem-line (proc-field "/proc/meminfo" "MemTotal"))

(printf "machine cpu=%s cores=%d memory=%s os=%s"
        cpu-line (os/cpu-count) mem-line (os/which))
(printf "janet %s runs=%d" janet/version runs)
(def g (golden-bytes))
(def c (composite-bytes))
(def r1 (report "golden" g))
(def r2 (report "composite" c))
(printf "BENCH states=%d entries=%d runs=%d" states entries runs)
(printf "BENCH golden-nodes=%d composite-nodes=%d" (r1 :nodes) (r2 :nodes))
(print "BENCH DONE")
