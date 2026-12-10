(ns earthmetrictime.core-test
  "Runs the whole of vectors/vectors.json through the Clojure functions."
  (:require [clojure.data.json :as json]
            [clojure.edn :as edn]
            [clojure.java.io :as io]
            [clojure.test :refer [deftest is testing]]
            [earthmetrictime.core :as emt])
  (:import (com.earthmetrictime EmtInstant)
           (java.time Instant ZoneId ZoneOffset)))

(def vectors
  (delay
    (let [path (or (System/getenv "EMT_VECTORS") "../../vectors/vectors.json")]
      (with-open [r (io/reader path :encoding "UTF-8")]
        (json/read r)))))

(defn- section [name expected]
  (let [rows (get @vectors name)]
    (is (= expected (count rows)) (str "size of section " name))
    rows))

(defn- mismatches
  "The entries of `got` (a map of label -> value) that differ from `want`."
  [got want]
  (into {} (filter (fn [[k v]] (not= v (get want k)))) got))

(deftest spec-version
  (is (= "1.0-draft5" (get @vectors "spec_version"))))

(deftest instants
  (let [rows (section "instants" 6576)
        bad  (atom [])
        n    (atom 0)]
    (doseq [r rows]
      (let [ns   (bigint (r "unix_ns"))
            e    (emt/of-unix-nanos ns)
            inst (emt/to-instant e)
            got  {"unix_ns"     (str (emt/unix-nanos e))
                  "week_year"   (emt/week-year e)
                  "day"         (emt/day e)
                  "ns_of_day"   (str (emt/ns-of-day e))
                  "weekday"     (emt/weekday e)
                  "week"        (emt/week e)
                  "quarter"     (emt/quarter e)
                  "leap_week"   (emt/leap-week? e)
                  "long_year"   (emt/long-year? e)
                  "mjd_day"     (emt/mjd-day e)
                  "date"        (emt/date inst)
                  "stamp3"      (emt/stamp inst 3)
                  "stamp5"      (emt/stamp inst)
                  "stamp9"      (emt/stamp e 9)
                  "restricted3" (emt/restricted e 3)
                  "url3"        (emt/url-form e 3)
                  "short3"      (emt/short-form e)
                  "time3"       (emt/time-alone inst)
                  "time5"       (emt/time-alone e 5)
                  "clock3"      (emt/clock e)
                  "clock5"      (emt/clock e 5)
                  "mjd0"        (emt/mjd e 0)
                  "mjd3"        (emt/mjd e 3)
                  "mjd5"        (emt/mjd inst)}
            diff (mismatches got r)
            f    (emt/fields inst)
            want-fields {:week-year (r "week_year") :day (r "day") :ns-of-day (Long/parseLong (r "ns_of_day"))
                         :weekday (r "weekday") :week (r "week") :quarter (r "quarter")
                         :leap-week? (r "leap_week") :long-year? (r "long_year") :mjd-day (r "mjd_day")}]
        (swap! n inc)
        (when (or (seq diff)
                  (not= f want-fields)
                  (contains? f :year)
                  ;; the protocol, on every platform type
                  (not= e (emt/to-emt inst))
                  (not= e (emt/to-emt (.atOffset inst (ZoneOffset/ofHoursMinutes 5 45))))
                  (not= e (emt/to-emt (.atZone inst (ZoneId/of "Pacific/Kiritimati"))))
                  (not= e (emt/emt (r "week_year") (r "day") (Long/parseLong (r "ns_of_day"))))
                  ;; 14+ digits are lossless; printing and reading give the same instant back
                  (not= e (emt/parse (emt/stamp e 14)))
                  (not= e (emt/parse (emt/mjd e 18)))
                  (not= e (emt/parse-url (emt/url-form e 18)))
                  (not= e (emt/try-parse (emt/restricted e 18)))
                  (not= e (edn/read-string {:readers {'emt emt/read-emt}} (pr-str e)))
                  (not= (r "ns_of_day") (str (emt/parse-time (emt/time-alone e 18)))))
          (swap! bad conj [(r "unix_ns") diff]))))
    (is (= 6576 @n) "every row visited, none skipped")
    (is (empty? @bad) (str (count @bad) " rows differ; first: " (first @bad)))))

(deftest java-util-date
  ;; java.util.Date holds milliseconds: checked on the rows that are whole milliseconds and in range
  (let [rows (filter #(zero? (mod (bigint (% "unix_ns")) 1000000)) (section "instants" 6576))
        ok   (filter (fn [r]
                       (let [e (emt/of-unix-nanos (bigint (r "unix_ns")))
                             d (java.util.Date/from (emt/to-instant e))]
                         (and (= e (emt/to-emt d))
                              (= e (emt/of-epoch-millis (.getTime d)))
                              (= (r "stamp5") (emt/stamp d)))))
                     rows)]
    (is (pos? (count rows)))
    (is (= (count rows) (count ok)))))

(deftest ordering
  (let [es (mapv #(emt/of-unix-nanos (bigint (% "unix_ns"))) (section "instants" 6576))]
    (is (= (mapv emt/unix-nanos (sort (shuffle es))) (vec (sort (map emt/unix-nanos es)))))
    (is (neg? (compare (first es) (last es))))
    (is (emt/before? (first es) (last es)))
    (is (emt/after? (last es) (first es)))
    (is (= (first es) (first (apply sorted-set es))))))

(deftest parse-ok
  (doseq [c (section "parse_ok" 29)]
    (is (= (bigint (c "unix_ns")) (emt/unix-nanos (emt/parse (c "input")))) (c "input"))
    (is (some? (emt/try-parse (c "input"))))))

(deftest parse-bad
  (doseq [s (section "parse_bad" 41)]
    (is (nil? (emt/try-parse s)) (pr-str s))
    (is (thrown? java.time.DateTimeException (emt/parse s)) (pr-str s)))
  (is (nil? (emt/try-parse nil)))
  (is (nil? (emt/try-parse 2026))))

(deftest parse-url-ok
  (doseq [c (section "parse_url_ok" 3)]
    (is (= (bigint (c "unix_ns")) (emt/unix-nanos (emt/parse-url (c "input")))))))

(deftest time-ok-and-bad
  (doseq [c (section "time_ok" 9)]
    (is (= (c "ns_of_day") (str (emt/parse-time (c "input")))) (c "input")))
  (doseq [s (section "time_bad" 17)]
    (is (thrown? java.time.DateTimeException (emt/parse-time s)) (pr-str s))))

(deftest years
  (doseq [y (section "years" 863)]
    (let [first-day (emt/emt (y "week_year") 0)]
      (is (= (y "start_unix_day") (.getUnixDay first-day)))
      (is (= (= 371 (y "length")) (emt/long-year? first-day))))))

(deftest plus-years
  (doseq [c (section "plus_years" 9)]
    (let [start (emt/emt (c "week_year") (c "day") 12345)
          want  (emt/emt (c "result_week_year") (c "result_day") 12345)]
      (is (= want (emt/plus-years start (c "years"))))
      (if (c "clamped")
        (is (thrown? java.time.DateTimeException (emt/plus-years start (c "years") :error)))
        (is (= want (emt/plus-years start (c "years") :error)))))))

(deftest durations
  (doseq [c (section "durations" 9)]
    (let [ns (bigint (c "ns"))]
      (is (= (c "d3") (emt/format-duration ns)))
      (is (= (c "d6") (emt/format-duration ns :d 6)))
      (is (= (c "md1") (emt/format-duration ns :md 1)))
      (is (= (c "md0") (emt/format-duration ns :md 0)))
      (is (= (c "ud0") (emt/format-duration (Long/parseLong (c "ns")) :ud 0)))))
  (is (thrown? IllegalArgumentException (emt/format-duration 1 :cd)))
  (is (thrown? IllegalArgumentException (emt/format-duration 1.5))))

(deftest duration-ok-and-bad
  (doseq [c (section "duration_ok" 17)]
    (is (= (bigint (c "ns")) (emt/parse-duration (c "input"))) (c "input")))
  (doseq [s (section "duration_bad" 20)]
    (is (thrown? java.time.DateTimeException (emt/parse-duration s)) (pr-str s))))

(deftest duration-roundtrip
  (doseq [r (section "duration_roundtrip" 200)
          [k unit digits] [["d18" :d 18] ["d14" :d 14] ["md15" :md 15] ["ud12" :ud 12] ["d6" :d 6]]]
    (let [ns (bigint (r "ns"))
          s  (r k)]
      (is (= s (emt/format-duration ns unit digits)))
      (is (= (bigint (r (str "parsed_" k))) (emt/parse-duration s)) s)
      (is (= s (emt/format-duration (emt/parse-duration s) unit digits)))
      (when (not= k "d6")
        (is (= ns (emt/parse-duration s)) s)))))

(deftest roundtrip
  (doseq [r (section "roundtrip" 407)]
    (let [e (emt/of-unix-nanos (bigint (r "unix_ns")))]
      (doseq [p [12 14 18]]
        (let [stamp  (r (str "stamp" p))
              mjd    (r (str "mjd" p))
              parsed (bigint (r (str "parsed" p)))]
          (is (= stamp (emt/stamp e p)))
          (is (= mjd (emt/mjd e p)))
          (is (= parsed (emt/unix-nanos (emt/parse stamp))) stamp)
          (is (= parsed (emt/unix-nanos (emt/parse mjd))) mjd)
          (is (= stamp (emt/stamp (emt/parse stamp) p)))))
      (is (= (r "time18") (emt/time-alone e 18)))
      (is (= (emt/ns-of-day e) (emt/parse-time (r "time18")))))))

(deftest spoken
  (doseq [r (section "spoken" 1000)]
    (is (= (r "text") (emt/spoken (r "millidays"))))
    (is (= (r "text") (emt/spoken (emt/emt 2026 346 (* (r "millidays") 86400000000))))))
  (is (thrown? IllegalArgumentException (emt/spoken 1000))))

(deftest printing-and-reading
  (let [t (emt/parse "2026@346.534")]
    (is (= "#emt \"2026@346.534000000000000000\"" (pr-str t)))
    (is (= t (read-string (pr-str t))) "the #emt tag from data_readers.clj")
    (is (= t (read-string "#emt/instant \"2026@346.534\"")))
    (is (= t #emt "2026@346.534") "a literal in source")
    (is (= {:at t} (read-string (pr-str {:at t}))))
    (is (= t (binding [*print-dup* true] (read-string (pr-str t)))))
    (is (emt/emt-instant? t))
    (is (not (emt/emt-instant? (Instant/now))))))

(deftest odds-and-ends
  (let [t (emt/parse "2026@346.534")]
    (is (= {:week-year 2026 :day 346 :ns-of-day 46137600000000 :weekday 3 :week 49 :quarter 3
            :leap-week? false :long-year? true :mjd-day 61384}
           (emt/fields t)))
    (is (= "2026@368" (emt/date (Instant/parse "2027-01-01T00:00:00Z"))) "1 January 2027 is week-year 2026")
    (is (= "2026@347" (emt/date (emt/plus-days t 1))))
    (is (= "2026@353" (emt/date (emt/plus-weeks t 1))))
    (is (= 86400000000000N (emt/nanos-between t (emt/plus-days t 1))))
    (is (= 1 (emt/nanos-between t (emt/plus-nanos t 1))))
    (is (= "five thirty-four E M T" (emt/spoken t)))
    (is (thrown? IllegalArgumentException (emt/of-unix-nanos 1.5e18)) "no floating-point instants")
    (is (thrown? IllegalArgumentException (emt/to-emt 1796906937600)) "a bare number is not an instant")
    (is (<= (Math/abs (- (.toEpochMilli (emt/to-instant (emt/now))) (System/currentTimeMillis))) 2000))))
