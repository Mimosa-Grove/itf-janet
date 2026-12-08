# project.janet - jpm package manifest for itf-janet.
(declare-project
  :name "itf-janet"
  :author "Phill Clarke <phill@mimosadev.org>"
  :description "Read and write ITF traces with a named refusal for every breach"
  :license "AGPL-3.0-or-later"
  :url "https://github.com/Mimosa-Grove/itf-janet"
  :repo "https://github.com/Mimosa-Grove/itf-janet"
  :version "0.2.1"
  :janet-version "1.42.1"
  :dependencies ["https://github.com/jennystats/janet-json"])

(declare-source
  :source ["itf"])
