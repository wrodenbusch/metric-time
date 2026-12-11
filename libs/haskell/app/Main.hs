-- | emt: converts between Unix nanoseconds and Earth Metric Time.
--
-- > emt now|format|parse|time|words|batch [-p N] [-form F] [-style S] [ARG]
--
-- Forms: stamp, date, restricted, url, short, time, clock, mjd. Styles for @words@:
-- day, quarter, season, year, week, display (Unix nanoseconds, or now). @batch@ answers
-- the tab-separated protocol shared by every language's tool, one request per line.
module Main (main) where

import Data.Char (isDigit)
import EarthMetricTime
import System.Environment (getArgs)
import System.Exit (ExitCode (..), exitWith)
import System.IO

integer :: String -> Maybe Integer
integer s = case s of
  '-' : ds | ok ds -> Just (negate (read ds))
  ds | ok ds -> Just (read ds)
  _ -> Nothing
  where ok ds = not (null ds) && all isDigit ds

formNamed :: String -> Maybe Form
formNamed name = lookup name
  [ ("stamp", Stamp), ("date", DateOnly), ("restricted", Restricted), ("url", Url), ("short", Short)
  , ("time", TimeAlone), ("clock", Clock), ("mjd", Mjd) ]

styleNamed :: String -> Maybe WordStyle
styleNamed name = lookup name
  [ ("day", DayNumber), ("quarter", Quarter), ("season", Season), ("year", OfYear), ("week", OfWeek), ("display", Display) ]

hush :: Either e a -> Maybe a
hush = either (const Nothing) Just

instant :: String -> Maybe Instant
instant s = integer s >>= hush . fromUnixNanos

splitTabs :: String -> [String]
splitTabs s = case break (== '\t') s of
  (a, []) -> [a]
  (a, _ : rest) -> a : splitTabs rest

request :: [String] -> Maybe String
request ["format", form, p, ns] = do
  f <- formNamed form
  n <- integer p
  t <- instant ns
  if abs n > 1000 then Nothing else hush (formatInstant f (fromInteger n) t)
request ["parse", s] = show . unixNanos <$> hush (parseInstant s)
request ["parseurl", s] = show . unixNanos <$> hush (parseUrl s)
request ["time", s] = show <$> hush (parseTime s)
request ["fields", ns] = do
  f <- fields <$> instant ns
  let b x = if x then "1" else "0"
  Just (unwords [show (weekYear f), show (day f), show (nsOfDay f), show (weekday f), show (week f), show (quarter f), b (leapWeek f), b (longYear f), show (mjdDay f)])
request ["duration", unit, p, ns] = do
  u <- lookup unit [(unitSymbol x, x) | x <- [minBound .. maxBound]]
  n <- integer p
  d <- integer ns
  if abs n > 1000 then Nothing else hush (formatDuration u (fromInteger n) d)
request ["parseduration", s] = do
  ns <- hush (parseDuration s)
  -- the shared protocol answers in int64 nanoseconds
  if ns < -9223372036854775808 || ns > 9223372036854775807 then Nothing else Just (show ns)
request ["spoken", n] = do
  md <- integer n
  if abs md > 100000 then Nothing else hush (spoken (fromInteger md))
request ["plusyears", ns, n, mode] = do
  overflow <- lookup mode [("clamp", Clamp), ("error", ErrorOnOverflow)]
  t <- instant ns
  years <- integer n
  show . unixNanos <$> hush (plusYears overflow years t)
request ["yearinfo", y] = do
  wy <- integer y
  start <- hush (yearStart wy)
  len <- hush (yearLength wy)
  Just (show start ++ " " ++ show len)
request ["fromfields", y, d, t] = do
  wy <- integer y
  n <- integer d
  ns <- integer t
  if abs n > 1000 then Nothing else show . unixNanos <$> hush (fromWeekYearDay wy (fromInteger n) ns)
request ["words", style, y, d] = do
  st <- styleNamed style
  wy <- integer y
  n <- integer d
  if n < 0 || n > 370 then Nothing else hush (dateInWords st wy (fromInteger n))
request ["parsewords", s] = (\(y, d) -> show y ++ " " ++ show d) <$> hush (parseWords s)
request ["nextquarterly", ns, n, w] = do
  t <- instant ns
  k <- integer n
  wd <- integer w
  if abs k > 13 || abs wd > 7 then Nothing else show . unixNanos <$> hush (nextQuarterly (fromInteger k) (fromInteger wd) t)
request ["durationwords", style, unit, p, ns] = do
  st <- lookup style [("short", ShortNames), ("formal", FormalNames)]
  u <- if unit == "auto" then Just Nothing else Just <$> lookup unit [(unitSymbol x, x) | x <- [minBound .. maxBound]]
  n <- integer p
  d <- integer ns
  if abs n > 1000 then Nothing else hush (durationInWords st u (fromInteger n) d)
request ["parsedurationwords", s] = show <$> hush (parseDurationWords s)
request _ = Nothing

data Options = Options {optP :: Maybe Int, optForm :: String, optStyle :: String, optRest :: [String]}

options :: [String] -> Options
options = go (Options Nothing "stamp" "quarter" [])
  where
    go o (flag : val : more)
      -- bounded before the conversion to Int, so a huge number cannot wrap to a valid one
      | flag `elem` ["-p", "--p"], Just n <- integer val, abs n <= 1000 = go o {optP = Just (fromInteger n)} more
      | flag `elem` ["-p", "--p"], Just _ <- integer val = go o {optP = Just (-1)} more
      | flag `elem` ["-form", "--form"] = go o {optForm = val} more
      | flag `elem` ["-style", "--style"] = go o {optStyle = val} more
    go o (x : more) = go o {optRest = optRest o ++ [x]} more
    go o [] = o

main :: IO ()
main = do
  enc <- mkTextEncoding "UTF-8//ROUNDTRIP"
  mapM_ (`hSetEncoding` enc) [stdin, stdout]
  args <- getArgs
  let (cmd, Options pOpt formName styleName rest) = case args of
        (c : more) -> (c, options more)
        [] -> ("", options [])
      inWords t = (\st -> instantInWords st t) <$> styleNamed styleName
      p = maybe (if formName `elem` ["time", "clock", "short"] then 3 else 5) id pOpt
      out = maybe (hPutStrLn stderr "emt: invalid input" >> exitWith (ExitFailure 1)) putStrLn
      fmt t = formNamed formName >>= \f -> hush (formatInstant f p t)
  case (cmd, rest) of
    ("now", []) -> getCurrentInstant >>= out . fmt
    ("format", [ns]) -> out (instant ns >>= fmt)
    ("parse", [s]) -> out (show . unixNanos <$> hush (parseInstant s))
    ("time", [s]) -> out (show <$> hush (parseTime s))
    ("words", []) -> getCurrentInstant >>= out . inWords
    ("words", [ns]) -> out (instant ns >>= inWords)
    ("batch", []) -> do
      hSetBuffering stdout (BlockBuffering Nothing)
      input <- getContents
      mapM_ (putStrLn . maybe "ERR" id . request . splitTabs) (lines input)
    _ -> hPutStrLn stderr "usage: emt now|format|parse|time|words|batch [-p N] [-form F] [-style S] [ARG]" >> exitWith (ExitFailure 2)
