#!/usr/bin/env janet
# Named-refusal regression cells for the family check: every reachable error
# path refuses with a named FAMILY PIN FAIL line and exit 1, never an uncaught
# error. Root-perturbing cases run against a fresh scratch copy of the named
# root; pin-perturbing cases run against a scratch copy of this repo, so the
# working tree is never touched. Licence: AGPL-3.0-or-later (see LICENSE).
# Why and usage: README.
# Usage: janet scripts/family-refusal-probes.janet <itf-ocaml-root> (or
# ITF_OCAML_ROOT). Exit 0 on every cell as expected, 2 on a missing root
# argument, 1 on any deviation.

(defn sh-quote
  "The string in single quotes for /bin/sh, with embedded quotes escaped."
  [s]
  (when (string/find "\0" s) (errorf "a NUL byte in the argument %q" s))
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn sh
  "Run a shell command; a non-zero exit raises."
  [cmd]
  (unless (= 0 (os/execute ["/bin/sh" "-c" cmd]))
    (errorf "shell command failed: %s" cmd)))

(defn scratch-name
  "A fresh scratch path under /tmp."
  []
  (string "/tmp/itf-janet-family-refusal-" (string (gensym)) "-" (string (os/clock))))

(defn root-arg
  "The itf-ocaml checkout root from argv or ITF_OCAML_ROOT."
  []
  (def args (slice (dyn *args*) 1))
  (if (not (empty? args))
    (get args 0)
    (get (os/environ) "ITF_OCAML_ROOT")))

(defn first-pinned-name
  "The file name of the pin's first '<sha256>  <name>' row."
  [pin-path]
  (var name nil)
  (each l (string/split "\n" (string (slurp pin-path)))
    (when (nil? name)
      (def toks (filter |(not (empty? $)) (string/split " " l)))
      (when (and (= 2 (length toks)) (= 64 (length (get toks 0))))
        (set name (get toks 1)))))
  name)

# The repo root: the parent of this script's directory. The family check
# reads family-pin.txt from the working directory, so every run anchors there.
# dyn :current-file is relative when the suite invokes this cell, so the
# relative form resolves against the working directory.
(def script-file (string (dyn :current-file)))
(def repo-root
  (if (string/has-prefix? "/" script-file)
    (string/slice script-file 0 (- (length script-file) (length "scripts/family-refusal-probes.janet")))
    (string (os/cwd) "/")))

(defn check-run
  "One family check run from the working directory `cwd` against the root
   copy at `tmp-root`: [rc output]."
  [cwd tmp-root]
  (def out (scratch-name))
  (def rc (os/execute ["/bin/sh" "-c"
                       (string "cd " (sh-quote cwd)
                               " && janet scripts/family-pin-check.janet "
                               (sh-quote tmp-root)
                               " > " (sh-quote out) " 2>&1")]))
  (def text (string (slurp out)))
  (os/rm out)
  [rc text])

(defn fresh-copy
  "A scratch copy of the named root."
  [root]
  (def tmp (scratch-name))
  (sh (string "cp -a " (sh-quote root) " " (sh-quote tmp)))
  tmp)

(defn scratch-pkg
  "A scratch copy of this repo's tree, without .git, for pin perturbations."
  []
  (def tmp (scratch-name))
  (sh (string "cp -a " (sh-quote repo-root) " " (sh-quote tmp)
              " && rm -rf " (sh-quote (string tmp "/.git"))
              " " (sh-quote (string tmp "/_build"))
              " " (sh-quote (string tmp "/gate-state"))))
  tmp)

(var fails 0)

(defn record
  [nm ok]
  (unless ok (++ fails))
  (printf "FAMILY REFUSAL %s %s" nm (if ok "ok" "DEVIATION")))

(defn clean
  [tmp]
  (when (os/stat tmp) (sh (string "rm -rf " (sh-quote tmp)))))

# The root argument, checked once up front.
(def root (root-arg))
(when (or (nil? root) (empty? root))
  (printf "USAGE: janet scripts/family-refusal-probes.janet <itf-ocaml-root> (or ITF_OCAML_ROOT)")
  (os/exit 2))

# Cell A: specs is a regular file. Named refusal, exit 1, no stack trace.
(def tmp-a (fresh-copy root))
(sh (string "cd " (sh-quote tmp-a) " && mv specs specs.bak && touch specs"))
(def [rc-a out-a] (check-run repo-root tmp-a))
(clean tmp-a)
(def named-a (truthy? (string/find "FAMILY PIN FAIL specs not-a-directory" out-a)))
(def uncaught-a (truthy? (string/find "error:" out-a)))
(printf "cell A specs-not-a-directory rc=%d named=%s uncaught=%s"
        rc-a (string named-a) (string uncaught-a))
(record "A" (and (= rc-a 1) named-a (not uncaught-a)))

# Cell B: a pinned spec file is unreadable. Named refusal, exit 1, no stack
# trace. The probe file is the pin's first row, read from the repo's pin.
(def pin-name (first-pinned-name (string repo-root "family-pin.txt")))
(unless pin-name
  (printf "FAMILY REFUSAL: the pin file carries no row")
  (os/exit 1))
(def tmp-b (fresh-copy root))
(sh (string "chmod 000 " (sh-quote (string tmp-b "/specs/" pin-name))))
(def [rc-b out-b] (check-run repo-root tmp-b))
(clean tmp-b)
(def named-b (truthy? (string/find (string pin-name " sha256-unreadable") out-b)))
(def uncaught-b (truthy? (string/find "error:" out-b)))
(printf "cell B %s-unreadable rc=%d named=%s uncaught=%s"
        pin-name rc-b (string named-b) (string uncaught-b))
