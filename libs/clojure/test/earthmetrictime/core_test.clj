(ns earthmetrictime.core-test
  "Runs the whole of vectors/vectors.json through the Clojure functions."
  (:require [clojure.data.json :as json]
            [clojure.edn :as edn]
            [clojure.java.io :as io]
            [clojure.test :refer [deftest is testing]]
            [earthmetrictime.core :as emt])
  (:import (org.earthmetrictime EmtInstant)
           (java.time DayOfWeek Instant ZoneId ZoneOffset)))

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
  (is (= "1.0-draft7" (get @vectors "spec_version"))))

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
                  (not= e (edn/read-string {:readers emt/data-readers} (pr-str e)))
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
  (is (thrown? IllegalArgumentException (emt/format-duration 1 :xd)))
  (is (thrown? IllegalArgumentException (emt/format-duration 1.5))))

(deftest duration-ok-and-bad
  (doseq [c (section "duration_ok" 27)]
    (is (= (bigint (c "ns")) (emt/parse-duration (c "input"))) (c "input")))
  (doseq [s (section "duration_bad" 26)]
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
    (is (= "#emt/instant \"2026@346.534000000000000000\"" (pr-str t)))
    (is (= t (read-string (pr-str t))) "the #emt/instant tag from data_readers.clj")
    (is (= t (read-string "#emt/instant \"2026@346.534\"")))
    (is (= t #emt/instant "2026@346.534") "a literal in source")
    (is (= t (edn/read-string {:readers emt/data-readers} (pr-str t))) "clojure.edn with emt/data-readers")
    (is (not (contains? *data-readers* 'emt)) "the unqualified tag is not registered")
    (is (thrown? Exception (read-string "#emt \"2026@346.534\"")) "no unqualified #emt")
    (let [e (try (read-string "#emt/instant 2026") nil (catch Exception e e))]
      (is (= {:tag 'emt/instant :value 2026} (some ex-data (take-while some? (iterate ex-cause e))))
          "a non-string literal names the tag"))
    (is (= {:at t} (read-string (pr-str {:at t}))))
    (is (= t (binding [*print-dup* true] (read-string (pr-str t)))))
    (is (emt/emt-instant? t))
    (is (not (emt/emt-instant? (Instant/now))))))

;; ---------------------------------------------------------------------------
;; draft 6: labels, dates in words, recurrences
;; ---------------------------------------------------------------------------

(def ^:private word-keys ["day" "quarter" "season" "year" "week" "display"])

(deftest words
  (let [bad (atom [])
        n   (atom 0)]
    (doseq [r (section "words" 377)]
      (let [y    (r "week_year")
            d    (+ (* 7 (dec (r "iso_week"))) (dec (r "iso_weekday")))
            e    (emt/emt y d)
            got  (merge {"iso_week"        (emt/iso-week e)
                         "iso_weekday"     (emt/iso-weekday e)
                         "quarter_number"  (emt/quarter-number e)
                         "week_of_quarter" (emt/week-of-quarter e)
                         "weekday_name"    (emt/weekday-name e)
                         "leap_week"       (emt/leap-week? e)
                         "week_year"       (emt/week-year e)}
                        (into {} (map (fn [k] [k (emt/words e (keyword k))])) word-keys))
            lbl  (emt/labels e)
            back (into {} (for [k word-keys :when (not= k "display")]
                            [k (= e (emt/parse-words (r k)) (emt/try-parse-words (r k)))]))
            autumn (let [s (r "season")]
                     (or (not (.contains ^String s " Fall "))
                         (= e (emt/parse-words (.replace ^String s " Fall " " Autumn ")))))]
        (swap! n inc)
        (when-not (and (empty? (mismatches got r))
                       (= (dissoc lbl :moon :day-of-moon) {:iso-week (r "iso_week") :iso-weekday (r "iso_weekday")
                               :quarter-number (r "quarter_number") :week-of-quarter (r "week_of_quarter")
                               :weekday-name (r "weekday_name") :leap-week? (r "leap_week")})
                       (= (r "quarter") (emt/words e))
                       (every? true? (vals back))
                       autumn
                       (= (DayOfWeek/of (r "iso_weekday")) (DayOfWeek/of (int (emt/iso-weekday e)))))
          (swap! bad conj [y d (mismatches got r) back]))))
    (is (= 377 @n))
    (is (empty? @bad) (str "first mismatches: " (take 3 @bad)))))

(deftest words-bad
  (doseq [s (section "words_bad" 17)]
    (is (nil? (emt/try-parse-words s)) s)
    (is (thrown? java.time.format.DateTimeParseException (emt/parse-words s)) s))
  (is (nil? (emt/try-parse-words nil)))
  (is (nil? (emt/try-parse-words 2026)))
  (is (thrown? IllegalArgumentException (emt/words (emt/emt 2026 0) :fortnight))))

(deftest recurrences
  (doseq [r (section "recur_quarter" 60)]
    (is (= (r "day") (emt/nth-weekday-of-quarter (r "week_year") (r "quarter_number") (r "n") (r "iso_weekday"))) (pr-str r))
    (is (= (r "day") (emt/nth-weekday-of-quarter (r "week_year") (r "quarter_number") (r "n")
                                                 (DayOfWeek/of (int (r "iso_weekday")))))))
  (doseq [r (section "recur_year" 25)]
    (is (= (r "day") (emt/nth-weekday-of-year (r "week_year") (r "n") (r "iso_weekday"))) (pr-str r)))
  (doseq [r (section "next_quarterly" 60)]
    (is (= (bigint (r "next_unix_ns"))
           (emt/unix-nanos (emt/next-quarterly (emt/of-unix-nanos (bigint (r "after_unix_ns"))) (r "n") (r "iso_weekday"))))
        (pr-str r)))
  (is (= [14 105 196 287] (mapv #(emt/nth-weekday-of-quarter 2031 % 3 DayOfWeek/MONDAY) [1 2 3 4])))
  (is (thrown? java.time.DateTimeException (emt/nth-weekday-of-quarter 2026 1 14 1)))
  (is (thrown? IllegalArgumentException (emt/nth-weekday-of-quarter 2026 1 1.0 1))))

(deftest labels-and-display
  (let [t (emt/parse "2026@346.534")]
    (is (= {:iso-week 50 :iso-weekday 4 :quarter-number 4 :week-of-quarter 11 :moon 13 :day-of-moon 11
            :weekday-name "Thursday" :leap-week? false}
           (emt/labels t)))
    (is (= "Thursday · week 50 · Q4" (emt/words t :display)))
    (is (= "the 11th Thursday of Q4 2026" (emt/words t)))
    (is (= {:quarter-number nil :week-of-quarter nil :leap-week? true}
           (select-keys (emt/labels (emt/emt 2026 370)) [:quarter-number :week-of-quarter :leap-week?])))))

;; ---------------------------------------------------------------------------
;; review fixes (2026-12-10)
;; ---------------------------------------------------------------------------

(deftest floats-are-refused
  ;; B2: a double used to be truncated silently; every integer argument now refuses it.
  (let [t (emt/parse "2026@346.534")
        calls {"emt year"        #(emt/emt 2026.7 1)
               "emt day"         #(emt/emt 2026 1.9)
               "emt ns"          #(emt/emt 2026 346 4.6e13)
               "of-epoch-millis" #(emt/of-epoch-millis 1.5)
               "of-mjd-day"      #(emt/of-mjd-day 61384.5)
               "plus-days"       #(emt/plus-days t 1.9)
               "plus-weeks"      #(emt/plus-weeks t 0.5)
               "plus-nanos"      #(emt/plus-nanos t 1.5)
               "plus-years"      #(emt/plus-years t 1.5)
               "stamp"           #(emt/stamp t 5.5)
               "time-alone"      #(emt/time-alone t 3.0)
               "mjd"             #(emt/mjd t 1/2)
               "restricted"      #(emt/restricted t 3M)
               "url-form"        #(emt/url-form t 3.0)
               "short-form"      #(emt/short-form t 3.0)
               "clock"           #(emt/clock t 3.0)
               "format-duration" #(emt/format-duration 1000 :d 3.9)
               "spoken"          #(emt/spoken 534.0)
               "next-quarterly"  #(emt/next-quarterly t 3.0 1)}]
    (doseq [[label f] calls]
      (is (thrown? IllegalArgumentException (f)) label)))
  ;; integers of every kind still work, and big integers within range too
  (is (= (emt/emt 2026 346) (emt/emt (int 2026) (short 346) 0N)))
  (is (= "2026@346.534" (emt/stamp (emt/parse "2026@346.534") 3N)))
  (is (thrown? IllegalArgumentException (emt/plus-days (emt/now) 100000000000000000000N))))

(deftest review-should-fix
  (let [t (emt/parse "2026@346.534")]
    ;; 5: try-parse takes any CharSequence, like parse
    (is (= t (emt/try-parse (StringBuilder. "2026@346.534"))))
    (is (nil? (emt/try-parse :not-a-string)))
    ;; 7: a bad overflow mode names the choices
    (is (thrown-with-msg? IllegalArgumentException #":clamp or :error" (emt/plus-years t 1 :raise)))
    ;; nits: spoken's error, of-mjd-day
    (is (thrown-with-msg? IllegalArgumentException #"instant or millidays" (emt/spoken "534")))
    (is (= "2026@346" (emt/date (emt/of-mjd-day 61384))))))

(deftest pom-and-deps-agree
  ;; the dependency versions are written twice, in deps.edn and pom.xml; keep them equal
  (let [deps (:deps (edn/read-string (slurp "deps.edn")))
        pom  (slurp "pom.xml")
        in-pom (fn [group artifact]
                 (second (re-find (re-pattern (str "<groupId>" group "</groupId>\\s*<artifactId>" artifact
                                                   "</artifactId>\\s*<version>([^<]+)</version>"))
                                  pom)))]
    (is (= (get-in deps ['org.clojure/clojure :mvn/version]) (in-pom "org.clojure" "clojure")))
    (is (= (get-in deps ['org.earthmetrictime/emt :mvn/version]) (in-pom "org.earthmetrictime" "emt")))
    (is (= (get-in deps ['org.earthmetrictime/emt :mvn/version])
           (second (re-find #"<artifactId>emt-clj</artifactId>\s*<version>([^<]+)</version>" pom))))))

;; ---------------------------------------------------------------------------
;; draft 7: units of duration, durations in words, moons
;; ---------------------------------------------------------------------------

(deftest units
  (let [consts {"DAY" emt/DAY "DECIDAY" emt/DECIDAY "CENTIDAY" emt/CENTIDAY "MILLIDAY" emt/MILLIDAY "MICRODAY" emt/MICRODAY}]
    (doseq [r (section "units" 5)]
      (is (= (bigint (r "ns")) (bigint (consts (r "name")))) (r "name"))
      (is (= (bigint (r "ns")) (emt/parse-duration (str "1" (r "symbol")))) (r "symbol")))))

(deftest duration-units
  (doseq [r (section "duration_units" 52)
          [k unit digits] [["dd0" :dd 0] ["dd3" :dd 3] ["dd13" :dd 13] ["cd0" :cd 0] ["cd2" :cd 2] ["cd12" :cd 12]]]
    (is (= (r k) (emt/format-duration (bigint (r "ns")) unit digits)) (str (r "ns") " " k))
    (is (= (bigint (r (str "parsed_" k))) (emt/parse-duration (r k))) (r k))))

(deftest duration-words
  (doseq [r (section "duration_words" 50)]
    (let [ns (bigint (r "ns"))]
      (is (= (r "auto_short") (emt/duration-words ns)) (str ns))
      (is (= (r "auto_formal") (emt/duration-words ns {:style :formal})) (str ns))
      (doseq [[k unit digits] [["cd0" :cd 0] ["cd2" :cd 2] ["dd1" :dd 1] ["d3" :d 3] ["md0" :md 0] ["ud0" :ud 0]]
              style [:short :formal]]
        (let [key (str (name style) "_" k)]
          (is (= (r key) (emt/duration-words ns {:unit unit :style style :digits digits})) (str ns " " key))
          (is (= (emt/parse-duration (emt/format-duration ns unit digits)) (emt/parse-duration-words (r key))) (r key))))))
  (is (thrown? IllegalArgumentException (emt/duration-words 1 {:style :casual})))
  (is (thrown? IllegalArgumentException (emt/duration-words 1.5))))

(deftest duration-words-ok-and-bad
  (doseq [r (section "duration_words_ok" 19)]
    (is (= (bigint (r "ns")) (emt/parse-duration-words (r "input"))) (r "input")))
  (doseq [s (section "duration_words_bad" 24)]
    (is (thrown? java.time.DateTimeException (emt/parse-duration-words s)) (pr-str s))))

(deftest moons
  (doseq [r (section "moons" 377)]
    (let [e (emt/emt (r "week_year") (r "day"))]
      (is (= (r "moon") (emt/moon e) (:moon (emt/labels e))) (pr-str r))
      (is (= (r "day_of_moon") (emt/day-of-moon e) (:day-of-moon (emt/labels e))) (pr-str r))
      (is (= (r "words") (emt/words e :moon)))
      (is (= e (emt/parse-words (r "words"))))))
  (doseq [s (section "moons_bad" 14)]
    (is (nil? (emt/try-parse-words s)) s))
  (is (= "moon 13, day 11, 2026" (emt/words (emt/parse "2026@346") :moon))))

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
