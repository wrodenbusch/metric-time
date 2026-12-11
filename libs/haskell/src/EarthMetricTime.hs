-- |
-- Earth Metric Time (<https://earthmetrictime.org>): one decimal clock and one calendar
-- for the whole Earth.
--
-- > 2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
-- > 534emt          the time of day alone
--
-- >>> let Right t = parseInstant "2026@346.534"
-- >>> (stamp 5 t, stamp 3 t, timeOfDay 3 t)
-- ("2026@346.53400","2026@346.534","534emt")
-- >>> let f = fields t in (weekYear f, day f, weekday f)
-- (2026,346,3)
-- >>> toUTCTime t
-- 2026-12-10 12:48:57.6 UTC
--
-- The year of an EMT date is the ISO 8601 week-numbering year, __not__ the Gregorian
-- year: 1 January 2027 is @2026\@368@. The field is therefore 'weekYear' and nothing
-- here is called plain @year@. Days count from 0 because a day number is a measurement;
-- the t'Fields' week, weekday and quarter also count from 0, for arithmetic. For display,
-- 'labels' gives the 1-based labels every calendar uses (ISO week 1-53, weekday 1 =
-- Monday, Q1-Q4), and 'dateInWords' writes dates out in English
-- (@\"the 11th Thursday of Q4 2026\"@).
--
-- The names @addDays@ and @parseTime@ also exist in the @time@ package; import this
-- module qualified (@import qualified EarthMetricTime as Emt@) next to "Data.Time".
--
-- An t'Instant' wraps an 'Integer' count of nanoseconds since the Unix epoch (POSIX
-- time). 'Integer' is unbounded, so the arithmetic is exact with no special cases; the
-- supported range is week-years -999,999,999 to 999,999,999. There is no floating point
-- in this module. Fractions are truncated, never rounded, and every division is a floor
-- division ('div' and 'mod', never 'quot' and 'rem', wherever a value can be negative).
module EarthMetricTime
  ( -- * Instants
    Instant
  , unixNanos
  , fromUnixNanos
  , fromWeekYearDay
  , fromUnixDay
  , minInstant
  , maxInstant
  , EmtError (..)
    -- * Fields
  , Fields (..)
  , fields
  , unixDay
  , millidays
    -- * Week-years
  , yearStart
  , yearLength
  , isLongYear
  , Overflow (..)
  , plusYearsFields
  , plusYears
    -- * Written forms
  , Form (..)
  , formatInstant
  , stamp
  , dateStamp
  , restricted
  , urlStamp
  , shortStamp
  , timeOfDay
  , clockFace
  , mjd
  , spoken
  , spokenInstant
    -- * Weeks, quarters and dates in words (SPEC section 3a)
    -- $labels
  , Labels (..)
  , labels
  , instantLabels
  , weekdayNames
  , seasonNames
  , ordinal
  , WordStyle (..)
  , dateInWords
  , instantInWords
  , parseWords
    -- * Recurrences
  , nthWeekdayOfQuarter
  , nthWeekdayOfYear
  , nextQuarterly
    -- * Parsing
  , parseInstant
  , parseUrl
  , parseTime
  , isStamp
    -- * Arithmetic
  , addNanos
  , addDays
  , diffNanos
    -- * Durations
  , DurationUnit (..)
  , unitNanos
  , unitSymbol
  , formatDuration
  , parseDuration
  , DurationStyle (..)
  , durationInWords
  , parseDurationWords
    -- * Adapters for the @time@ package
  , fromUTCTime
  , toUTCTime
  , toDay
  , fromDay
  , fromNominalDiffTime
  , toNominalDiffTime
  , getCurrentInstant
    -- * Constants
  , nanosPerDay
  , nanosPerDeciday
  , nanosPerCentiday
  , nanosPerMilliday
  , nanosPerMicroday
  , mjdUnixEpoch
  , maxPrecision
  , minWeekYear
  , maxWeekYear
  ) where

import Data.Char (isDigit)
import Data.List (isPrefixOf, isSuffixOf, stripPrefix)
import Data.Time.Calendar (Day (..))
import Data.Time.Clock (NominalDiffTime, UTCTime (..))
import Data.Time.Clock.POSIX (getPOSIXTime, posixSecondsToUTCTime, utcTimeToPOSIXSeconds)

-- | The length of every EMT day in nanoseconds: exactly 86 400 SI seconds.
nanosPerDay :: Integer
nanosPerDay = 86400000000000

-- | The Modified Julian Date of 1970-01-01.
mjdUnixEpoch :: Integer
mjdUnixEpoch = 40587

-- | The largest number of fraction digits that can be formatted or parsed.
maxPrecision :: Int
maxPrecision = 18

-- | The supported range of week-years.
minWeekYear, maxWeekYear :: Integer
minWeekYear = -999999999
maxWeekYear = 999999999

-- | What can go wrong.
data EmtError
  = SyntaxError      -- ^ not a strictly valid Earth Metric Time string
  | OutOfRange       -- ^ outside the supported range, or a day that does not exist (@2025\@364@)
  | BadPrecision     -- ^ that number of fraction digits is not allowed for the form
  | NoSuchDay        -- ^ 'plusYears' with 'ErrorOnOverflow' hit a leap-week day in a short year
  deriving (Eq, Show)

-- ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------

daysFromCivil :: Integer -> Integer -> Integer -> Integer
daysFromCivil y0 m d = era * 146097 + doe - 719468
  where
    y = if m <= 2 then y0 - 1 else y0
    era = y `div` 400
    yoe = y - era * 400
    doy = (153 * (m + (if m > 2 then -3 else 9)) + 2) `div` 5 + d - 1
    doe = yoe * 365 + yoe `div` 4 - yoe `div` 100 + doy

civilYear :: Integer -> Integer
civilYear ud = yoe + era * 400 + (if mp >= 10 then 1 else 0) -- mp >= 10 is January or February
  where
    z = ud + 719468
    era = z `div` 146097
    doe = z - era * 146097
    yoe = (doe - doe `div` 1460 + doe `div` 36524 - doe `div` 146096) `div` 365
    doy = doe - (365 * yoe + yoe `div` 4 - yoe `div` 100)
    mp = (5 * doy + 2) `div` 153

weekdayOfUnixDay :: Integer -> Integer
weekdayOfUnixDay ud = (ud + 3) `mod` 7 -- 0 = Monday; 1970-01-01 was a Thursday

yearStartRaw :: Integer -> Integer
yearStartRaw wy = jan4 - weekdayOfUnixDay jan4
  where jan4 = daysFromCivil wy 1 4

yearLengthRaw :: Integer -> Integer
yearLengthRaw wy = yearStartRaw (wy + 1) - yearStartRaw wy

weekYearOk :: Integer -> Bool
weekYearOk y = y >= minWeekYear && y <= maxWeekYear

-- | The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the
-- week containing 4 January of that Gregorian year.
yearStart :: Integer -> Either EmtError Integer
yearStart wy
  | weekYearOk wy = Right (yearStartRaw wy)
  | otherwise = Left OutOfRange

-- | The number of days in a week-year: 364, or 371 in a long year.
yearLength :: Integer -> Either EmtError Int
yearLength wy
  | weekYearOk wy = Right (fromInteger (yearLengthRaw wy))
  | otherwise = Left OutOfRange

-- | Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
-- Week-years outside the supported range are reported as not long.
isLongYear :: Integer -> Bool
isLongYear wy = yearLength wy == Right 371

-- | What 'plusYears' does when a leap-week day (364-370) lands in a short year.
data Overflow
  = Clamp            -- ^ move to day 363, the last day of the short year
  | ErrorOnOverflow  -- ^ fail with 'NoSuchDay'
  deriving (Eq, Show)

-- | The same day number @n@ week-years on: @(weekYear, day, clamped)@.
--
-- >>> plusYearsFields Clamp 1 2026 370
-- Right (2027,363,True)
-- >>> plusYearsFields ErrorOnOverflow 1 2026 370
-- Left NoSuchDay
plusYearsFields :: Overflow -> Integer -> Integer -> Int -> Either EmtError (Integer, Int, Bool)
plusYearsFields overflow n wy d
  | not (weekYearOk wy) || d < 0 || toInteger d >= yearLengthRaw wy || not (weekYearOk y) = Left OutOfRange
  | toInteger d < yearLengthRaw y = Right (y, d, False)
  | overflow == Clamp = Right (y, 363, True)
  | otherwise = Left NoSuchDay
  where y = wy + n

-- ---------- the instant ----------

-- | A point on the POSIX time scale with nanosecond resolution, read as Earth Metric
-- Time. 'show' gives the shortest stamp that parses back to exactly the same instant.
-- That is a stamp, not Haskell syntax: there is no 'Read' instance, parse with
-- 'parseInstant'.
newtype Instant = Instant Integer
  deriving (Eq, Ord)

instance Show Instant where
  show t = trim (stamp maxPrecision t)
    where
      trim s = case break (== '.') s of
        (whole, frac) -> case reverse (dropWhile (== '0') (reverse frac)) of
          "." -> whole
          kept -> whole ++ kept

-- | Nanoseconds since 1970-01-01T00:00:00Z.
unixNanos :: Instant -> Integer
unixNanos (Instant ns) = ns

minNanos, maxNanos :: Integer
minNanos = yearStartRaw minWeekYear * nanosPerDay
maxNanos = yearStartRaw (maxWeekYear + 1) * nanosPerDay - 1

-- | The earliest and latest representable instants.
minInstant, maxInstant :: Instant
minInstant = Instant minNanos
maxInstant = Instant maxNanos

-- | From nanoseconds since the Unix epoch.
fromUnixNanos :: Integer -> Either EmtError Instant
fromUnixNanos ns
  | ns >= minNanos && ns <= maxNanos = Right (Instant ns)
  | otherwise = Left OutOfRange

-- | From a Unix day number (days since 1970-01-01) and the nanoseconds elapsed in that day.
fromUnixDay :: Integer -> Integer -> Either EmtError Instant
fromUnixDay ud ns
  | ns < 0 || ns >= nanosPerDay = Left OutOfRange
  | otherwise = fromUnixNanos (ud * nanosPerDay + ns)

-- | From EMT fields: week-year, day (counting from 0; it must exist in that week-year)
-- and nanoseconds of the day.
--
-- >>> fmap dateStamp (fromWeekYearDay 2026 346 0)
-- Right "2026@346"
-- >>> fromWeekYearDay 2025 364 0
-- Left OutOfRange
fromWeekYearDay :: Integer -> Int -> Integer -> Either EmtError Instant
fromWeekYearDay wy d ns
  | not (weekYearOk wy) || d < 0 || toInteger d >= yearLengthRaw wy = Left OutOfRange
  | otherwise = fromUnixDay (yearStartRaw wy + toInteger d) ns

-- | Every EMT field of an instant. All counts start at 0.
data Fields = Fields
  { weekYear :: Integer  -- ^ ISO 8601 week-numbering year. __Not__ the Gregorian year.
  , day :: Int           -- ^ day of the week-year, 0-363 (0-370 in a long year)
  , nsOfDay :: Integer   -- ^ nanoseconds since 00:00 UTC
  , weekday :: Int       -- ^ 0 = Monday ... 6 = Sunday
  , week :: Int          -- ^ 0-52; the ISO week number is @week + 1@
  , quarter :: Int       -- ^ 0-3; 4 means the leap week, which belongs to no quarter
  , leapWeek :: Bool     -- ^ days 364-370
  , longYear :: Bool     -- ^ the week-year has 371 days
  , mjdDay :: Integer    -- ^ whole Modified Julian Date
  }
  deriving (Eq, Show)

-- | The day number counted from 1970-01-01 (negative before it).
unixDay :: Instant -> Integer
unixDay (Instant ns) = ns `div` nanosPerDay

-- | The thousandths of the day elapsed, 0-999, truncated.
millidays :: Instant -> Int
millidays (Instant ns) = fromInteger ((ns `mod` nanosPerDay) `div` (nanosPerDay `div` 1000))

-- | Every field at once.
fields :: Instant -> Fields
fields t@(Instant ns) =
  Fields
    { weekYear = wy
    , day = fromInteger d
    , nsOfDay = ns `mod` nanosPerDay
    , weekday = fromInteger wd
    , week = fromInteger (d `div` 7)
    , quarter = fromInteger (d `div` 91)
    , leapWeek = d >= 364
    , longYear = yearLengthRaw wy == 371
    , mjdDay = ud + mjdUnixEpoch
    }
  where
    ud = unixDay t
    wd = weekdayOfUnixDay ud
    wy = civilYear (ud - wd + 3) -- the year of this week's Thursday
    d = ud - yearStartRaw wy

-- ---------- arithmetic ----------

-- | The instant some nanoseconds later (earlier if negative).
addNanos :: Integer -> Instant -> Either EmtError Instant
addNanos n (Instant ns) = fromUnixNanos (ns + n)

-- | The instant some days later (earlier if negative), at the same time of day.
addDays :: Integer -> Instant -> Either EmtError Instant
addDays n = addNanos (n * nanosPerDay)

-- | @diffNanos a b@ is @a - b@ in nanoseconds.
diffNanos :: Instant -> Instant -> Integer
diffNanos (Instant a) (Instant b) = a - b

-- | The same day number and time of day @n@ week-years on. A leap-week day (364-370)
-- that lands in a short year becomes day 363 with 'Clamp' and is 'NoSuchDay' with
-- 'ErrorOnOverflow'. There is no year-length duration unit.
plusYears :: Overflow -> Integer -> Instant -> Either EmtError Instant
plusYears overflow n t = do
  let f = fields t
  (y, d, _) <- plusYearsFields overflow n (weekYear f) (day f)
  fromWeekYearDay y d (nsOfDay f)

-- ---------- formatting (fractions are TRUNCATED, never rounded) ----------

-- | The written forms of SPEC section 3.
data Form
  = Stamp       -- ^ @2026\@346.53412@: the canonical date and time; precision 0-18
  | DateOnly    -- ^ @2026\@346@: a whole day; precision ignored
  | Restricted  -- ^ @2026emt346.53412@: the only fallback where @\@@ is not allowed
  | Url         -- ^ @2026%40346.53412@: inside a URL path or query
  | Short       -- ^ @\@346.534@: display only; never stored, exchanged or parsed
  | TimeAlone   -- ^ @534emt@, @534.12emt@: the time of day alone; precision 3-18
  | Clock       -- ^ @.534@: clock faces only; precision 1-18
  | Mjd         -- ^ @mjd61384.53412@: the Modified Julian Date; precision 0-18
  deriving (Eq, Show, Enum, Bounded)

padLeft :: Int -> String -> String
padLeft n s = replicate (n - length s) '0' ++ s

-- Exactly p digits of ns / per, truncated.
fracDigits :: Integer -> Integer -> Int -> String
fracDigits _ _ 0 = ""
fracDigits ns per p = padLeft p (show (ns * 10 ^ p `div` per))

stampWith :: String -> Bool -> Int -> Instant -> String
stampWith sep withYear p t = year ++ sep ++ padLeft 3 (show (day f)) ++ frac
  where
    f = fields t
    year
      | not withYear = ""
      | otherwise = (if weekYear f < 0 then "-" else "") ++ padLeft 4 (show (abs (weekYear f)))
    frac = if p > 0 then '.' : fracDigits (nsOfDay f) nanosPerDay p else ""

-- | Formats an instant in any form, or 'BadPrecision' if the precision is not allowed
-- for that form.
formatInstant :: Form -> Int -> Instant -> Either EmtError String
formatInstant form p0 t@(Instant ns)
  | p < lo || p > maxPrecision = Left BadPrecision
  | otherwise = Right $ case form of
      Stamp -> stampWith "@" True p t
      DateOnly -> stampWith "@" True 0 t
      Restricted -> stampWith "emt" True p t
      Url -> stampWith "%40" True p t
      Short -> stampWith "@" False p t
      TimeAlone ->
        let (md, rest) = splitAt 3 (fracDigits tod nanosPerDay p)
         in md ++ (if null rest then "" else '.' : rest) ++ "emt"
      Clock -> '.' : fracDigits tod nanosPerDay p
      Mjd ->
        -- floor((ns + epoch) * 10^p / day): a real number truncated toward minus infinity
        let units = (ns + mjdUnixEpoch * nanosPerDay) * 10 ^ p `div` nanosPerDay
            (whole, frac) = abs units `quotRem` (10 ^ p)
         in "mjd" ++ (if units < 0 then "-" else "") ++ show whole
              ++ (if p > 0 then '.' : padLeft p (show frac) else "")
  where
    p = if form == DateOnly then 0 else p0
    lo = case form of
      TimeAlone -> 3
      Clock -> 1
      _ -> 0
    tod = ns `mod` nanosPerDay

orBadPrecision :: String -> Either EmtError String -> String
orBadPrecision name = either (const (error (name ++ ": precision out of range"))) id

-- | The canonical stamp: @stamp 5 t@ is @"2026\@346.53412"@; precision 0 gives the date.
-- With 14 or more digits a stamp carries the instant exactly.
--
-- This and the other shorthand formatters call 'error' if the precision is outside the
-- range of the form (0-18; 3-18 for 'timeOfDay'; 1-18 for 'clockFace'). Use
-- 'formatInstant' for a total function.
stamp :: Int -> Instant -> String
stamp p = orBadPrecision "stamp" . formatInstant Stamp p

-- | The whole-day form, @"2026\@346"@.
dateStamp :: Instant -> String
dateStamp = orBadPrecision "dateStamp" . formatInstant DateOnly 0

-- | @"2026emt346.53412"@: the only fallback where @\@@ is not allowed.
restricted :: Int -> Instant -> String
restricted p = orBadPrecision "restricted" . formatInstant Restricted p

-- | @"2026%40346.53412"@, for a URL path or query. Never place a stamp directly after
-- @\/\/@: @http:\/\/2026\@046.534\/@ is user 2026 at host 38.0.2.22.
urlStamp :: Int -> Instant -> String
urlStamp p = orBadPrecision "urlStamp" . formatInstant Url p

-- | @"\@346.534"@: __display only__ (the year is implied). Never stored or parsed.
shortStamp :: Int -> Instant -> String
shortStamp p = orBadPrecision "shortStamp" . formatInstant Short p

-- | The time alone: @timeOfDay 3 t@ is @"534emt"@, @timeOfDay 5 t@ is @"534.12emt"@.
timeOfDay :: Int -> Instant -> String
timeOfDay p = orBadPrecision "timeOfDay" . formatInstant TimeAlone p

-- | @".534"@: clock faces only.
clockFace :: Int -> Instant -> String
clockFace p = orBadPrecision "clockFace" . formatInstant Clock p

-- | The labelled Modified Julian Date, @"mjd61384.53412"@.
mjd :: Int -> Instant -> String
mjd p = orBadPrecision "mjd" . formatInstant Mjd p

-- | The spoken English form of a three-digit time, 0-999 millidays. The first digit is
-- said as a word, then the last two digits as a number; a final @00@ is "hundred",
-- @0n@ is "oh n", and the suffix is always said.
--
-- >>> map spoken [534, 500, 505, 41]
-- [Right "five thirty-four E M T",Right "five hundred E M T",Right "five oh five E M T",Right "zero forty-one E M T"]
spoken :: Int -> Either EmtError String
spoken md
  | md < 0 || md > 999 = Left OutOfRange
  | otherwise = Right (ones !! h ++ " " ++ end ++ " E M T")
  where
    (h, r) = md `quotRem` 100
    end
      | r == 0 = "hundred"
      | r < 10 = "oh " ++ ones !! r
      | r < 20 = ones !! r
      | r `rem` 10 == 0 = tens !! (r `quot` 10)
      | otherwise = tens !! (r `quot` 10) ++ "-" ++ ones !! (r `rem` 10)
    ones =
      words
        "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen"
    tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

-- | The spoken English form of an instant's time of day.
spokenInstant :: Instant -> String
spokenInstant = either (const "") id . spoken . millidays -- millidays is always 0-999, so never ""

-- ---------- weeks, quarters and dates in words (SPEC section 3a) ----------

-- $labels
-- Weeks, weekdays and quarters are labels, and like every calendar's labels they count
-- from 1. The leap week (days 364-370 of a long year) belongs to no quarter: it is
-- \"the leap week\".
--
-- >>> dateInWords Quarter 2026 346
-- Right "the 11th Thursday of Q4 2026"
-- >>> dateInWords Display 2026 346
-- Right "Thursday \183 week 50 \183 Q4"
-- >>> parseWords "the first Thursday of Spring 2026"
-- Left SyntaxError
-- >>> parseWords "the 1st Thursday of Spring 2026"
-- Right (2026,94)

-- | The 1-based display labels of a day.
data Labels = Labels
  { isoWeek :: Int              -- ^ 1-53, the ISO 8601 week number
  , isoWeekday :: Int           -- ^ 1 = Monday ... 7 = Sunday
  , quarterNumber :: Maybe Int  -- ^ 1-4; 'Nothing' in the leap week
  , weekOfQuarter :: Maybe Int  -- ^ 1-13; 'Nothing' in the leap week
  , weekdayName :: String       -- ^ @\"Monday\"@ ... @\"Sunday\"@
  , isLeapWeek :: Bool          -- ^ days 364-370
  , moon :: Maybe Int           -- ^ 1-13, an optional four-week label; 'Nothing' in the leap week
  , dayOfMoon :: Maybe Int      -- ^ 1-28 (every moon begins on a Monday); 'Nothing' in the leap week
  }
  deriving (Eq, Show)

-- | English weekday names, Monday first.
weekdayNames :: [String]
weekdayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

-- | Casual names for Q1-Q4 (northern hemisphere; names for quarters, not astronomical
-- seasons). 'parseWords' also accepts @\"Autumn\"@ for Q4.
seasonNames :: [String]
seasonNames = ["Winter", "Spring", "Summer", "Fall"]

-- | The labels of a day (counting from 0) of a week-year; 'OutOfRange' if that day does
-- not exist.
--
-- >>> labels 2026 346
-- Right (Labels {isoWeek = 50, isoWeekday = 4, quarterNumber = Just 4, weekOfQuarter = Just 11, weekdayName = "Thursday", isLeapWeek = False, moon = Just 13, dayOfMoon = Just 11})
labels :: Integer -> Int -> Either EmtError Labels
labels wy d
  | not (weekYearOk wy) || d < 0 || toInteger d >= yearLengthRaw wy = Left OutOfRange
  | otherwise = Right (labelsOfDay d)

labelsOfDay :: Int -> Labels
labelsOfDay d =
  Labels
    { isoWeek = d `div` 7 + 1
    , isoWeekday = d `mod` 7 + 1
    , quarterNumber = if leap then Nothing else Just (d `div` 91 + 1)
    , weekOfQuarter = if leap then Nothing else Just (d `mod` 91 `div` 7 + 1)
    , weekdayName = weekdayNames !! (d `mod` 7) -- d is 0-370, so the index is 0-6
    , isLeapWeek = leap
    , moon = if leap then Nothing else Just (d `div` 28 + 1)
    , dayOfMoon = if leap then Nothing else Just (d `mod` 28 + 1)
    }
  where leap = d >= 364

-- | The labels of an instant's day.
instantLabels :: Instant -> Labels
instantLabels = labelsOfDay . day . fields

-- | An English ordinal: @ordinal 1@ is @\"1st\"@, @ordinal 11@ is @\"11th\"@, @ordinal 22@ is
-- @\"22nd\"@.
ordinal :: Int -> String
ordinal n = show n ++ suffix
  where
    suffix
      | n `mod` 100 >= 10 && n `mod` 100 <= 20 = "th"
      | otherwise = case n `mod` 10 of
          1 -> "st"
          2 -> "nd"
          3 -> "rd"
          _ -> "th"

-- | The written-out forms, shown for 2026\@346 (the reference's styles @day@, @quarter@,
-- @season@, @year@, @week@, @moon@ and @display@).
data WordStyle
  = DayNumber  -- ^ @\"2026 day 346\"@
  | Quarter    -- ^ @\"the 11th Thursday of Q4 2026\"@; in the leap week @\"leap Thursday 2026\"@
  | Season     -- ^ @\"the 11th Thursday of Fall 2026\"@ (casual); leap week as 'Quarter'
  | OfYear     -- ^ @\"the 50th Thursday of 2026\"@ (N is the ISO week)
  | OfWeek     -- ^ @\"Thursday of week 50, 2026\"@
  | Moon       -- ^ @\"moon 13, day 11, 2026\"@ (optional four-week moons); leap week as 'Quarter'
  | Display    -- ^ @\"Thursday · week 50 · Q4\"@, or @\"Monday · leap week\"@; not parsed
  deriving (Eq, Show, Enum, Bounded)

fmtYear :: Integer -> String
fmtYear y = (if y < 0 then "-" else "") ++ padLeft 4 (show (abs y))

-- | A day (counting from 0) of a week-year written out in English, exactly as SPEC
-- section 3a and the reference write it; 'OutOfRange' if that day does not exist.
dateInWords :: WordStyle -> Integer -> Int -> Either EmtError String
dateInWords style wy d = do
  l <- labels wy d
  let wd = weekdayName l
      y = fmtYear wy
      q = maybe "" show (quarterNumber l)
      woq = maybe "" ordinal (weekOfQuarter l)
      season = maybe "" (\n -> seasonNames !! (n - 1)) (quarterNumber l)
  Right $ case style of
    DayNumber -> y ++ " day " ++ padLeft 3 (show d)
    Display
      | isLeapWeek l -> wd ++ " \183 leap week"
      | otherwise -> wd ++ " \183 week " ++ show (isoWeek l) ++ " \183 Q" ++ q
    _ | isLeapWeek l && style `elem` [Quarter, Season, Moon] -> "leap " ++ wd ++ " " ++ y
    Quarter -> "the " ++ woq ++ " " ++ wd ++ " of Q" ++ q ++ " " ++ y
    Season -> "the " ++ woq ++ " " ++ wd ++ " of " ++ season ++ " " ++ y
    OfYear -> "the " ++ ordinal (isoWeek l) ++ " " ++ wd ++ " of " ++ y
    OfWeek -> wd ++ " of week " ++ show (isoWeek l) ++ ", " ++ y
    Moon -> "moon " ++ maybe "" show (moon l) ++ ", day " ++ maybe "" show (dayOfMoon l) ++ ", " ++ y

-- | An instant's day written out in English.
instantInWords :: WordStyle -> Instant -> String
instantInWords style t =
  either (const "") id (dateInWords style (weekYear f) (day f)) -- the instant's own day always exists
  where f = fields t

-- | The strict inverse of 'dateInWords' (every style except 'Display'): the week-year and
-- the day, counting from 0. Exact casing and single spaces are required, the ordinal
-- suffix must be the right one for the number, a quarter has 13 weeks, and the day must
-- exist in that week-year (@\"leap Thursday 2025\"@ is 'OutOfRange'); a year has 13 moons
-- of 28 days. @\"Autumn\"@ is
-- accepted as well as @\"Fall\"@. Free-form English is out of scope.
--
-- >>> parseWords "leap Thursday 2026"
-- Right (2026,367)
-- >>> parseWords "the 11st Thursday of Q4 2026"
-- Left SyntaxError
parseWords :: String -> Either EmtError (Integer, Int)
parseWords s = case [r | Just r <- map ($ s) [wordsDay, wordsOrdinal, wordsWeek, wordsLeap, wordsMoon]] of
  (r : _) -> r
  [] -> Left SyntaxError

-- Each of these returns Nothing when the string does not have its shape.

-- "2026 day 346"
wordsDay :: String -> Maybe (Either EmtError (Integer, Int))
wordsDay s = do
  let (neg, s1) = splitSign s
      (ds, s2) = span isDigit s1
  ddd <- stripPrefix " day " s2
  if length ds >= 4 && length ddd == 3 && all isDigit ddd then Just () else Nothing
  Just (wordsYear ((if neg then "-" else "") ++ ds) >>= \y -> inYear y (digitValue ddd))

-- "the 11th Thursday of Q4 2026", "... of Fall 2026", "the 50th Thursday of 2026"
wordsOrdinal :: String -> Maybe (Either EmtError (Integer, Int))
wordsOrdinal s = do
  s1 <- stripPrefix "the " s
  let (ds, s2) = span isDigit s1
  if length ds `elem` [1, 2] && take 1 ds /= "0" then Just () else Nothing
  let (suf, s3) = splitAt 2 s2
  if suf `elem` ["st", "nd", "rd", "th"] then Just () else Nothing
  (w, s4) <- weekdayToken =<< stripPrefix " " s3
  rest <- stripPrefix " of " s4
  let n = digitValue ds
      quarterly q yr
        | ordinal n /= ds ++ suf = Left SyntaxError
        | otherwise = do
            y <- wordsYear yr
            if n > 13 then Left OutOfRange else Right ()
            inYear y ((q - 1) * 91 + (n - 1) * 7 + w)
  case rest of
    'Q' : q : ' ' : yr | q >= '1' && q <= '4', isYearToken yr -> Just (quarterly (digitValue [q]) yr)
    _ | ((q, yr) : _) <- [(q, yr) | (q, name) <- seasons, Just (' ' : yr) <- [stripPrefix name rest]], isYearToken yr ->
          Just (quarterly q yr)
      | isYearToken rest ->
          Just $
            if ordinal n /= ds ++ suf
              then Left SyntaxError
              else wordsYear rest >>= \y -> inYear y ((n - 1) * 7 + w)
      | otherwise -> Nothing
  where seasons = zip [1 ..] seasonNames ++ [(4, "Autumn")]

-- "Thursday of week 50, 2026"
wordsWeek :: String -> Maybe (Either EmtError (Integer, Int))
wordsWeek s = do
  (w, s1) <- weekdayToken s
  s2 <- stripPrefix " of week " s1
  let (ds, s3) = span isDigit s2
  if length ds `elem` [1, 2] && take 1 ds /= "0" then Just () else Nothing
  yr <- stripPrefix ", " s3
  if isYearToken yr then Just () else Nothing
  Just (wordsYear yr >>= \y -> inYear y ((digitValue ds - 1) * 7 + w))

-- "leap Thursday 2026"
wordsLeap :: String -> Maybe (Either EmtError (Integer, Int))
wordsLeap s = do
  (w, s1) <- weekdayToken =<< stripPrefix "leap " s
  yr <- stripPrefix " " s1
  if isYearToken yr then Just () else Nothing
  Just (wordsYear yr >>= \y -> inYear y (364 + w))

-- "moon 13, day 11, 2026"
wordsMoon :: String -> Maybe (Either EmtError (Integer, Int))
wordsMoon s = do
  (mo, s1) <- smallNumber =<< stripPrefix "moon " s
  (dm, s2) <- smallNumber =<< stripPrefix ", day " s1
  yr <- stripPrefix ", " s2
  if isYearToken yr then Just () else Nothing
  Just $ do
    if mo > 13 || dm > 28 then Left OutOfRange else Right ()
    y <- wordsYear yr
    inYear y ((mo - 1) * 28 + dm - 1)

-- 1 or 2 digits, no leading zero, at the front: (value, the rest).
smallNumber :: String -> Maybe (Int, String)
smallNumber s =
  let (ds, rest) = span isDigit s
   in if length ds `elem` [1, 2] && take 1 ds /= "0" then Just (digitValue ds, rest) else Nothing

-- A weekday name at the front: (0 = Monday, the rest).
weekdayToken :: String -> Maybe (Int, String)
weekdayToken s = case [(i, r) | (i, name) <- zip [0 ..] weekdayNames, Just r <- [stripPrefix name s]] of
  (x : _) -> Just x
  [] -> Nothing

-- The whole string is an optional '-' and at least four ASCII digits.
isYearToken :: String -> Bool
isYearToken s = length ds >= 4 && all isDigit ds
  where ds = snd (splitSign s)

-- A year token as a week-year: no "-0000", no leading zero beyond four digits.
wordsYear :: String -> Either EmtError Integer
wordsYear s
  | (neg && all (== '0') ds) || (length ds > 4 && take 1 ds == "0") = Left SyntaxError
  | length ds > 9 = Left OutOfRange -- checked before conversion
  | otherwise = Right ((if neg then negate else id) (digitsToInteger ds))
  where (neg, ds) = splitSign s

inYear :: Integer -> Int -> Either EmtError (Integer, Int)
inYear y d
  | weekYearOk y && d >= 0 && toInteger d < yearLengthRaw y = Right (y, d)
  | otherwise = Left OutOfRange

digitValue :: String -> Int
digitValue = fromInteger . digitsToInteger

-- ---------- recurrences ----------

-- | The day number (counting from 0) of the nth given weekday (1 = Monday ... 7 = Sunday)
-- of a quarter (1-4). @n@ is 1-13, or -1 to -13 counting from the end: the last Friday
-- of a quarter is its 13th. Every quarter has exactly 13 weeks, so the answer is the
-- same every year (\"every third Monday of the quarter\" is days 14, 105, 196, 287).
--
-- >>> nthWeekdayOfQuarter 2026 4 11 4
-- Right 346
-- >>> nthWeekdayOfQuarter 2026 2 1 4
-- Right 94
nthWeekdayOfQuarter :: Integer -> Int -> Int -> Int -> Either EmtError Int
nthWeekdayOfQuarter wy q n wd
  | not (weekYearOk wy) || q < 1 || q > 4 || wd < 1 || wd > 7 || n == 0 || n < -13 || n > 13 = Left OutOfRange
  | otherwise = Right ((q - 1) * 91 + wk * 7 + wd - 1)
  where wk = if n > 0 then n - 1 else 13 + n

-- | The day number of the nth given weekday of a week-year: @n@ is 1-52 (1-53 in a long
-- year, where it equals the ISO week), or negative counting from the end.
--
-- >>> nthWeekdayOfYear 2026 50 4
-- Right 346
-- >>> nthWeekdayOfYear 2025 53 4
-- Left OutOfRange
nthWeekdayOfYear :: Integer -> Int -> Int -> Either EmtError Int
nthWeekdayOfYear wy n wd = do
  len <- yearLength wy
  let weeks = len `div` 7
      wk = if n > 0 then n - 1 else weeks + n
  if wd < 1 || wd > 7 || n == 0 || n < -weeks || n > weeks then Left OutOfRange else Right (wk * 7 + wd - 1)

-- | The start (00:00 UTC) of the next nth weekday of a quarter strictly after an instant.
--
-- >>> fmap dateStamp (nextQuarterly 3 1 =<< parseInstant "2026@346.534")
-- Right "2027@014"
nextQuarterly :: Int -> Int -> Instant -> Either EmtError Instant
nextQuarterly n wd t = go [(yy, q) | yy <- [y, y + 1], q <- [1 .. 4]]
  where
    y = weekYear (fields t)
    go [] = Left OutOfRange -- only past the end of the supported range
    go ((yy, q) : more) = do
      d <- nthWeekdayOfQuarter yy q n wd
      case fromWeekYearDay yy d 0 of
        Right c | c > t -> Right c
        Right _ -> go more
        Left e -> Left e

-- ---------- parsing (strict) ----------

-- The earliest whole nanosecond inside [units/scale, (units+1)/scale) days; if the
-- interval is narrower than a nanosecond and contains none, the floor of its start.
earliest :: Integer -> Integer -> Integer
earliest units scale
  | c * scale < start + nanosPerDay = c
  | otherwise = start `div` scale
  where
    start = units * nanosPerDay
    c = negate (negate start `div` scale) -- ceiling

digitsToInteger :: String -> Integer
digitsToInteger = foldl (\acc ch -> acc * 10 + toInteger (fromEnum ch - fromEnum '0')) 0

fracToNanos :: String -> Integer
fracToNanos "" = 0
fracToNanos ds = earliest (digitsToInteger ds) (10 ^ length ds)

-- "" or '.' followed by 1..limit digits -> the digits.
optionalFraction :: Int -> String -> Maybe String
optionalFraction _ "" = Just ""
optionalFraction limit ('.' : ds)
  | not (null ds) && all isDigit ds && length ds <= limit = Just ds
optionalFraction _ _ = Nothing

splitSign :: String -> (Bool, String)
splitSign ('-' : rest) = (True, rest)
splitSign s = (False, s)

parseStamp :: Bool -> String -> Either EmtError Instant
parseStamp url s0 = do
  let (neg, s1) = splitSign s0
      (year, s2) = span isDigit s1
  if length year < 4 then Left SyntaxError else Right ()
  s3 <- case () of
    _ | Just r <- stripPrefix "@" s2 -> Right r
      | url, Just r <- stripPrefix "%40" s2 -> Right r
      | Just r <- stripPrefix "emt" s2 -> Right r
      | otherwise -> Left SyntaxError
  let (d, s4) = splitAt 3 s3
  if length d == 3 && all isDigit d then Right () else Left SyntaxError
  frac <- maybe (Left SyntaxError) Right (optionalFraction maxPrecision s4)
  if (length year > 4 && take 1 year == "0") || (neg && all (== '0') year) then Left SyntaxError else Right ()
  if length year > 9 then Left OutOfRange else Right ()
  let wy = (if neg then negate else id) (digitsToInteger year)
  fromWeekYearDay wy (fromInteger (digitsToInteger d)) (fracToNanos frac)

parseMjd :: String -> Either EmtError Instant
parseMjd s0 = do
  let s1 = maybe (drop 3 s0) id (stripPrefix "MJD " s0)
      (neg, s2) = splitSign s1
      (whole, s3) = span isDigit s2
  if null whole then Left SyntaxError else Right ()
  frac <- maybe (Left SyntaxError) Right (optionalFraction maxPrecision s3)
  if length whole > 1 && take 1 whole == "0" then Left SyntaxError else Right ()
  -- the length check comes first, so a long digit string is rejected before it is converted
  if length whole > 15 then Left OutOfRange else Right ()
  let units = digitsToInteger (whole ++ frac)
  if neg && units == 0 then Left SyntaxError else Right ()
  fromUnixNanos (earliest (if neg then negate units else units) (10 ^ length frac) - mjdUnixEpoch * nanosPerDay)

parseAny :: Bool -> String -> Either EmtError Instant
parseAny url s
  | "mjd" `isPrefixOf` s || "MJD" `isPrefixOf` s = parseMjd s
  | otherwise = parseStamp url s

-- | Parses a stamp (@"2026\@346.534"@), a date (@"2026\@346"@), the restricted form
-- (@"2026emt346.534"@) or a labelled day count (@"mjd61384.534"@, @"MJD 61384.534"@).
--
-- The result is the earliest nanosecond inside the interval the string names (for up to
-- 11 fraction digits that is exactly the interval's start), so
-- @parseInstant (stamp p t) == Right t@ for @p >= 14@ and a parsed string formats back
-- to itself.
--
-- Parsing is strict: the whole string must match, with no surrounding white space, no
-- sign on non-negative years, ASCII digits only, and the day must exist in that
-- week-year. The short form, the clock form, a time alone and the URL form (see
-- 'parseUrl') are rejected.
--
-- >>> fmap unixNanos (parseInstant "2026@346.534")
-- Right 1796906937600000000
-- >>> parseInstant "2025@364"
-- Left OutOfRange
-- >>> parseInstant "@346.534"
-- Left SyntaxError
parseInstant :: String -> Either EmtError Instant
parseInstant = parseAny False

-- | 'parseInstant' that also accepts the URL spelling @"2026%40346.534"@.
parseUrl :: String -> Either EmtError Instant
parseUrl = parseAny True

-- | Parses a time alone (@"534emt"@, @"534.12emt"@, or the prose form @"534 EMT"@) into
-- nanoseconds since the start of the day. A time alone is not an instant.
parseTime :: String -> Either EmtError Integer
parseTime s = do
  body <- case () of
    _ | " EMT" `isSuffixOf` s -> Right (take (length s - 4) s)
      | "emt" `isSuffixOf` s -> Right (take (length s - 3) s)
      | otherwise -> Left SyntaxError
  let (md, rest) = splitAt 3 body
  if length md == 3 && all isDigit md then Right () else Left SyntaxError
  decimals <- maybe (Left SyntaxError) Right (optionalFraction (maxPrecision - 3) rest)
  Right (fracToNanos (md ++ decimals))

-- | Whether a string is a valid stamp or date in the @\@@ form.
--
-- A stamp has the shape of an e-mail address and of @user\@host@, and e-mail validators
-- accept it. Check this first wherever text is classified as an address, a host or a
-- mention, and never auto-link a stamp (SPEC section 4).
isStamp :: String -> Bool
isStamp s = '@' `elem` s && either (const False) (const True) (parseStamp False s)

-- ---------- durations ----------

-- | The units of duration (SPEC section 3b), largest first. Read a clock digit by digit:
-- @.534@ is 5 deci, 3 centi, 4 milli.
data DurationUnit
  = Days       -- ^ @d@, 24 h
  | Decidays   -- ^ @dd@, 2 h 24 min
  | Centidays  -- ^ @cd@, 14 min 24 s
  | Millidays  -- ^ @md@, 86.4 s
  | Microdays  -- ^ @ud@, 0.0864 s; the micro sign @µd@ is read but never written
  deriving (Eq, Show, Enum, Bounded)

-- | The length of each unit in nanoseconds (integers; 'nanosPerDay' is the day).
nanosPerDeciday, nanosPerCentiday, nanosPerMilliday, nanosPerMicroday :: Integer
nanosPerDeciday = nanosPerDay `div` 10
nanosPerCentiday = nanosPerDay `div` 100
nanosPerMilliday = nanosPerDay `div` 1000
nanosPerMicroday = nanosPerDay `div` 1000000

-- | The length of a unit in nanoseconds.
--
-- >>> map unitNanos [minBound .. maxBound]
-- [86400000000000,8640000000000,864000000000,86400000000,86400000]
unitNanos :: DurationUnit -> Integer
unitNanos u = nanosPerDay `div` fst (unitScale u)

-- | The symbol written after the number: @d@, @dd@, @cd@, @md@, @ud@.
unitSymbol :: DurationUnit -> String
unitSymbol = snd . unitScale

-- | The largest number of integer digits 'parseDuration' accepts.
maxDurationDigits :: Int
maxDurationDigits = 40

unitScale :: DurationUnit -> (Integer, String)
unitScale Days = (1, "d")
unitScale Decidays = (10, "dd")
unitScale Centidays = (100, "cd")
unitScale Millidays = (1000, "md")
unitScale Microdays = (1000000, "ud")

-- | Writes a number of nanoseconds in any unit with the given number of fraction digits
-- (0-18), truncated toward zero.
--
-- >>> formatDuration Millidays 1 5400000000000
-- Right "62.5md"
-- >>> formatDuration Centidays 0 1800000000000
-- Right "2cd"
formatDuration :: DurationUnit -> Int -> Integer -> Either EmtError String
formatDuration unit p ns
  | p < 0 || p > maxPrecision = Left BadPrecision
  | otherwise =
      Right $
        (if ns < 0 && units /= 0 then "-" else "") ++ show whole
          ++ (if p > 0 then '.' : padLeft p (show frac) else "")
          ++ suffix
  where
    (scale, suffix) = unitScale unit
    units = abs ns * scale * 10 ^ p `quot` nanosPerDay
    (whole, frac) = units `quotRem` (10 ^ p)

-- | Parses a duration written in decimal days (@"0.0625d"@), decidays (@"1dd"@),
-- centidays (@"2cd"@), millidays (@"62.5md"@) or microdays (@"10ud"@, also with the
-- micro sign) into signed nanoseconds. The magnitude
-- is the smallest one inside the interval the digits name (else truncated toward zero),
-- so a formatted duration parses back to a value that formats identically, and 14
-- fraction digits of a day carry a nanosecond duration exactly. Strict: an optional @-@, digits with no leading zeros beyond a single
-- @0@, an optional @.@ with 1 to 18 digits, then the unit; no white space. More than 40
-- integer digits is 'OutOfRange'.
--
-- >>> parseDuration "62.5md"
-- Right 5400000000000
parseDuration :: String -> Either EmtError Integer
parseDuration s = do
  (body, scale) <- case () of
    _ | "dd" `isSuffixOf` s -> Right (take (length s - 2) s, 10)
      | "cd" `isSuffixOf` s -> Right (take (length s - 2) s, 100)
      | "md" `isSuffixOf` s -> Right (take (length s - 2) s, 1000)
      | "ud" `isSuffixOf` s -> Right (take (length s - 2) s, 1000000)
      | "\181d" `isSuffixOf` s -> Right (take (length s - 2) s, 1000000)
      | "d" `isSuffixOf` s -> Right (take (length s - 1) s, 1)
      | otherwise -> Left SyntaxError
  let (neg, s1) = splitSign body
      (whole, s2) = span isDigit s1
  if null whole || (length whole > 1 && take 1 whole == "0") then Left SyntaxError else Right ()
  frac <- maybe (Left SyntaxError) Right (optionalFraction maxPrecision s2)
  -- No real duration needs more than 40 integer digits (10^40 days is far beyond any
  -- instant). The bound keeps a long untrusted string from costing quadratic time.
  if length (take (maxDurationDigits + 1) whole) > maxDurationDigits then Left OutOfRange else Right ()
  -- the same rule as for instants, applied to the magnitude
  let ns = earliest (digitsToInteger (whole ++ frac)) (scale * 10 ^ length frac)
  Right (if neg then negate ns else ns)

-- | The two ways of naming units in words.
data DurationStyle
  = ShortNames   -- ^ everyday: @day@\/@days@, and @deci@, @centi@, @milli@, @micro@ with no plural
  | FormalNames  -- ^ @day@\/@days@, @deciday@\/@decidays@, ... @microday@\/@microdays@
  deriving (Eq, Show, Enum, Bounded)

-- (singular, plural) names of a unit in a style.
unitNames :: DurationStyle -> DurationUnit -> (String, String)
unitNames _ Days = ("day", "days")
unitNames ShortNames u = (n, n) where n = take (length (formalSingular u) - 3) (formalSingular u)
unitNames FormalNames u = (formalSingular u, formalSingular u ++ "s")

formalSingular :: DurationUnit -> String
formalSingular u = case u of
  Days -> "day"
  Decidays -> "deciday"
  Centidays -> "centiday"
  Millidays -> "milliday"
  Microdays -> "microday"

-- | The largest unit of which a duration holds at least one whole (microdays below that).
autoUnit :: Integer -> DurationUnit
autoUnit ns = case [u | u <- [minBound .. maxBound], abs ns >= unitNanos u] of
  (u : _) -> u
  [] -> Microdays

-- | A duration in words (SPEC section 3b): the number exactly as 'formatDuration' writes
-- it (truncated toward zero, the given number of decimals), a space, and the unit's
-- name, singular only when the number is exactly @1@ or @-1@. 'Nothing' as the unit
-- picks the largest unit holding one whole: 30 minutes is "2 centi", 3 hours "1 deci".
--
-- >>> durationInWords ShortNames Nothing 0 1800000000000
-- Right "2 centi"
-- >>> durationInWords FormalNames (Just Centidays) 0 1800000000000
-- Right "2 centidays"
-- >>> durationInWords FormalNames (Just Days) 1 43200000000000
-- Right "0.5 days"
durationInWords :: DurationStyle -> Maybe DurationUnit -> Int -> Integer -> Either EmtError String
durationInWords style unit p ns = do
  let u = maybe (autoUnit ns) id unit
      (one, many) = unitNames style u
  text <- formatDuration u p ns
  let num = take (length text - length (unitSymbol u)) text
  Right (num ++ " " ++ (if dropWhile (== '-') num == "1" then one else many))

-- | The strict inverse of 'durationInWords', for both styles: exact spacing and lower
-- case, a singular name only with the number @1@ or @-1@ and a plural never with it.
-- The result follows the same earliest-instant rule as 'parseDuration'.
--
-- >>> parseDurationWords "2 centi"
-- Right 1728000000000
-- >>> parseDurationWords "1 days"
-- Left SyntaxError
parseDurationWords :: String -> Either EmtError Integer
parseDurationWords s = case break (== ' ') s of
  (num, ' ' : word)
    | not (null word) && all (\c -> c >= 'a' && c <= 'z') word
    , numberShape num
    , ((u, needs) : _) <- [(u, needs) | (w, u, needs) <- wordTable, w == word] ->
        let one = dropWhile (== '-') num == "1"
         in case needs of
              Just True | not one -> Left SyntaxError
              Just False | one -> Left SyntaxError
              _ -> parseDuration (num ++ unitSymbol u)
  _ -> Left SyntaxError
  where
    -- -?[0-9]+(\.[0-9]{1,18})?
    numberShape n =
      let (ds, rest) = span isDigit (snd (splitSign n))
       in not (null ds) && optionalFraction maxPrecision rest /= Nothing
    -- (word, unit, Just True = singular only, Just False = plural only, Nothing = either)
    wordTable =
      [ (w, u, needs)
      | u <- [minBound .. maxBound]
      , (w, needs) <-
          if u == Days
            then [("day", Just True), ("days", Just False)]
            else
              let (f1, fn) = unitNames FormalNames u
                  (sh, _) = unitNames ShortNames u
               in [(f1, Just True), (fn, Just False), (sh, Nothing)]
      ]

-- ---------- adapters: everything goes through the instant ----------

-- | From a t'UTCTime', floored to the nanosecond (a t'UTCTime' has picosecond
-- resolution). Fails only beyond the EMT range.
fromUTCTime :: UTCTime -> Either EmtError Instant
fromUTCTime = fromUnixNanos . fromNominalDiffTime . utcTimeToPOSIXSeconds

-- | As a t'UTCTime'. Exact.
toUTCTime :: Instant -> UTCTime
toUTCTime (Instant ns) = posixSecondsToUTCTime (toNominalDiffTime ns)

-- | The UTC calendar 'Day'. (A 'Day' /is/ a Modified Julian Day number, so this is
-- 'mjdDay'.) Its Gregorian year can differ from 'weekYear'.
toDay :: Instant -> Day
toDay t = ModifiedJulianDay (unixDay t + mjdUnixEpoch)

-- | The start of a UTC calendar 'Day'.
fromDay :: Day -> Either EmtError Instant
fromDay d = fromUnixDay (toModifiedJulianDay d - mjdUnixEpoch) 0

-- | A 'NominalDiffTime' (picosecond resolution) as nanoseconds, floored.
fromNominalDiffTime :: NominalDiffTime -> Integer
fromNominalDiffTime d = floor (toRational d * 1000000000)

-- | Nanoseconds as a 'NominalDiffTime'. Exact.
toNominalDiffTime :: Integer -> NominalDiffTime
toNominalDiffTime ns = fromRational (toRational ns / 1000000000)

-- | The current instant from the system clock.
getCurrentInstant :: IO Instant
getCurrentInstant = Instant . fromNominalDiffTime <$> getPOSIXTime