(record "B" (and (= rc-b 1) named-b (not uncaught-b)))

# Cell S1: the pin file itself is a directory. Named refusal, exit 1, no
# stack trace.
(def tmp-s1 (scratch-pkg))
(sh (string "cd " (sh-quote tmp-s1)
            " && mv family-pin.txt family-pin.bak && mkdir family-pin.txt"))
(def [rc-s1 out-s1] (check-run tmp-s1 root))
(clean tmp-s1)
(def named-s1 (truthy? (string/find "FAMILY PIN FAIL family-pin.txt not-a-file" out-s1)))
(def uncaught-s1 (truthy? (string/find "error:" out-s1)))
(printf "cell S1 pin-is-directory rc=%d named=%s uncaught=%s"
        rc-s1 (string named-s1) (string uncaught-s1))
(record "S1" (and (= rc-s1 1) named-s1 (not uncaught-s1)))

# Cell S2: the pin header carries a commit value shorter than seven
# characters. Named refusal, exit 1, no stack trace.
(def tmp-s2 (scratch-pkg))
(def pin-s2 (string (slurp (string tmp-s2 "/family-pin.txt"))))
(spit (string tmp-s2 "/family-pin.txt")
      (string/join (map |(if (string/has-prefix? "commit " $) "commit abc" $)
                       (string/split "\n" pin-s2))
                   "\n"))
(def [rc-s2 out-s2] (check-run tmp-s2 root))
(clean tmp-s2)
(def named-s2 (truthy? (string/find "FAMILY PIN FAIL family-pin.txt short-commit" out-s2)))
(def uncaught-s2 (truthy? (string/find "error:" out-s2)))
(printf "cell S2 short-commit rc=%d named=%s uncaught=%s"
        rc-s2 (string named-s2) (string uncaught-s2))
(record "S2" (and (= rc-s2 1) named-s2 (not uncaught-s2)))

# Cell D: the pin file is unreadable. Named refusal, exit 1, no stack trace.
(def tmp-d (scratch-pkg))
(sh (string "chmod 000 " (sh-quote (string tmp-d "/family-pin.txt"))))
(def [rc-d out-d] (check-run tmp-d root))
(clean tmp-d)
(def named-d (truthy? (string/find "FAMILY PIN FAIL family-pin.txt pin-unreadable" out-d)))
(def uncaught-d (truthy? (string/find "error:" out-d)))
(printf "cell D pin-unreadable rc=%d named=%s uncaught=%s"
        rc-d (string named-d) (string uncaught-d))
(record "D" (and (= rc-d 1) named-d (not uncaught-d)))

# Cell E: the pin carries a NUL byte in a row name. Named refusal, exit 1,
# no stack trace.
(defn nul-mutate
  "The pin text with the first row's file name carrying a NUL byte."
  [text]
  (var hit false)
  (string/join
    (map (fn [l]
           (def toks (filter |(not (empty? $)) (string/split " " l)))
           (if (and (not hit) (= 2 (length toks)) (= 64 (length (get toks 0))))
             (do (set hit true)
                 (string (get toks 0) "  " (get toks 1) "\0junk"))
             l))
         (string/split "\n" text))
    "\n"))
(def tmp-e (scratch-pkg))
(def pin-e (string (slurp (string tmp-e "/family-pin.txt"))))
(spit (string tmp-e "/family-pin.txt") (nul-mutate pin-e))
(def [rc-e out-e] (check-run tmp-e root))
(clean tmp-e)
(def named-e (truthy? (string/find "FAMILY PIN FAIL family-pin.txt nul-byte" out-e)))
(def uncaught-e (truthy? (string/find "error:" out-e)))
(printf "cell E nul-byte rc=%d named=%s uncaught=%s"
        rc-e (string named-e) (string uncaught-e))
(record "E" (and (= rc-e 1) named-e (not uncaught-e)))

# Cell F: the specs directory is unreadable. The rows refuse file-missing and
# the directory scan refuses directory-unreadable; exit 1, no stack trace.
(def tmp-f (fresh-copy root))
(sh (string "chmod 000 " (sh-quote (string tmp-f "/specs"))))
(def [rc-f out-f] (check-run repo-root tmp-f))
(sh (string "chmod 755 " (sh-quote (string tmp-f "/specs"))))
(clean tmp-f)
(def named-f (truthy? (string/find "FAMILY PIN FAIL specs directory-unreadable" out-f)))
(def uncaught-f (truthy? (string/find "error:" out-f)))
(printf "cell F specs-directory-unreadable rc=%d named=%s uncaught=%s"
        rc-f (string named-f) (string uncaught-f))
(record "F" (and (= rc-f 1) named-f (not uncaught-f)))

# Cell C: the unperturbed root still matches. Control for every copy.
(def tmp-c (fresh-copy root))
(def [rc-c out-c] (check-run repo-root tmp-c))
(clean tmp-c)
(printf "cell C control rc=%d match=%s" rc-c
        (string (truthy? (string/find "FAMILY PIN MATCH" out-c))))
(record "C" (and (= rc-c 0) (truthy? (string/find "FAMILY PIN MATCH" out-c))))

(if (= fails 0)
  (do (print "FAMILY REFUSAL PROBES: pass") (os/exit 0))
  (do (print "FAMILY REFUSAL PROBES: fail") (os/exit 1)))
