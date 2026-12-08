#!/usr/bin/env janet
# itf-janet family-contract drift check: re-derives the family spec-set digest
# over the itf-ocaml specification set at the pinned commit and compares it
# against family-pin.txt. A missing or moved pin, a moved file or a digest
# that does not re-derive is a refusal that names the drift, never a warning.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
# Usage: janet scripts/family-pin-check.janet <itf-ocaml-root> (or
# ITF_OCAML_ROOT). Exit 0 on FAMILY PIN MATCH, 2 on a missing root argument,
# 1 on any refusal.

(def FAMILY-PIN "family-pin.txt")
(def SPEC-DIR "specs")

(defn sh-quote
  "The string in single quotes for /bin/sh, with embedded quotes escaped."
  [s]
  (when (string/find "\0" s) (errorf "a NUL byte in the argument %q" s))
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn sh-capture
  "The trimmed standard output of a shell command, or an empty string when the
   command fails. A shell that cannot start at all is a named refusal; a
   capture file that vanishes or cannot be read mid-flight counts as an empty
   capture and the caller names it."
  [cmd]
  (def tmp (string "/tmp/itf-janet-family-" (string (gensym)) "-" (string (os/clock))))
  (def rc (try
            (os/execute ["/bin/sh" "-c"
                         (string cmd " > " (sh-quote tmp) " 2>/dev/null")])
            ([err]
              (printf "FAMILY PIN FAIL shell-unavailable")
              (os/exit 1))))
  (def out (if (nil? (os/stat tmp))
             ""
             (try (string/trim (slurp tmp)) ([err] ""))))
  (try (os/rm tmp) ([err] nil))
  (if (= rc 0) out ""))

(defn digest-of-file
  "The SHA-256 of a file, measured from its bytes."
  [path]
  (def out (string/trim (sh-capture (string "sha256sum " (sh-quote path)))))
  (def hex (first (string/split " " out)))
  (unless (and (string? hex) (= 64 (length hex)))
    (printf "FAMILY PIN FAIL %s sha256-unreadable" path)
    (os/exit 1))
  hex)

(defn digest-of-text
  "The SHA-256 of a string, measured through a temporary file."
  [text]
  (def tmp (string "/tmp/itf-janet-family-" (string (gensym)) "-" (string (os/clock))))
  (try
    (spit tmp text)
    ([err]
      (printf "FAMILY PIN FAIL %s tmp-unwritable" tmp)
      (os/exit 1)))
  (def hex (digest-of-file tmp))
  (try (os/rm tmp) ([err] nil))
  hex)

(defn hex?
  "True when the string is 64 lowercase hexadecimal digits."
  [s]
  (and (string? s) (= 64 (length s))
       (all |(or (and (>= $ 48) (<= $ 57)) (and (>= $ 97) (<= $ 102)))
            (string/bytes s))))

(defn content-lines
  "The pinned lines of a pin file: comments and blank lines dropped. The pin
   must be a readable regular file whose text carries no NUL byte."
  [path]
  (def st (os/stat path))
  (unless st
    (printf "FAMILY PIN FAIL %s pin-missing" FAMILY-PIN)
    (os/exit 1))
  (unless (= :file (get st :mode))
    (printf "FAMILY PIN FAIL %s not-a-file" FAMILY-PIN)
    (os/exit 1))
  (def text
    (try
      (string (slurp path))
      ([err]
        (printf "FAMILY PIN FAIL %s pin-unreadable" FAMILY-PIN)
        (os/exit 1))))
  (when (string/find "\0" text)
    (printf "FAMILY PIN FAIL %s nul-byte" FAMILY-PIN)
    (os/exit 1))
  (filter |(let [l (string/trim $)]
             (and (not (empty? l)) (not (string/has-prefix? "#" l))))
          (string/split "\n" (string/trim text))))

(defn tokens
  "The whitespace-separated tokens of one pin line."
  [line]
  (filter |(not (empty? $)) (string/split " " line)))

(defn key-values
  "The '<key> <value>' lines of a pin file, as a struct."
  [lines]
  (struct ;(mapcat (fn [line]
                     (def toks (tokens line))
                     [(keyword (first toks))
                      (string/join (slice toks 1) " ")])
                   lines)))

