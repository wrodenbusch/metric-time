-- | emt: converts between Unix nanoseconds and Earth Metric Time.
--
-- > emt now|format|parse|time|batch [-p N] [-form F] [ARG]
--
-- Forms: stamp, date, restricted, url, short, time, clock, mjd. @batch@ answers the
-- tab-separated protocol shared by every language's tool, one request per line.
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
  u <- lookup unit [("d", Days), ("md", Millidays), ("ud", Microdays)]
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
request _ = Nothing

options :: [String] -> (Maybe Int, String, [String])
options = go (Nothing, "stamp", [])
  where
    go (p, f, rest) (flag : val : more)
      | flag `elem` ["-p", "--p"], Just n <- integer val = go (Just (fromInteger n), f, rest) more
      | flag `elem` ["-form", "--form"] = go (p, val, rest) more
    go (p, f, rest) (x : more) = go (p, f, rest ++ [x]) more
    go acc [] = acc

main :: IO ()
main = do
  enc <- mkTextEncoding "UTF-8//ROUNDTRIP"
  mapM_ (`hSetEncoding` enc) [stdin, stdout]
  args <- getArgs
  let (cmd, (pOpt, formName, rest)) = case args of
        (c : more) -> (c, options more)
        [] -> ("", (Nothing, "stamp", []))
      p = maybe (if formName `elem` ["time", "clock", "short"] then 3 else 5) id pOpt
      out = maybe (hPutStrLn stderr "emt: invalid input" >> exitWith (ExitFailure 1)) putStrLn
      fmt t = formNamed formName >>= \f -> hush (formatInstant f p t)
  case (cmd, rest) of
    ("now", []) -> getCurrentInstant >>= out . fmt
    ("format", [ns]) -> out (instant ns >>= fmt)
    ("parse", [s]) -> out (show . unixNanos <$> hush (parseInstant s))
    ("time", [s]) -> out (show <$> hush (parseTime s))
    ("batch", []) -> do
      hSetBuffering stdout (BlockBuffering Nothing)
      input <- getContents
      mapM_ (putStrLn . maybe "ERR" id . request . splitTabs) (lines input)
    _ -> hPutStrLn stderr "usage: emt now|format|parse|time|batch [-p N] [-form F] [ARG]" >> exitWith (ExitFailure 2)
