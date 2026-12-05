# project.janet - jpm package manifest for itf-janet.
(declare-project
  :name "itf-janet"
  :description "Read and write ITF traces with a named refusal for every breach"
  :license "AGPL-3.0-or-later"
  :version "0.1.0"
  :janet-version "1.42.1"
  :dependencies ["https://github.com/jennystats/janet-json"])

(declare-source
  :source ["itf"])