(def KEY-LINES [:url :tag :commit :tree :digest])

(defn parse-pin
  "The header keys and the '<sha256>  <name>' file rows of the family pin."
  [pin-file]
  (def lines (content-lines pin-file))
  (unless (>= (length lines) 6)
    (printf "FAMILY PIN FAIL %s pin-shape" pin-file)
    (os/exit 1))
  (def rows
    (seq [line :in lines
          :let [toks (tokens line)]
          :when (and (= 2 (length toks)) (hex? (get toks 0)))]
      [(get toks 1) (get toks 0)]))
  (unless (not (empty? rows))
    (printf "FAMILY PIN FAIL %s row-count=0" pin-file)
    (os/exit 1))
  (def header
    (key-values (filter |(not (nil? (index-of (keyword (first (tokens $))) KEY-LINES)))
                        lines)))
  (each k KEY-LINES
    (unless (string? (get header k))
      (printf "FAMILY PIN FAIL %s no-%s-line" pin-file (string k))
      (os/exit 1)))
  [header rows])

(defn family-root
  "The itf-ocaml checkout root from argv or ITF_OCAML_ROOT."
  []
  (def args (slice (dyn *args*) 1))
  (if (not (empty? args))
    (get args 0)
    (get (os/environ) "ITF_OCAML_ROOT")))

(def [header rows] (parse-pin FAMILY-PIN))

(def root (family-root))
(when (or (nil? root) (empty? root))
  (printf "USAGE: janet scripts/family-pin-check.janet <itf-ocaml-root> (or ITF_OCAML_ROOT)")
  (os/exit 2))
(unless (os/stat root)
  (printf "FAMILY PIN FAIL root-missing %s" root)
  (os/exit 1))
(def commit (get header :commit))
(unless (>= (length commit) 7)
  (printf "FAMILY PIN FAIL %s short-commit" FAMILY-PIN)
  (os/exit 1))
(printf "family %s at %s" (get header :tag) (string/slice commit 0 7))

(defn refuse [msg] (printf "FAMILY PIN FAIL %s" msg) (os/exit 1))

# The binding is the specification set at the pinned commit: a checkout whose
# HEAD differs is not the tree the pin binds.
(def head (sh-capture (string "git -C " (sh-quote root) " rev-parse HEAD")))
(unless (= head (get header :commit))
  (refuse (string "head=" (if (empty? head) "unknown" head)
                  " pinned=" (get header :commit))))

(def spec-dir (string root "/" SPEC-DIR))
(def dir-st (os/stat spec-dir))
(unless dir-st
  (refuse (string SPEC-DIR " directory-missing " root)))
(unless (= :directory (get dir-st :mode))
  (refuse (string SPEC-DIR " not-a-directory " root)))

# Per-file rows, then the set: the digest covers the files the pin holds,
# never the pin file's own text.
(var ok true)
(def names (map first rows))
(def measured @[])
(each [name want] rows
  (def path (string spec-dir "/" name))
  (def st (os/stat path))
  (cond
    (nil? st)
    (do (printf "FAMILY PIN FAIL %s file-missing" name)
        (set ok false))
    (not= :file (get st :mode))
    (do (printf "FAMILY PIN FAIL %s not-a-file" name)
        (set ok false))
    (let [got (digest-of-file path)]
      (array/push measured [name got])
      (if (= got want)
        (printf "FAMILY PIN %s sha256=%s ok" name want)
        (do (printf "FAMILY PIN FAIL %s stated=%s measured=%s" name want got)
            (set ok false))))))
(each f (try
          (os/dir spec-dir)
          ([err]
            (printf "FAMILY PIN FAIL %s directory-unreadable %s" SPEC-DIR root)
            (os/exit 1)))
  (when (nil? (index-of f names))
    (printf "FAMILY PIN FAIL %s not-in-pin" f)
    (set ok false)))

(def payload
  (string/join
    (sort (map (fn [[name got]] (string got "  " name "\n")) measured))))
(def derived (digest-of-text payload))
(printf "family digest stated=%s derived=%s" (get header :digest) derived)
(unless (= derived (get header :digest))
  (printf "FAMILY PIN FAIL family digest does-not-derive")
  (set ok false))

(unless ok (os/exit 1))
(print "FAMILY PIN MATCH")
