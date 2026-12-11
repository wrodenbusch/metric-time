-- | Test suite: loads the shared vectors (path as the first argument, or the verbatim
-- copy test/vectors.json that ships in the package) and checks every section, then
-- properties and behaviour. In the repository layout it also checks that the copy is
-- byte-for-byte the same as ../../vectors/vectors.json.
module Main (main) where

import Control.Exception (ErrorCall, evaluate, try)
import qualified Data.ByteString as B
import Data.Maybe (isNothing)
import Data.Time.Clock (diffUTCTime, getCurrentTime)
import System.Directory (doesFileExist)
import Control.Monad (forM_, unless, when)
import Data.IORef
import Data.List (isInfixOf, isPrefixOf)
import Data.Time.Calendar (Day (..), fromGregorian, toGregorian)
import Data.Time.Calendar.WeekDate (toWeekDate)
import Data.Time.Clock (UTCTime (..), secondsToDiffTime)
import EarthMetricTime
import JsonMin
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO

type Check = Bool -> String -> IO ()

ok :: Either EmtError a -> a
ok = either (\e -> error ("unexpected " ++ show e)) id

inst :: String -> Instant
inst = ok . fromUnixNanos . read

main :: IO ()
main = do
  args <- getArgs
  let path = case args of
        (p : _) -> p
        [] -> "test/vectors.json"
  h <- openFile path ReadMode
  hSetEncoding h utf8
  v <- parseJson <$> hGetContents h
  checks <- newIORef (0 :: Int)
  failures <- newIORef (0 :: Int)
  let check :: Check
      check good what = do
        modifyIORef' checks (+ 1)
        unless good $ do
          n <- atomicModifyIORef' failures (\x -> (x + 1, x + 1))
          when (n <= 25) $ hPutStrLn stderr ("FAIL: " ++ what)
      eq :: (Eq a, Show a) => a -> a -> String -> IO ()
      eq got want what = check (got == want) (what ++ ": got " ++ show got ++ ", want " ++ show want)
      rows key n = do
        let list = arr (v .: key)
        eq (length list) n ("number of " ++ key ++ " cases")
        return list

  -- The copy must not drift from the shared file (checked only where the repository is).
  repo <- doesFileExist "../../vectors/vectors.json"
  when (null args && repo) $ do
    same <- (==) <$> B.readFile "test/vectors.json" <*> B.readFile "../../vectors/vectors.json"
    check same "test/vectors.json is a verbatim copy of ../../vectors/vectors.json"
    putStrLn "vectors: test/vectors.json is identical to ../../vectors/vectors.json"
  eq (str (v .: "spec_version")) "1.0-draft7" "spec_version"

  -- ---------- instants ----------
  instants <- rows "instants" 6576
  forM_ instants $ \r -> do
    let s = str . (r .:)
        i key = fromInteger (int (r .: key)) :: Int
        t = inst (s "unix_ns")
        f = fields t
        want =
          Fields
            { weekYear = int (r .: "week_year"), day = i "day", nsOfDay = read (s "ns_of_day")
            , weekday = i "weekday", week = i "week", quarter = i "quarter"
            , leapWeek = bool (r .: "leap_week"), longYear = bool (r .: "long_year"), mjdDay = int (r .: "mjd_day")
            }
        ident = s "unix_ns"
    eq f want ident
    eq (show (unixNanos t)) ident "unixNanos"
    eq (unixDay t) (mjdDay want - 40587) (ident ++ " unixDay")
    forM_
      [ (dateStamp t, "date"), (stamp 0 t, "date"), (stamp 3 t, "stamp3"), (stamp 5 t, "stamp5"), (stamp 9 t, "stamp9")
      , (restricted 3 t, "restricted3"), (urlStamp 3 t, "url3"), (shortStamp 3 t, "short3"), (timeOfDay 3 t, "time3")
      , (timeOfDay 5 t, "time5"), (clockFace 3 t, "clock3"), (clockFace 5 t, "clock5"), (mjd 0 t, "mjd0")
      , (mjd 3 t, "mjd3"), (mjd 5 t, "mjd5")
      ]
      $ \(got, key) -> eq got (s key) (ident ++ " " ++ key)
    -- Every parseable form names an interval that contains the instant.
    forM_ [("date", 0), ("stamp3", 3), ("stamp5", 5), ("stamp9", 9), ("restricted3", 3), ("mjd0", 0), ("mjd3", 3), ("mjd5", 5)] $
      \(key, p) -> case parseInstant (s key) of
        Right back ->
          let diff = diffNanos t back
           in check (diff >= 0 && diff * 10 ^ (p :: Int) < nanosPerDay) (s key ++ " names an interval containing " ++ ident)
        Left e -> check False (s key ++ ": " ++ show e)
    eq (parseInstant (s "url3")) (Left SyntaxError) "the URL form is rejected by parseInstant"
    eq (parseUrl (s "url3")) (parseInstant (s "stamp3")) "parseUrl"
    check (either (const False) (<= nsOfDay want) (parseTime (s "time5"))) ("parseTime " ++ s "time5")
    -- The time package: exact both ways, and its own ISO week calendar agrees on every row.
    let utc = toUTCTime t
        (isoY, isoW, isoD) = toWeekDate (utctDay utc)
    eq (fromUTCTime utc) (Right t) (ident ++ " UTCTime round trip")
    eq (isoY, isoW - 1, isoD - 1) (weekYear want, week want, weekday want) (ident ++ " toWeekDate")
    eq (toDay t) (utctDay utc) (ident ++ " toDay")
    eq (toModifiedJulianDay (toDay t)) (mjdDay want) (ident ++ " Day is the MJD day")
    eq (fromDay (toDay t)) (fromUnixDay (unixDay t) 0) (ident ++ " fromDay")
    eq (parseInstant (show t)) (Right t) (ident ++ " show round-trips")
    let l = instantLabels t
    eq (isoWeek l, isoWeekday l, isLeapWeek l) (week want + 1, weekday want + 1, leapWeek want) (ident ++ " labels")
    eq (quarterNumber l) (if leapWeek want then Nothing else Just (quarter want + 1)) (ident ++ " quarterNumber")
  putStrLn ("instants: " ++ show (length instants) ++ " rows checked field-for-field, 0 skipped; all also checked against Data.Time (toWeekDate, UTCTime, Day)")

  -- ---------- parsing ----------
  pok <- rows "parse_ok" 29
  forM_ pok $ \c -> eq (fmap unixNanos (parseInstant (str (c .: "input")))) (Right (read (str (c .: "unix_ns")))) (str (c .: "input"))
  pbad <- rows "parse_bad" 41
  forM_ pbad $ \c -> check (either (`elem` [SyntaxError, OutOfRange]) (const False) (parseInstant (str c))) ("parse_bad " ++ show (str c))
  purl <- rows "parse_url_ok" 3
  forM_ purl $ \c -> eq (fmap unixNanos (parseUrl (str (c .: "input")))) (Right (read (str (c .: "unix_ns")))) (str (c .: "input"))
  tok <- rows "time_ok" 9
  forM_ tok $ \c -> eq (parseTime (str (c .: "input"))) (Right (read (str (c .: "ns_of_day")))) (str (c .: "input"))
  tbad <- rows "time_bad" 17
  forM_ tbad $ \c -> eq (parseTime (str c)) (Left SyntaxError) ("time_bad " ++ show (str c))

  -- ---------- years ----------
  years <- rows "years" 863
  forM_ years $ \c -> do
    let y = int (c .: "week_year")
        len = fromInteger (int (c .: "length")) :: Int
    eq (yearStart y) (Right (int (c .: "start_unix_day"))) ("yearStart " ++ show y)
    eq (yearLength y) (Right len) ("yearLength " ++ show y)
    eq (isLongYear y) (len == 371) ("isLongYear " ++ show y)
    let first = fields (ok (fromWeekYearDay y 0 0))
        lastDay = fields (ok (fromWeekYearDay y (len - 1) (nanosPerDay - 1)))
    check (weekday first == 0 && day first == 0 && weekYear first == y) ("day 0 of " ++ show y)
    check (weekYear lastDay == y && day lastDay == len - 1 && weekday lastDay == 6) ("last day of " ++ show y)
    eq (fromWeekYearDay y len 0) (Left OutOfRange) ("day " ++ show len ++ " of " ++ show y)
  plus <- rows "plus_years" 9
  forM_ plus $ \c -> do
    let y = int (c .: "week_year")
        d = fromInteger (int (c .: "day")) :: Int
        n = int (c .: "years")
        wantY = int (c .: "result_week_year")
        wantD = fromInteger (int (c .: "result_day")) :: Int
        clamped = bool (c .: "clamped")
    eq (plusYearsFields Clamp n y d) (Right (wantY, wantD, clamped)) "plus_years"
    eq (plusYearsFields ErrorOnOverflow n y d) (if clamped then Left NoSuchDay else Right (wantY, wantD, False)) "plus_years strict"
    let to = fields (ok (plusYears Clamp n (ok (fromWeekYearDay y d 46137600000000))))
    eq (weekYear to, day to, nsOfDay to) (wantY, wantD, 46137600000000) "plusYears on an instant"

  -- ---------- durations ----------
  durs <- rows "durations" 9
  forM_ durs $ \c -> do
    let ns = read (str (c .: "ns")) :: Integer
    forM_ [(Days, 3, "d3"), (Days, 6, "d6"), (Millidays, 1, "md1"), (Millidays, 0, "md0"), (Microdays, 0, "ud0")] $
      \(u, p, key) -> eq (formatDuration u p ns) (Right (str (c .: key))) (key ++ " of " ++ show ns)
  dok <- rows "duration_ok" 27
  forM_ dok $ \c -> eq (parseDuration (str (c .: "input"))) (Right (read (str (c .: "ns")))) (str (c .: "input"))
  dbad <- rows "duration_bad" 26
  forM_ dbad $ \c -> eq (parseDuration (str c)) (Left SyntaxError) ("duration_bad " ++ show (str c))

  -- ---------- units of duration (draft 7) ----------
  us <- rows "units" 5
  let unitBy sym = lookup sym [(unitSymbol u, u) | u <- [minBound .. maxBound :: DurationUnit]]
  eq (map (\c -> (str (c .: "symbol"), read (str (c .: "ns")) :: Integer)) us) [(unitSymbol u, unitNanos u) | u <- [minBound .. maxBound]] "units: symbols and nanoseconds, in order"
  eq (map (\c -> str (c .: "name")) us) ["DAY", "DECIDAY", "CENTIDAY", "MILLIDAY", "MICRODAY"] "units: names"
  eq [nanosPerDay, nanosPerDeciday, nanosPerCentiday, nanosPerMilliday, nanosPerMicroday] (map (\c -> read (str (c .: "ns"))) us) "unit constants"
  du <- rows "duration_units" 52
  forM_ du $ \c -> do
    let ns = read (str (c .: "ns")) :: Integer
    forM_ [(Decidays, 0, "dd0"), (Decidays, 3, "dd3"), (Decidays, 13, "dd13"), (Centidays, 0, "cd0"), (Centidays, 2, "cd2"), (Centidays, 12, "cd12")] $
      \(u, p, key) -> do
        let text = str (c .: key)
        eq (formatDuration u p ns) (Right text) (key ++ " of " ++ show ns)
        eq (parseDuration text) (Right (read (str (c .: ("parsed_" ++ key))))) ("parseDuration " ++ text)
  dw <- rows "duration_words" 50
  forM_ dw $ \c -> do
    let ns = read (str (c .: "ns")) :: Integer
    eq (durationInWords ShortNames Nothing 0 ns, durationInWords FormalNames Nothing 0 ns) (Right (str (c .: "auto_short")), Right (str (c .: "auto_formal"))) ("auto words of " ++ show ns)
    forM_ [("cd", 0), ("cd", 2), ("dd", 1), ("d", 3), ("md", 0), ("ud", 0)] $ \(sym, p) ->
      forM_ [(ShortNames, "short"), (FormalNames, "formal")] $ \(st, sk) -> do
        let key = sk ++ "_" ++ sym ++ show (p :: Int)
            text = str (c .: key)
        eq (durationInWords st (unitBy sym) p ns) (Right text) (key ++ " of " ++ show ns)
        -- and it reads back to what parseDuration gives for the same digits
        eq (parseDurationWords text) (parseDuration (takeWhile (/= ' ') text ++ sym)) ("parseDurationWords " ++ show text)
  dwok <- rows "duration_words_ok" 19
  forM_ dwok $ \c -> eq (parseDurationWords (str (c .: "input"))) (Right (read (str (c .: "ns")))) (str (c .: "input"))
  dwbad <- rows "duration_words_bad" 24
  forM_ dwbad $ \c -> check (either (`elem` [SyntaxError, OutOfRange]) (const False) (parseDurationWords (str c))) ("duration_words_bad " ++ show (str c))
  putStrLn ("durations: " ++ show (length du) ++ " in dd and cd, " ++ show (length dw) ++ " in words (14 forms each), " ++ show (length dwok) ++ " + " ++ show (length dwbad) ++ " read")

  -- ---------- duration_roundtrip ----------
  drt <- rows "duration_roundtrip" 200
  forM_ drt $ \c -> do
    let ns = read (str (c .: "ns")) :: Integer
    forM_ [("d18", Days, 18), ("d14", Days, 14), ("md15", Millidays, 15), ("ud12", Microdays, 12), ("d6", Days, 6)] $
      \(key, u, p) -> do
        let text = str (c .: key)
            want = read (str (c .: ("parsed_" ++ key))) :: Integer
            again = ok (formatDuration u p want)
        eq (formatDuration u p ns) (Right text) ("format " ++ key)
        eq (parseDuration text) (Right want) ("parseDuration " ++ text)
        check (again == text || '-' : again == text) ("format(parse(s)) == s for " ++ text)
        when (key /= "d6") $ eq want ns (text ++ " carries the duration exactly")

  -- ---------- roundtrip ----------
  rt <- rows "roundtrip" 407
  forM_ rt $ \c -> do
    let t = inst (str (c .: "unix_ns"))
    forM_ [12, 14, 18 :: Int] $ \p -> do
      let want = inst (str (c .: ("parsed" ++ show p)))
          st = str (c .: ("stamp" ++ show p))
          mj = str (c .: ("mjd" ++ show p))
      eq (stamp p t, mjd p t) (st, mj) "format"
      eq (parseInstant st, parseInstant mj) (Right want, Right want) ("parse " ++ st)
      eq (stamp p want, mjd p want) (st, mj) "format(parse(s)) == s"
      when (p >= 14) $ eq want t (show p ++ " digits carry the instant exactly")
    eq (timeOfDay 18 t) (str (c .: "time18")) "time18"
    eq (parseTime (str (c .: "time18"))) (Right (nsOfDay (fields t))) "parse(time18)"
    eq (parseInstant (show t)) (Right t) "show round-trips"

  -- ---------- words (SPEC section 3a) ----------
  ws <- rows "words" 377
  let styles = [(DayNumber, "day"), (Quarter, "quarter"), (Season, "season"), (OfYear, "year"), (OfWeek, "week"), (Display, "display")]
      maybeInt j = if j == Null then Nothing else Just (fromInteger (int j))
  forM_ ws $ \c -> do
    let y = int (c .: "week_year")
        wantLabels =
          Labels
            { isoWeek = fromInteger (int (c .: "iso_week")), isoWeekday = fromInteger (int (c .: "iso_weekday"))
            , quarterNumber = maybeInt (c .: "quarter_number"), weekOfQuarter = maybeInt (c .: "week_of_quarter")
            , weekdayName = str (c .: "weekday_name"), isLeapWeek = bool (c .: "leap_week")
            , moon = Nothing, dayOfMoon = Nothing -- the words rows do not carry the moon; the moons section does
            }
        d = (isoWeek wantLabels - 1) * 7 + isoWeekday wantLabels - 1
        ident = show y ++ "@" ++ show d
    eq (fmap (\l -> l {moon = Nothing, dayOfMoon = Nothing}) (labels y d)) (Right wantLabels) (ident ++ " labels")
    forM_ styles $ \(style, key) -> do
      eq (dateInWords style y d) (Right (str (c .: key))) (ident ++ " words " ++ key)
      -- every written form except the display line reads back to the same day
      unless (style == Display) $ eq (parseWords (str (c .: key))) (Right (y, d)) ("parseWords " ++ show (str (c .: key)))
    eq (instantInWords Quarter (ok (fromWeekYearDay y d 1))) (str (c .: "quarter")) (ident ++ " instantInWords")
  wbad <- rows "words_bad" 17
  forM_ wbad $ \c -> check (either (`elem` [SyntaxError, OutOfRange]) (const False) (parseWords (str c))) ("words_bad " ++ show (str c))
  putStrLn ("words: " ++ show (length ws) ++ " days in six styles, written and read back; " ++ show (length wbad) ++ " bad forms rejected")

  -- ---------- moons (draft 7) ----------
  ms <- rows "moons" 377
  forM_ ms $ \c -> do
    let y = int (c .: "week_year")
        d = fromInteger (int (c .: "day")) :: Int
        text = str (c .: "words")
    eq (fmap (\l -> (moon l, dayOfMoon l)) (labels y d)) (Right (maybeInt (c .: "moon"), maybeInt (c .: "day_of_moon"))) (show (y, d) ++ " moon")
    eq (dateInWords Moon y d) (Right text) (show (y, d) ++ " words moon")
    eq (parseWords text) (Right (y, d)) ("parseWords " ++ show text)
  mbad <- rows "moons_bad" 14
  forM_ mbad $ \c -> check (either (`elem` [SyntaxError, OutOfRange]) (const False) (parseWords (str c))) ("moons_bad " ++ show (str c))
  putStrLn ("moons: " ++ show (length ms) ++ " days labelled, written and read back; " ++ show (length mbad) ++ " bad forms rejected")

  -- ---------- recurrences ----------
  rq <- rows "recur_quarter" 60
  forM_ rq $ \c -> do
    let i key = fromInteger (int (c .: key)) :: Int
    eq (nthWeekdayOfQuarter (int (c .: "week_year")) (i "quarter_number") (i "n") (i "iso_weekday")) (Right (i "day")) ("recur_quarter " ++ show (i "quarter_number", i "n", i "iso_weekday"))
  ry <- rows "recur_year" 25
  forM_ ry $ \c -> do
    let i key = fromInteger (int (c .: key)) :: Int
    eq (nthWeekdayOfYear (int (c .: "week_year")) (i "n") (i "iso_weekday")) (Right (i "day")) ("recur_year " ++ show (int (c .: "week_year"), i "n", i "iso_weekday"))
  nq <- rows "next_quarterly" 60
  forM_ nq $ \c -> do
    let i key = fromInteger (int (c .: key)) :: Int
    eq (fmap unixNanos (nextQuarterly (i "n") (i "iso_weekday") (inst (str (c .: "after_unix_ns"))))) (Right (read (str (c .: "next_unix_ns")))) ("next_quarterly after " ++ str (c .: "after_unix_ns"))

  -- ---------- spoken ----------
  sp <- rows "spoken" 1000
  forM_ sp $ \c -> do
    let md = fromInteger (int (c .: "millidays")) :: Int
    eq (spoken md) (Right (str (c .: "text"))) ("spoken " ++ show md)
    let t = ok (fromUnixDay 20000 (toInteger md * 86400000000 + 86399999999))
    eq (millidays t, spokenInstant t) (md, str (c .: "text")) ("spokenInstant " ++ show md)
  eq (spoken 1000, spoken (-1)) (Left OutOfRange, Left OutOfRange) "spoken out of range"

  -- ---------- properties (a small deterministic generator) ----------
  let lcg x = (x * 6364136223846793005 + 1442695040888963407) `mod` (2 ^ (64 :: Int)) :: Integer
      span' = unixNanos maxInstant - unixNanos minInstant + 1
      step :: (Integer, Int) -> Int -> IO (Integer, Int)
      step (seed, bad) _ = do
        let s1 = lcg seed; s2 = lcg s1; s3 = lcg s2; s4 = lcg s3; s5 = lcg s4
            raw = case (s1 `div` 65536) `mod` 4 of
              0 -> 1700000000000000000 + (s2 * s3) `mod` 200000000000000000
              1 -> -219000000000000000000 + (s2 * s3) `mod` 780000000000000000000
              2 -> (if even (s2 `div` 65536) then 0 else -40587 * nanosPerDay) + s3 `mod` (6 * nanosPerDay) - 3 * nanosPerDay
              _ -> unixNanos minInstant + (s2 * s3) `mod` span'
            snapped = case (s4 `div` 65536) `mod` 5 of
              0 -> raw `div` nanosPerDay * nanosPerDay
              1 -> raw `div` nanosPerDay * nanosPerDay + nanosPerDay - 1
              2 -> raw `div` 1000000000 * 1000000000
              _ -> raw
            t = ok (fromUnixNanos (max (unixNanos minInstant) (min (unixNanos maxInstant) snapped)))
            p = fromInteger ((s5 `div` 65536) `mod` 19) :: Int
            f = fields t
            good =
              and
                [ let back = ok (parseInstant text)
                      diff = diffNanos t back
                   in diff >= 0 && diff * 10 ^ p < nanosPerDay && (p < 14 || diff == 0) && fmt p back == text
                | (fmt, text) <- [(stamp, stamp p t), (restricted, restricted p t), (mjd, mjd p t)]
                ]
                && isStamp (stamp p t)
                && not (isStamp (restricted p t) || isStamp (shortStamp p t) || isStamp (mjd p t))
                && parseUrl (urlStamp p t) == parseInstant (stamp p t)
                && (p < 3 || either (const False) (\b -> b <= nsOfDay f && (p < 14 || b == nsOfDay f)) (parseTime (timeOfDay p t)))
                && fromWeekYearDay (weekYear f) (day f) (nsOfDay f) == Right t
                && parseInstant (show t) == Right t
                -- durations: |parse(format(d))| <= |d|, exact once a digit is finer than a
                -- nanosecond, and format(parse(s)) == s
                && and
                  [ let text = ok (formatDuration u p raw)
                        back = ok (parseDuration text)
                        again = ok (formatDuration u p back)
                     in abs back <= abs raw && (p < exactFrom || back == raw) && (again == text || '-' : again == text)
                  | (u, exactFrom) <- [(Days, 14), (Millidays, 11), (Microdays, 8)]
                  ]
        unless good $ when (bad < 5) $ hPutStrLn stderr ("FAIL: property for " ++ show (unixNanos t) ++ " at precision " ++ show p)
        modifyIORef' checks (+ 1)
        unless good $ modifyIORef' failures (+ 1)
        return (s5, if good then bad else bad + 1)
  _ <- foldMStrict step (20261210, 0) [1 .. 50000 :: Int]
  putStrLn "properties: 50000 random instants checked"

  -- ---------- behaviour the vectors do not cover ----------
  let t = ok (parseInstant "2026@346.534")
      add n = ok . addNanos n
  eq (unixNanos t) 1796906937600000000 "unixNanos"
  eq (stamp 5 (add (466 * 86400000000) t)) "2026@347.00000" "addNanos"
  eq (stamp 3 (add (-535 * 86400000000) t)) "2026@345.999" "addNanos negative"
  eq (fmap (stamp 3) (addDays 25 t)) (Right "2027@000.534") "addDays"
  eq (diffNanos (ok (addDays 1 t)) t) nanosPerDay "diffNanos"
  check (t < add 1 t && t == ok (parseInstant "mjd61384.534") && maximum [t, add 1 t] == add 1 t) "Eq and Ord"
  eq (addNanos 1 maxInstant, addDays (-1) minInstant) (Left OutOfRange, Left OutOfRange) "arithmetic never leaves the range"
  eq (stamp 18 maxInstant) "999999999@363.999999999999988425" "the last instant"
  eq (parseInstant "999999999@363.999999999999999999", parseInstant "-999999999@000") (Right maxInstant, Right minInstant) "range ends parse"
  eq (diffNanos maxInstant minInstant) 63113903968550399999999999 "the whole range"
  forM_ ["1000000000@000", "-1000000000@000", "mjd9999999999999999999", "mjd400000000000", "mjd-400000000000"] $ \bad ->
    eq (parseInstant bad) (Left OutOfRange) bad
  eq (show t, show (ok (parseInstant "2026@346")), show (add 1 t)) ("2026@346.534", "2026@346", "2026@346.534000000000011574") "show"
  forM_ [minBound .. maxBound] $ \form -> forM_ [-1 .. 19] $ \p -> do
    let lo = case form of TimeAlone -> 3; Clock -> 1; _ -> 0
        allowed = form == DateOnly || (p >= lo && p <= 18)
    eq (either (const False) (const True) (formatInstant form p t)) allowed (show form ++ " precision " ++ show p)
  partial <- try (evaluate (length (timeOfDay 2 t))) :: IO (Either ErrorCall Int)
  check (either (\e -> "precision" `isInfixOf` show e) (const False) partial) "timeOfDay 2 is an error"
  eq (formatDuration Days 19 1) (Left BadPrecision) "duration precision"
  -- 1 January 2027 is in week-year 2026; conversions go through the instant.
  let ny = ok (fromUTCTime (UTCTime (fromGregorian 2027 1 1) 0))
      nf = fields ny
  eq (dateStamp ny, weekYear nf, leapWeek nf, quarter nf, week nf) ("2026@368", 2026, True, 4, 52) "1 January 2027"
  eq (toGregorian (toDay ny)) (2027, 1, 1) "the Gregorian year differs from the week-year"
  eq (fmap dateStamp (plusYears Clamp 1 ny)) (Right "2027@363") "plusYears clamps"
  eq (plusYears ErrorOnOverflow 1 ny) (Left NoSuchDay) "plusYears strict"
  eq (plusYears Clamp 2000000000 ny) (Left OutOfRange) "plusYears range"
  eq (length (filter isLongYear [2000 .. 2399])) 71 "long years in 400"
  eq (toUTCTime t) (UTCTime (fromGregorian 2026 12 10) (secondsToDiffTime 46137 + 0.6)) "toUTCTime"
  eq (fromUTCTime (UTCTime (fromGregorian 1969 12 31) 86399.9999999999)) (fmap id (fromUnixNanos (-1))) "picoseconds floor toward minus infinity"
  now <- getCurrentInstant
  check (now > ok (addDays (-400) t)) "getCurrentInstant is plausible"
  -- SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
  forM_ ["2026@346.534", "2026@046.534", "2026@100.5"] $ \s -> check (isStamp s) (s ++ " is a stamp")
  forM_ ["user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364", "", "2026@346.534 "] $ \s ->
    check (not (isStamp s)) (s ++ " is not a stamp")
  let g = ok (parseInstant "2026@046.534")
  eq (urlStamp 3 g) "2026%40046.534" "URL form"
  check ('@' `notElem` urlStamp 18 g && '@' `notElem` restricted 18 g && "2026emt" `isPrefixOf` restricted 3 g) "no @ in URL or restricted forms"
  eq (parseUrl (urlStamp 3 g)) (Right g) "URL round trip"

  -- ---------- SPEC section 3a beyond the vectors ----------
  eq (map ordinal [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112, 113]) (words "1st 2nd 3rd 4th 11th 12th 13th 21st 22nd 23rd 101st 111th 112th 113th") "ordinal"
  eq (parseWords "the 1st Thursday of Spring 2026") (Right (2026, 94)) "the first Thursday of Spring 2026 is 2026@094"
  eq (parseWords "the 11th Thursday of Autumn 2026", parseWords "the 11th Thursday of Fall 2026") (Right (2026, 346), Right (2026, 346)) "Autumn is accepted"
  eq (map (\q -> nthWeekdayOfQuarter 2026 q 3 1) [1 .. 4]) (map Right [14, 105, 196, 287]) "every third Monday of the quarter"
  eq (nthWeekdayOfQuarter 2026 1 (-1) 5) (nthWeekdayOfQuarter 2026 1 13 5) "the last Friday is the 13th"
  forM_ [(0, 1, 1), (14, 1, 1), (-14, 1, 1), (1, 0, 1), (1, 8, 1), (1, 1, 0), (1, 1, 5)] $ \(n, w, q) ->
    eq (nthWeekdayOfQuarter 2026 q n w) (Left OutOfRange) ("nthWeekdayOfQuarter " ++ show (q, n, w))
  eq (nthWeekdayOfYear 2026 53 4, nthWeekdayOfYear 2025 53 4, nthWeekdayOfYear 2025 (-52) 1) (Right 367, Left OutOfRange, Right 0) "nthWeekdayOfYear range"
  eq (dateInWords Quarter 2025 364, labels 2026 371, dateInWords OfWeek 1000000000 0) (Left OutOfRange, Left OutOfRange, Left OutOfRange) "words of a day that does not exist"
  eq (dateInWords Display 2026 367, dateInWords Season 2026 367) (Right "Thursday \183 leap week", Right "leap Thursday 2026") "the leap week in words"
  check (isNothing (quarterNumber (ok (labels 2026 370)))) "the leap week has no quarter"
  forM_ ["2026 day 346\n", "the 11th Thursday of Q4 2026\n", "2026 day 34\1638", "the 11th Thursday of Q4 2\1638\&026", "leap Thursday 2026 ", "the 011th Thursday of Q4 2026"
        , "Thursday of week 050, 2026", "Thursday of week 54, 2026", "the 100th Thursday of 2026", "the 12nd Monday of 2026", "the 2th Monday of 2026", "Thursday \183 week 50 \183 Q4"
        , "-0001 day 364", "1000000000 day 000", "0000 day 000x", "the 11th Thursday of Q4"] $ \bad ->
    check (either (const True) (const False) (parseWords bad)) ("parseWords rejects " ++ show bad)
  eq (parseWords "-0001 day 000", parseWords "-12345 day 000", parseWords "the 52nd Sunday of 0000") (Right (-1, 0), Right (-12345, 0), Right (0, 363)) "years in words"
  eq (fmap dateStamp (nextQuarterly 3 1 =<< parseInstant "2026@287")) (Right "2027@014") "next_quarterly is strictly after"
  eq (fmap dateStamp (nextQuarterly 3 1 =<< parseInstant "2026@286.999")) (Right "2026@287") "next_quarterly the same day"
  eq (nextQuarterly 0 1 t, nextQuarterly 1 8 t, nextQuarterly 1 1 maxInstant) (Left OutOfRange, Left OutOfRange, Left OutOfRange) "next_quarterly errors"

  -- ---------- SPEC section 3b beyond the vectors ----------
  eq (map (\ns -> durationInWords ShortNames Nothing 0 ns) [1800000000000, 10800000000000, 129600000000000]) (map Right ["2 centi", "1 deci", "1 day"]) "30 min, 3 h, 36 h"
  eq (durationInWords FormalNames (Just Days) 1 86400000000000, durationInWords FormalNames (Just Days) 0 (-86400000000000)) (Right "1.0 days", Right "-1 day") "singular only for exactly 1 or -1"
  eq (durationInWords ShortNames Nothing 19 1) (Left BadPrecision) "durationInWords precision"
  eq (parseDuration "2\181d", parseDuration "1dd", parseDuration "1cd") (Right 172800000, Right nanosPerDeciday, Right nanosPerCentiday) "dd, cd and the micro sign"
  eq (parseDurationWords ('1' : replicate 1000000 '0' ++ " days")) (Left OutOfRange) "a 10^6-digit duration in words"

  -- ---------- long untrusted input returns at once (review S1: was quadratic) ----------
  let long = replicate 1000000 '7'
  t0 <- getCurrentTime
  eq (parseDuration (long ++ "d"), parseDuration ("-" ++ long ++ ".5md")) (Left OutOfRange, Left OutOfRange) "a 10^6-digit duration"
  eq (parseInstant ("mjd-" ++ long), parseInstant ("mjd" ++ long), parseInstant (long ++ "@000")) (Left OutOfRange, Left OutOfRange, Left OutOfRange) "a 10^6-digit instant"
  eq (parseWords (long ++ " day 000"), parseWords ("the 1st Monday of " ++ long)) (Left OutOfRange, Left OutOfRange) "a 10^6-digit year in words"
  t1 <- getCurrentTime
  check (diffUTCTime t1 t0 < 2) ("10^6-digit inputs rejected in " ++ show (diffUTCTime t1 t0) ++ " (must be well under 2 s)")
  eq (parseDuration (replicate 40 '9' ++ "d")) (Right (10 ^ (40 :: Int) * nanosPerDay - nanosPerDay)) "40 integer digits still parse"
  eq (parseDuration ('1' : replicate 40 '0' ++ "d")) (Left OutOfRange) "41 integer digits are out of range"

  n <- readIORef checks
  bad <- readIORef failures
  putStrLn (show n ++ " checks, " ++ show bad ++ " failures")
  when (bad /= 0) exitFailure

foldMStrict :: (a -> b -> IO a) -> a -> [b] -> IO a
foldMStrict _ acc [] = return acc
foldMStrict f acc (x : xs) = do
  acc' <- f acc x
  acc' `seq` foldMStrict f acc' xs
