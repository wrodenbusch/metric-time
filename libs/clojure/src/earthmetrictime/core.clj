(ns earthmetrictime.core
  "Earth Metric Time for Clojure: plain functions over java.time and over the Java value type
  org.earthmetrictime.EmtInstant. Nothing is re-implemented here.

    (require '[earthmetrictime.core :as emt])
    (emt/stamp (java.time.Instant/now) 3)   ;=> \"2026@346.534\"
    (emt/fields (emt/parse \"2026@346.534\")) ;=> {:week-year 2026, :day 346, ...}

  Every function that takes an instant accepts anything satisfying ToEmt: an EmtInstant, a
  java.time Instant, OffsetDateTime or ZonedDateTime, or a java.util.Date. A bare number is
  deliberately not accepted (seconds? milliseconds? nanoseconds?): say which with
  of-epoch-millis or of-unix-nanos.

  The year number is the ISO 8601 week-numbering year, so the key is :week-year and there is
  deliberately no :year. The day number counts from 0 (it measures days elapsed), and so do the
  arithmetic fields :week, :weekday (0 = Monday) and :quarter. For display, weeks, weekdays and
  quarters are labels counted from 1: see `labels` and `words` (\"Thursday · week 50 · Q4\").

  Integer arguments must be integers: a double, ratio or decimal is refused with an
  IllegalArgumentException, never truncated."
  (:import (org.earthmetrictime EmtCalendar EmtDuration EmtDuration$Unit EmtDuration$WordStyle EmtInstant EmtTime EmtWords
                                EmtWords$Style YearOverflow)
           (java.io Writer)
           (java.math BigInteger)
           (java.time DayOfWeek Instant OffsetDateTime ZonedDateTime)
           (java.util Date OptionalInt)))

(set! *warn-on-reflection* true)

;; ---------------------------------------------------------------------------
;; argument checking: integers only, never a silently truncated double
;; ---------------------------------------------------------------------------

(defn- ->long
  "x as a long if it is an integer (long, int, short, byte, BigInt or BigInteger within range);
  otherwise IllegalArgumentException naming the argument."
  ^long [what x]
  (if (or (int? x) (instance? clojure.lang.BigInt x) (instance? BigInteger x))
    (long x) ; throws IllegalArgumentException when a big integer is out of range
    (throw (IllegalArgumentException.
            (str what " must be an integer, not " (if (nil? x) "nil" (str (class x) " " (pr-str x))))))))

(defn- ->int
  "As ->long, also checked to fit an int."
  ^long [what x]
  (let [n (->long what x)]
    (if (<= Integer/MIN_VALUE n Integer/MAX_VALUE)
      n
      (throw (IllegalArgumentException. (str what " out of range: " n))))))

;; ---------------------------------------------------------------------------
;; conversion
;; ---------------------------------------------------------------------------

(defprotocol ToEmt
  (to-emt ^org.earthmetrictime.EmtInstant [x]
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
   (EmtInstant/of (int (->int "week-year" week-year)) (int (->int "day" day)) (->long "ns-of-day" ns-of-day))))

(defn of-mjd-day
  "The start (00:00 UTC) of a Modified Julian Day number."
  ^EmtInstant [mjd-day]
  (EmtInstant/ofMjdDay (->long "mjd-day" mjd-day)))

(defn of-epoch-millis
  "Milliseconds since 1970-01-01T00:00:00Z."
  ^EmtInstant [ms]
  (EmtInstant/ofEpochMilli (->long "epoch milliseconds" ms)))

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
;; display labels (SPEC 3a: weeks, weekdays and quarters are labelled from 1)
;; ---------------------------------------------------------------------------

(defn- opt-int [^OptionalInt o] (when (.isPresent o) (.getAsInt o)))

(defn iso-week        "ISO 8601 week number, 1-53."                  [x] (.getIsoWeek (to-emt x)))
(defn iso-weekday     "1 = Monday ... 7 = Sunday."                   [x] (.getIsoWeekday (to-emt x)))
(defn weekday-name    "\"Monday\" ... \"Sunday\"."                     [x] (.getWeekdayName (to-emt x)))
(defn quarter-number  "1-4, or nil in the leap week."                [x] (opt-int (.getQuarterNumber (to-emt x))))
(defn week-of-quarter "1-13, or nil in the leap week."               [x] (opt-int (.getWeekOfQuarter (to-emt x))))
(defn moon            "Moon 1-13 (four-week months), or nil in the leap week." [x] (opt-int (.getMoon (to-emt x))))
(defn day-of-moon     "Day of the moon 1-28, or nil in the leap week." [x] (opt-int (.getDayOfMoon (to-emt x))))

(defn labels
  "The 1-based display labels of the instant's day:
  {:iso-week 50 :iso-weekday 4 :quarter-number 4 :week-of-quarter 11 :moon 13 :day-of-moon 11
   :weekday-name \"Thursday\" :leap-week? false}.
  :quarter-number, :week-of-quarter, :moon and :day-of-moon are nil in the leap week."
  [x]
  (let [e (to-emt x)]
    {:iso-week        (.getIsoWeek e)
     :iso-weekday     (.getIsoWeekday e)
     :quarter-number  (opt-int (.getQuarterNumber e))
     :week-of-quarter (opt-int (.getWeekOfQuarter e))
     :moon            (opt-int (.getMoon e))
     :day-of-moon     (opt-int (.getDayOfMoon e))
     :weekday-name    (.getWeekdayName e)
     :leap-week?      (.isLeapWeek e)}))

;; ---------------------------------------------------------------------------
;; written forms (fractions are truncated, never rounded)
;; ---------------------------------------------------------------------------

(defn stamp
  "\"2026@346.53412\". digits 0-18, default 5; 14 or more carry the nanosecond exactly."
  (^String [x] (stamp x 5))
  (^String [x digits] (.formatStamp (to-emt x) (int (->int "digits" digits)))))

(defn date
  "\"2026@346\""
  ^String [x]
  (.formatDate (to-emt x)))

(defn time-alone
  "\"534emt\", \"534.12emt\". digits at least 3, default 3."
  (^String [x] (time-alone x 3))
  (^String [x digits] (.formatTime (to-emt x) (int (->int "digits" digits)))))

(defn mjd
  "\"mjd61384.53412\": the true Modified Julian Date. digits default 5."
  (^String [x] (mjd x 5))
  (^String [x digits] (.formatMjd (to-emt x) (int (->int "digits" digits)))))

(defn restricted
  "\"2026emt346.534\": the only fallback where @ is not allowed."
  (^String [x] (restricted x 5))
  (^String [x digits] (.formatRestricted (to-emt x) (int (->int "digits" digits)))))

(defn url-form
  "\"2026%40346.534\": inside a URL path or query."
  (^String [x] (url-form x 5))
  (^String [x digits] (.formatUrl (to-emt x) (int (->int "digits" digits)))))

(defn short-form
  "\"@346.534\": display only; never stored, exchanged or parsed."
  (^String [x] (short-form x 3))
  (^String [x digits] (.formatShort (to-emt x) (int (->int "digits" digits)))))

(defn clock
  "\".534\": clock faces only."
  (^String [x] (clock x 3))
  (^String [x digits] (.formatClock (to-emt x) (int (->int "digits" digits)))))

(defn spoken
  "\"five thirty-four E M T\". Takes an instant, or millidays 0-999 as an integer."
  ^String [x]
  (cond
    (satisfies? ToEmt x) (.toSpoken (to-emt x))
    (number? x)          (EmtTime/spoken (int (->int "millidays" x)))
    :else (throw (IllegalArgumentException.
                  (str "spoken takes an instant or millidays 0-999, not " (if (nil? x) "nil" (class x)))))))

;; ---------------------------------------------------------------------------
;; dates in words (SPEC 3a, English)
;; ---------------------------------------------------------------------------

(def ^:private word-styles
  {:day EmtWords$Style/DAY, :quarter EmtWords$Style/QUARTER, :season EmtWords$Style/SEASON,
   :year EmtWords$Style/YEAR, :week EmtWords$Style/WEEK, :display EmtWords$Style/DISPLAY, :moon EmtWords$Style/MOON})

(defn words
  "The instant's day written out in English. style is one of
    :quarter (default) \"the 11th Thursday of Q4 2026\"   (leap week: \"leap Thursday 2026\")
    :season            \"the 11th Thursday of Fall 2026\"
    :year              \"the 50th Thursday of 2026\"
    :week              \"Thursday of week 50, 2026\"
    :day               \"2026 day 346\"
    :moon              \"moon 13, day 11, 2026\"           (leap week: \"leap Thursday 2026\")
    :display           \"Thursday · week 50 · Q4\"        (leap week: \"Thursday · leap week\")"
  (^String [x] (words x :quarter))
  (^String [x style]
   (let [s (or (word-styles style)
               (throw (IllegalArgumentException.
                       (str "style must be one of " (sort (keys word-styles)) ", not " (pr-str style)))))]
     (.toWords (to-emt x) ^EmtWords$Style s))))

(defn parse-words
  "Strictly reads any `words` style except :display (exact casing and spacing, the right ordinal
  suffix; \"Autumn\" as well as \"Fall\") -> EmtInstant at 00:00 UTC of that day.
  Throws java.time.format.DateTimeParseException on anything else."
  ^EmtInstant [^CharSequence s]
  (EmtInstant/parseWords s))

(defn try-parse-words
  "As parse-words, returning nil instead of throwing (also for a non-string)."
  [s]
  (when (instance? CharSequence s)
    (try (EmtInstant/parseWords ^CharSequence s)
         (catch java.time.DateTimeException _ nil))))

;; ---------------------------------------------------------------------------
;; recurrences
;; ---------------------------------------------------------------------------

(defn- ->iso-weekday ^long [x]
  (if (instance? DayOfWeek x) (.getValue ^DayOfWeek x) (->int "iso-weekday" x)))

(defn nth-weekday-of-quarter
  "Day number (from 0) of the nth given weekday of a quarter. quarter-number 1-4; n 1-13, or -1..-13
  from the end; iso-weekday 1 = Monday ... 7 = Sunday, or a java.time.DayOfWeek.
  \"Every third Monday of the quarter\" is days 14, 105, 196 and 287 of every week-year."
  [week-year quarter-number n iso-weekday]
  (EmtCalendar/nthWeekdayOfQuarter (->long "week-year" week-year) (int (->int "quarter-number" quarter-number))
                                   (int (->int "n" n)) (int (->iso-weekday iso-weekday))))

(defn nth-weekday-of-year
  "Day number (from 0) of the nth given weekday of a week-year: n is the ISO week (1-52, or 53 in a
  long year), or negative counting from the end."
  [week-year n iso-weekday]
  (EmtCalendar/nthWeekdayOfYear (->long "week-year" week-year) (int (->int "n" n)) (int (->iso-weekday iso-weekday))))

(defn next-quarterly
  "The start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after the instant x."
  ^EmtInstant [x n iso-weekday]
  (.nextQuarterly (to-emt x) (int (->int "n" n)) (int (->iso-weekday iso-weekday))))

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
  "As parse, returning nil instead of throwing: for any CharSequence that is not a valid stamp
  (java.time.DateTimeException is caught), and for anything that is not a CharSequence."
  [s]
  (when (instance? CharSequence s)
    (try (EmtInstant/parse ^CharSequence s)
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
  "Data reader for #emt/instant \"2026@346.534\"."
  ^EmtInstant [s]
  (if (string? s)
    (parse s)
    (throw (ex-info (str "#emt/instant takes a string such as \"2026@346.534\", not " (pr-str s))
                    {:tag 'emt/instant :value s}))))

(def data-readers
  "The reader map for clojure.edn and clojure.core/read:
  (clojure.edn/read-string {:readers emt/data-readers} s)."
  {'emt/instant read-emt})

;; ---------------------------------------------------------------------------
;; arithmetic and comparison
;; ---------------------------------------------------------------------------

(defn plus-days  ^EmtInstant [x n] (.plusDays (to-emt x) (->long "days" n)))
(defn plus-weeks ^EmtInstant [x n] (.plusWeeks (to-emt x) (->long "weeks" n)))
(defn plus-nanos ^EmtInstant [x n] (.plusNanos (to-emt x) (->long "nanoseconds" n)))

(defn plus-years
  "The same day number n week-years on. A leap-week day (364-370) landing in a short year
  clamps to day 363, or throws when called with :error."
  (^EmtInstant [x n] (plus-years x n :clamp))
  (^EmtInstant [x n overflow]
   (.plusYears (to-emt x) (->long "years" n)
               (case overflow
                 :clamp YearOverflow/CLAMP
                 :error YearOverflow/ERROR
                 (throw (IllegalArgumentException.
                         (str "overflow must be :clamp or :error, not " (pr-str overflow))))))))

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
  {:d EmtDuration$Unit/DAYS, :dd EmtDuration$Unit/DECIDAYS, :cd EmtDuration$Unit/CENTIDAYS,
   :md EmtDuration$Unit/MILLIDAYS, :ud EmtDuration$Unit/MICRODAYS})

;; The five units of SPEC 3b, in integer nanoseconds.
(def DAY      "One day (d): 86 400 s, in nanoseconds."          86400000000000)
(def DECIDAY  "One deciday (dd): 2 h 24 min, in nanoseconds."   8640000000000)
(def CENTIDAY "One centiday (cd): 14 min 24 s, in nanoseconds." 864000000000)
(def MILLIDAY "One milliday (md): 86.4 s, in nanoseconds."      86400000000)
(def MICRODAY "One microday (ud): 86.4 ms, in nanoseconds."     86400000)

(defn- unit-of [unit]
  (or (units unit)
      (throw (IllegalArgumentException. (str "unit must be :d, :dd, :cd, :md or :ud, not " (pr-str unit))))))

(defn- big-integer ^BigInteger [n]
  (cond
    (instance? BigInteger n)          n
    (instance? clojure.lang.BigInt n) (.toBigInteger ^clojure.lang.BigInt n)
    (int? n)                          (BigInteger/valueOf (long n))
    :else (throw (IllegalArgumentException. (str "nanoseconds must be an integer, not " (class n))))))

(defn format-duration
  "Integer nanoseconds as decimal days (\"0.062d\"), decidays (:dd), centidays (:cd), millidays (:md)
  or microdays (:ud), truncated toward zero. unit default :d, digits default 3."
  (^String [nanos] (format-duration nanos :d 3))
  (^String [nanos unit] (format-duration nanos unit 3))
  (^String [nanos unit digits]
   (let [u (unit-of unit)]
     (EmtDuration/formatNanos (big-integer nanos) ^EmtDuration$Unit u (int (->int "digits" digits))))))

(defn parse-duration
  "\"0.0625d\", \"2cd\", \"1.5dd\", \"62.5md\", \"10ud\", \"-1.5d\" -> signed nanoseconds as a BigInt.
  Strict; at most 30 integer digits."
  [^CharSequence s]
  (bigint (EmtDuration/parseNanos s)))

(def ^:private word-style-of
  {:short EmtDuration$WordStyle/SHORT, :formal EmtDuration$WordStyle/FORMAL})

(defn duration-words
  "Integer nanoseconds in words (SPEC 3b): \"2 centi\" (style :short, the default) or \"2 centidays\"
  (:formal). Options: :unit :auto (default: the largest unit holding at least one whole) or
  :d :dd :cd :md :ud; :style :short or :formal; :digits decimals, default 0. The number is truncated
  toward zero, and the name is singular only for exactly 1 or -1."
  (^String [nanos] (duration-words nanos {}))
  (^String [nanos {:keys [unit style digits] :or {unit :auto style :short digits 0}}]
   (let [u  (when-not (= unit :auto) (unit-of unit))
         st (or (word-style-of style)
                (throw (IllegalArgumentException. (str "style must be :short or :formal, not " (pr-str style)))))]
     (EmtDuration/formatWordsNanos (big-integer nanos) ^EmtDuration$Unit u ^EmtDuration$WordStyle st
                                   (int (->int "digits" digits))))))

(defn parse-duration-words
  "\"2 centi\", \"1 deciday\", \"0.5 days\" -> signed nanoseconds as a BigInt. Strict (exact spacing,
  lower case, singular only with 1 or -1). Throws java.time.format.DateTimeParseException otherwise."
  [^CharSequence s]
  (bigint (EmtDuration/parseWordsNanos s)))

;; ---------------------------------------------------------------------------
;; printing and reading
;; ---------------------------------------------------------------------------

;; Printed with 18 digits so that reading it back gives exactly the same instant. The tag is
;; namespace-qualified: unqualified tags are reserved for Clojure and edn.
(defmethod print-method EmtInstant [^EmtInstant e ^Writer w]
  (.write w "#emt/instant \"")
  (.write w (.formatStamp e 18))
  (.write w "\""))

(defmethod print-dup EmtInstant [^EmtInstant e ^Writer w]
  (print-method e w))
