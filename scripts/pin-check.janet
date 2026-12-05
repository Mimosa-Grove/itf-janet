#!/usr/bin/env janet
# itf-janet pin gate: re-derives the specification-set digest over specs/ and
# checks the substrate module against the published digest.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
# Prints PIN MATCH and the two digests, or PIN FAIL lines that name the drift.
# Exit 1 on any mismatch. Run from the repository root.

(def SPEC-PIN "specs-pin.txt")
(def DEPS-PIN "deps-pin.txt")
(def SPEC-DIR "specs")

(defn sh-quote
  "The string in single quotes for /bin/sh, with embedded quotes escaped."
  [s]
  (when (string/find "\0" s) (errorf "a NUL byte in the argument %q" s))
  (string "'" (string/replace-all "'" "'\\''" s) "'"))

(defn sh-capture
  "The trimmed standard output of a shell command, or an empty string when the
   command fails."
  [cmd]
  (def tmp (string "/tmp/itf-janet-pin-" (string (gensym)) "-" (string (os/clock))))
  (def rc (os/execute ["/bin/sh" "-c"
                       (string cmd " > " (sh-quote tmp) " 2>/dev/null")]))
  (def out (if (nil? (os/stat tmp)) "" (string/trim (slurp tmp))))
  (unless (nil? (os/stat tmp)) (os/rm tmp))
  (if (= rc 0) out ""))

(defn content-lines
  "The pinned lines of a pin file: comments and blank lines dropped."
  [path]
  (unless (os/stat path) (errorf "%s is missing" path))
  (def raw (string/split "\n" (string/trim (slurp path))))
  (filter |(let [l (string/trim $)]
             (and (not (empty? l)) (not (string/has-prefix? "#" l))))
          raw))

(defn tokens
  "The whitespace-separated tokens of one pin line."
  [line]
  (filter |(not (empty? $)) (string/split " " line)))

(defn digest-of-file
  "The SHA-256 of a file, measured from its bytes."
  [path]
  (def out (string/trim (sh-capture (string "sha256sum " (sh-quote path)))))
  (def hex (first (string/split " " out)))
  (unless (and (string? hex) (= 64 (length hex)))
    (errorf "sha256sum produced no digest for %s" path))
  hex)

(defn digest-of-text
  "The SHA-256 of a string, measured through a unique temporary file."
  [text]
  (def tmp (string "/tmp/itf-janet-pin-" (string (gensym)) "-" (string (os/clock))))
  (spit tmp text)
  (def hex (digest-of-file tmp))
  (os/rm tmp)
  hex)

(defn hex?
  "True when the string is 64 lowercase hexadecimal digits."
  [s]
  (and (string? s) (= 64 (length s))
       (all |(or (and (>= $ 48) (<= $ 57)) (and (>= $ 97) (<= $ 102)))
            (string/bytes s))))

(defn check-specs
  "Compare each spec file against the pin and re-derive the corpus digest."
  [pin-file spec-dir]
  (def lines (content-lines pin-file))
  (unless (>= (length lines) 2) (errorf "%s holds no pin entries" pin-file))
  (def head (tokens (first lines)))
  (unless (and (= "digest" (first head)) (hex? (get head 1)))
    (errorf "%s: line 1 must read 'digest <sha256>'" pin-file))
  (def stated (get head 1))
  (def entries (map tokens (slice lines 1)))
  (each e entries
    (unless (and (= 2 (length e)) (hex? (get e 1)))
      (errorf "%s: entry %q must read '<name> <sha256>'" pin-file (string/join e " "))))
  (var ok true)
  (def names (map first entries))
  (def measured @[])
  (if (nil? (os/stat spec-dir))
    (do
      (printf "PIN FAIL %s directory-missing" spec-dir)
      (set ok false))
    (do
      (each [name want] entries
        (def path (string spec-dir "/" name))
        (if (nil? (os/stat path))
          (do (printf "PIN FAIL %s file-missing" name)
              (array/push measured [name ""])
              (set ok false))
          (let [got (digest-of-file path)]
            (array/push measured [name got])
            (if (= got want)
              (printf "PIN %s sha256=%s ok" name want)
              (do (printf "PIN FAIL %s stated=%s measured=%s" name want got)
                  (set ok false))))))
      (each f (os/dir spec-dir)
        (unless (not (nil? (index-of f names)))
          (printf "PIN FAIL %s not-in-pin" f)
          (set ok false)))))
  # The digest covers the files the tree holds, never the pin file's own text:
  # a payload built from the stated hashes would verify itself.
  (def payload
    (string/join
      (sort (map (fn [[name got]] (string got "  " name "\n")) measured))))
  (def derived (digest-of-text payload))
  (printf "spec-set digest stated=%s derived=%s" stated derived)
  (unless (= stated derived)
    (printf "PIN FAIL spec-set digest does-not-derive")
    (set ok false))
  ok)

(defn key-values
  "A pin file of '<key> <value>' lines, as a struct."
  [path]
  (def pairs
    (seq [line :in (content-lines path)]
      (def toks (tokens line))
      (def k (keyword (first toks)))
      (def v (string/join (slice toks 1) " "))
      [k v]))
  (struct ;(mapcat identity pairs)))

(defn module-dirs
  "The module search path as a list of directories."
  []
  (def sp (dyn :syspath))
  (if (string? sp)
    (filter |(not (empty? $)) (string/split ":" sp))
    @[]))

(defn module-path
  "The first path on the module search path that holds the module, or nil."
  [module]
  (var found nil)
  (each dir (module-dirs)
    (when (nil? found)
      (def path (string dir "/" module))
      (when (not (nil? (os/stat path))) (set found path))))
  found)

(defn check-substrate
  "Compare the published substrate module against its pinned digest."
  [pin-file]
  (def kv (key-values pin-file))
  (each k [:url :tag :commit :module :sha256]
    (unless (string? (get kv k))
      (errorf "%s: no %s line" pin-file (string k))))
  (def path (module-path (get kv :module)))
  (printf "substrate tag=%s commit=%s" (get kv :tag) (get kv :commit))
  (if (nil? path)
    (do
      (printf "PIN FAIL substrate module-absent %s on %s"
              (get kv :module) (string/join (module-dirs) ":"))
      false)
    (let [got (digest-of-file path)]
      (printf "substrate digest stated=%s measured=%s" (get kv :sha256) got)
      (if (= got (get kv :sha256))
        true
        (do (printf "PIN FAIL substrate module-digest-mismatch %s" path) false)))))

(def spec-ok (check-specs SPEC-PIN SPEC-DIR))
(def deps-ok (check-substrate DEPS-PIN))
(unless (and spec-ok deps-ok) (os/exit 1))
(printf "spec-set digest %s" (get (tokens (first (content-lines SPEC-PIN))) 1))
(printf "substrate digest %s" (get (key-values DEPS-PIN) :sha256))
(print "PIN MATCH")
