(ns earthmetrictime.core
  "Earth Metric Time for Clojure: plain functions over java.time and over the Java value type
  com.earthmetrictime.EmtInstant. Nothing is re-implemented here.

    (require '[earthmetrictime.core :as emt])
    (emt/stamp (java.time.Instant/now) 3)   ;=> \"2026@346.534\"
    (emt/fields (emt/parse \"2026@346.534\")) ;=> {:week-year 2026, :day 346, ...}

  Every function that takes an instant accepts anything satisfying ToEmt: an EmtInstant, a
  java.time Instant, OffsetDateTime or ZonedDateTime, or a java.util.Date. A bare number is
  deliberately not accepted (seconds? milliseconds? nanoseconds?): say which with
  of-epoch-millis or of-unix-nanos.

  The year number is the ISO 8601 week-numbering year, so the key is :week-year and there is
  deliberately no :year. Days, weeks, weekdays and quarters count from 0; weekday 0 is Monday."
  (:import (com.earthmetrictime EmtDuration EmtDuration$Unit EmtInstant EmtTime YearOverflow)
           (java.io Writer)
           (java.math BigInteger)
           (java.time Instant OffsetDateTime ZonedDateTime)
           (java.util Date)))

(set! *warn-on-reflection* true)

;; ---------------------------------------------------------------------------
;; conversion
;; ---------------------------------------------------------------------------

(defprotocol ToEmt
  (to-emt ^com.earthmetrictime.EmtInstant [x]
    "The instant x denotes, as an EmtInstant. Goes through the instant, never through calendar fields."))

(extend-protocol ToEmt
  EmtInstant     (to-emt [x] x)
  Instant        (to-emt [x] (EmtInstant/of x))
  OffsetDateTime (to-emt [x] (EmtInstant/of x))
  ZonedDateTime  (to-emt [x] (EmtInstant/of x))
  Date           (to-emt [x] (EmtInstant/of x)))

(defn emt-instant?
  "True if x is an EmtInstant."
  [x]
  (instance? EmtInstant x))

(defn now
  "The current instant, read from the system clock."
  ^EmtInstant []
  (EmtInstant/now))

(defn emt
  "The instant at day `day` (from 0) of week-year `week-year`, `ns-of-day` nanoseconds into
  the day. Throws java.time.DateTimeException if that day does not exist."
  (^EmtInstant [week-year day] (emt week-year day 0))
  (^EmtInstant [week-year day ns-of-day]
   (EmtInstant/of (int week-year) (int day) (long ns-of-day))))

(defn of-epoch-millis
  "Milliseconds since 1970-01-01T00:00:00Z."
  ^EmtInstant [ms]
  (EmtInstant/ofEpochMilli (long ms)))

(defn of-unix-nanos
  "Nanoseconds since 1970-01-01T00:00:00Z: a long, a BigInt or a BigInteger (never a double)."
  ^EmtInstant [n]
  (cond
    (instance? BigInteger n)           (EmtInstant/ofUnixNanos ^BigInteger n)
    (instance? clojure.lang.BigInt n)  (EmtInstant/ofUnixNanos (.toBigInteger ^clojure.lang.BigInt n))
    (int? n)                           (EmtInstant/ofUnixNanos (long n))
    :else (throw (IllegalArgumentException. (str "unix nanoseconds must be an integer, not " (class n))))))

(defn to-instant
  "x as a java.time.Instant."
  ^Instant [x]
  (.toInstant (to-emt x)))

(defn unix-nanos
  "Nanoseconds since the Unix epoch, as a BigInt (it overflows a long outside about 1678-2262)."
  [x]
  (bigint (.toUnixNanos (to-emt x))))

;; ---------------------------------------------------------------------------
;; fields
;; ---------------------------------------------------------------------------

(defn fields
  "Every field of the instant as a map. The year is :week-year, never :year."
  [x]
  (let [e (to-emt x)]
    {:week-year  (.getWeekYear e)
     :day        (.getDay e)
     :ns-of-day  (.getNsOfDay e)
     :weekday    (.getWeekday e)
     :week       (.getWeek e)
     :quarter    (.getQuarter e)
     :leap-week? (.isLeapWeek e)
     :long-year? (.isLongYear e)
     :mjd-day    (.getMjdDay e)}))

(defn week-year "The ISO 8601 week-numbering year (not the Gregorian year)." [x] (.getWeekYear (to-emt x)))
(defn day       "Day of the week-year, from 0."                              [x] (.getDay (to-emt x)))
(defn ns-of-day "Nanoseconds since 00:00 UTC."                               [x] (.getNsOfDay (to-emt x)))
(defn weekday   "0 = Monday ... 6 = Sunday."                                 [x] (.getWeekday (to-emt x)))
(defn week      "Week of the week-year, from 0."                             [x] (.getWeek (to-emt x)))
(defn quarter   "0-3; 4 means the leap week."                                [x] (.getQuarter (to-emt x)))
(defn leap-week? [x] (.isLeapWeek (to-emt x)))
(defn long-year? [x] (.isLongYear (to-emt x)))
(defn mjd-day    [x] (.getMjdDay (to-emt x)))

;; ---------------------------------------------------------------------------
;; written forms (fractions are truncated, never rounded)
;; ---------------------------------------------------------------------------

(defn stamp
  "\"2026@346.53412\". digits 0-18, default 5; 14 or more carry the nanosecond exactly."
  (^String [x] (stamp x 5))
  (^String [x digits] (.formatStamp (to-emt x) (int digits))))

(defn date
  "\"2026@346\""
  ^String [x]
  (.formatDate (to-emt x)))

(defn time-alone
  "\"534emt\", \"534.12emt\". digits at least 3, default 3."
  (^String [x] (time-alone x 3))
  (^String [x digits] (.formatTime (to-emt x) (int digits))))

(defn mjd
  "\"mjd61384.53412\": the true Modified Julian Date. digits default 5."
  (^String [x] (mjd x 5))
  (^String [x digits] (.formatMjd (to-emt x) (int digits))))

(defn restricted
  "\"2026emt346.534\": the only fallback where @ is not allowed."
  (^String [x] (restricted x 5))
  (^String [x digits] (.formatRestricted (to-emt x) (int digits))))

(defn url-form
  "\"2026%40346.534\": inside a URL path or query."
  (^String [x] (url-form x 5))
  (^String [x digits] (.formatUrl (to-emt x) (int digits))))

(defn short-form
  "\"@346.534\": display only; never stored, exchanged or parsed."
  (^String [x] (short-form x 3))
  (^String [x digits] (.formatShort (to-emt x) (int digits))))

(defn clock
  "\".534\": clock faces only."
  (^String [x] (clock x 3))
  (^String [x digits] (.formatClock (to-emt x) (int digits))))

(defn spoken
  "\"five thirty-four E M T\". Takes an instant, or millidays 0-999 as an integer."
  ^String [x]
  (if (int? x)
    (EmtTime/spoken (int x))
    (.toSpoken (to-emt x))))

;; ---------------------------------------------------------------------------
;; parsing (strict)
;; ---------------------------------------------------------------------------

(defn parse
  "Stamp (\"2026@346.534\"), restricted form (\"2026emt346.534\") or day count (\"mjd61384.534\")
  -> EmtInstant: the earliest nanosecond inside the interval the string names.
  Throws java.time.format.DateTimeParseException on anything else."
  ^EmtInstant [^CharSequence s]
  (EmtInstant/parse s))

(defn try-parse
  "As parse, returning nil instead of throwing."
  [s]
  (when (string? s)
    (try (EmtInstant/parse ^String s)
         (catch java.time.DateTimeException _ nil))))

(defn parse-url
  "As parse, also accepting the %40 spelling used inside URLs."
  ^EmtInstant [^CharSequence s]
  (EmtInstant/parseUrl s))

(defn parse-time
  "\"534emt\", \"534.12emt\", \"534 EMT\" -> nanoseconds of day (a time alone is not an instant)."
  [^CharSequence s]
  (.getNsOfDay (EmtTime/parse s)))

(defn read-emt
  "Data reader for #emt \"2026@346.534\"."
  ^EmtInstant [s]
  (parse s))

;; ---------------------------------------------------------------------------
;; arithmetic and comparison
;; ---------------------------------------------------------------------------

(defn plus-days  ^EmtInstant [x n] (.plusDays (to-emt x) (long n)))
(defn plus-weeks ^EmtInstant [x n] (.plusWeeks (to-emt x) (long n)))
(defn plus-nanos ^EmtInstant [x n] (.plusNanos (to-emt x) (long n)))

(defn plus-years
  "The same day number n week-years on. A leap-week day (364-370) landing in a short year
  clamps to day 363, or throws when called with :error."
  (^EmtInstant [x n] (plus-years x n :clamp))
  (^EmtInstant [x n overflow]
   (.plusYears (to-emt x) (long n)
               (case overflow
                 :clamp YearOverflow/CLAMP
                 :error YearOverflow/ERROR))))

(defn before? [a b] (.isBefore (to-emt a) (to-emt b)))
(defn after?  [a b] (.isAfter (to-emt a) (to-emt b)))

(defn nanos-between
  "b - a in nanoseconds, as a BigInt; exact at any distance."
  [a b]
  (bigint (.subtract (.toUnixNanos (to-emt b)) (.toUnixNanos (to-emt a)))))

;; EmtInstant is Comparable, so clojure.core/compare, sort and sorted-set work on it directly.

;; ---------------------------------------------------------------------------
;; durations (integer nanoseconds)
;; ---------------------------------------------------------------------------

(def ^:private units
  {:d EmtDuration$Unit/DAYS, :md EmtDuration$Unit/MILLIDAYS, :ud EmtDuration$Unit/MICRODAYS})

(defn- big-integer ^BigInteger [n]
  (cond
    (instance? BigInteger n)          n
    (instance? clojure.lang.BigInt n) (.toBigInteger ^clojure.lang.BigInt n)
    (int? n)                          (BigInteger/valueOf (long n))
    :else (throw (IllegalArgumentException. (str "nanoseconds must be an integer, not " (class n))))))

(defn format-duration
  "Integer nanoseconds as decimal days (\"0.062d\"), millidays (:md) or microdays (:ud),
  truncated toward zero. unit default :d, digits default 3."
  (^String [nanos] (format-duration nanos :d 3))
  (^String [nanos unit] (format-duration nanos unit 3))
  (^String [nanos unit digits]
   (let [u (or (units unit) (throw (IllegalArgumentException. (str "unit must be :d, :md or :ud, not " unit))))]
     (EmtDuration/formatNanos (big-integer nanos) ^EmtDuration$Unit u (int digits)))))

(defn parse-duration
  "\"0.0625d\", \"62.5md\", \"10ud\", \"-1.5d\" -> signed nanoseconds as a BigInt. Strict."
  [^CharSequence s]
  (bigint (EmtDuration/parseNanos s)))

;; ---------------------------------------------------------------------------
;; printing and reading
;; ---------------------------------------------------------------------------

;; Printed with 18 digits so that reading it back gives exactly the same instant.
(defmethod print-method EmtInstant [^EmtInstant e ^Writer w]
  (.write w "#emt \"")
  (.write w (.formatStamp e 18))
  (.write w "\""))

(defmethod print-dup EmtInstant [^EmtInstant e ^Writer w]
  (print-method e w))
