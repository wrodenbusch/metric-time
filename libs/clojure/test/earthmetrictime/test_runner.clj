(ns earthmetrictime.test-runner
  (:require [clojure.test :as t]
            [earthmetrictime.core-test]))

(defn -main [& _]
  (let [{:keys [fail error] :as summary} (t/run-tests 'earthmetrictime.core-test)]
    (shutdown-agents)
    (System/exit (if (zero? (+ fail error)) 0 1))))
