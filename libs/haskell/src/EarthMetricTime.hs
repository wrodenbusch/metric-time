-- |
-- Earth Metric Time (<https://earthmetrictime.com>): one decimal clock and one calendar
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
-- here is called plain @year@. Days, weeks, weekdays and quarters count from 0.
--
-- An 'Instant' wraps an 'Integer' count of nanoseconds since the Unix epoch (POSIX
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
  , formatDuration
  , parseDuration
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
spokenInstant = either (const "") id . spoken . millidays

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
  let units = digitsToInteger (whole ++ frac)
  if neg && units == 0 then Left SyntaxError else Right ()
  if length whole > 15 then Left OutOfRange else Right ()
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

-- | Units for writing durations. Decidays and centidays are always written as words.
data DurationUnit
  = Days       -- ^ @d@
  | Millidays  -- ^ @md@ (86.4 s)
  | Microdays  -- ^ @ud@ (86.4 ms); the micro sign is never written
  deriving (Eq, Show, Enum, Bounded)

unitScale :: DurationUnit -> (Integer, String)
unitScale Days = (1, "d")
unitScale Millidays = (1000, "md")
unitScale Microdays = (1000000, "ud")

-- | Writes a number of nanoseconds as decimal days, millidays or microdays with the
-- given number of fraction digits (0-18), truncated toward zero.
--
-- >>> formatDuration Millidays 1 5400000000000
-- Right "62.5md"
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

-- | Parses a duration written in decimal days (@"0.0625d"@), millidays (@"62.5md"@) or
-- microdays (@"10ud"@, also with the micro sign) into signed nanoseconds. The magnitude
-- is the smallest one inside the interval the digits name (else truncated toward zero),
-- so a formatted duration parses back to a value that formats identically, and 14
-- fraction digits of a day carry a nanosecond duration exactly. Strict: an optional @-@, digits with no leading zeros beyond a single
-- @0@, an optional @.@ with 1 to 18 digits, then the unit; no white space.
--
-- >>> parseDuration "62.5md"
-- Right 5400000000000
parseDuration :: String -> Either EmtError Integer
parseDuration s = do
  (body, scale) <- case () of
    _ | "md" `isSuffixOf` s -> Right (take (length s - 2) s, 1000)
      | "ud" `isSuffixOf` s -> Right (take (length s - 2) s, 1000000)
      | "\181d" `isSuffixOf` s -> Right (take (length s - 2) s, 1000000)
      | "d" `isSuffixOf` s -> Right (take (length s - 1) s, 1)
      | otherwise -> Left SyntaxError
  let (neg, s1) = splitSign body
      (whole, s2) = span isDigit s1
  if null whole || (length whole > 1 && take 1 whole == "0") then Left SyntaxError else Right ()
  frac <- maybe (Left SyntaxError) Right (optionalFraction maxPrecision s2)
  -- the same rule as for instants, applied to the magnitude
  let ns = earliest (digitsToInteger (whole ++ frac)) (scale * 10 ^ length frac)
  Right (if neg then negate ns else ns)

-- ---------- adapters: everything goes through the instant ----------

-- | From a 'UTCTime', floored to the nanosecond (a 'UTCTime' has picosecond
-- resolution). Fails only beyond the EMT range.
fromUTCTime :: UTCTime -> Either EmtError Instant
fromUTCTime = fromUnixNanos . fromNominalDiffTime . utcTimeToPOSIXSeconds

-- | As a 'UTCTime'. Exact.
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
