# bundle/init.janet - the native bundle hooks for itf-janet.
# Licence: AGPL-3.0-or-later (see LICENSE). Why and usage: README.
(defn install
  [manifest &]
  (bundle/add manifest "itf"))

(defn check
  [&]
  (os/execute ["/bin/sh" "run_tests.sh"] :x))
