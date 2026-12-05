# tests/smoke-floor.janet - the Janet version floor: 1.42.1.
# Licence: AGPL-3.0-or-later (see LICENSE).
# Runs from the repository root; run_tests.sh enters it.
(def floor [1 42 1])
(def parts (map scan-number (string/split "." janet/version)))

(defn at-least? [got need]
  (var verdict nil)
  (var i 0)
  (while (and (nil? verdict) (< i (length need)))
    (def a (get got i))
    (def b (get need i))
    (cond
      (or (nil? a) (not (number? a))) (set verdict false)
      (> a b) (set verdict true)
      (< a b) (set verdict false)
      (set i (+ i 1))))
  (or (nil? verdict) verdict))

(assert (at-least? parts floor)
  (string "janet " janet/version " is below the 1.42.1 floor"))
(printf "ok janet %s at or above 1.42.1" janet/version)
