-- | A minimal JSON reader for the test suite only: enough to load vectors/vectors.json.
-- Numbers are kept as Integers (the vectors hold no fractions); strings are decoded
-- including \uXXXX escapes and surrogate pairs.
module JsonMin (Value (..), parseJson, (.:), str, int, bool, arr) where

import Data.Char (chr, digitToInt, isDigit, isHexDigit, isSpace)
import qualified Data.Map.Strict as M

data Value
  = Object (M.Map String Value)
  | Array [Value]
  | String String
  | Number Integer
  | Bool Bool
  | Null
  deriving (Eq, Show)

parseJson :: String -> Value
parseJson s = case value (skip s) of
  (v, rest) | all isSpace rest -> v
  _ -> error "json: trailing data"

skip :: String -> String
skip = dropWhile isSpace

value :: String -> (Value, String)
value ('{' : r) = object (skip r) M.empty
value ('[' : r) = array (skip r) []
value ('"' : r) = let (s, rest) = string r in (String s, rest)
value ('t' : 'r' : 'u' : 'e' : r) = (Bool True, r)
value ('f' : 'a' : 'l' : 's' : 'e' : r) = (Bool False, r)
value ('n' : 'u' : 'l' : 'l' : r) = (Null, r)
value ('-' : r) = let (ds, rest) = span isDigit r in (Number (negate (read ds)), rest)
value s@(c : _) | isDigit c = let (ds, rest) = span isDigit s in (Number (read ds), rest)
value s = error ("json: unexpected input near " ++ take 20 s)

object :: String -> M.Map String Value -> (Value, String)
object ('}' : r) acc = (Object acc, r)
object ('"' : r) acc =
  let (k, r1) = string r
   in case skip r1 of
        ':' : r2 ->
          let (v, r3) = value (skip r2)
              acc' = M.insert k v acc
           in case skip r3 of
                ',' : r4 -> object (skip r4) acc'
                '}' : r4 -> (Object acc', r4)
                _ -> error "json: expected ',' or '}'"
        _ -> error "json: expected ':'"
object _ _ = error "json: expected a key"

array :: String -> [Value] -> (Value, String)
array (']' : r) acc = (Array (reverse acc), r)
array s acc =
  let (v, r1) = value s
   in case skip r1 of
        ',' : r2 -> array (skip r2) (v : acc)
        ']' : r2 -> (Array (reverse (v : acc)), r2)
        _ -> error "json: expected ',' or ']'"

string :: String -> (String, String)
string = go []
  where
    go acc ('"' : r) = (reverse acc, r)
    go acc ('\\' : 'u' : r) =
      let (cp, r1) = hex4 r
       in if cp >= 0xD800 && cp < 0xDC00
            then case r1 of
              '\\' : 'u' : r2 ->
                let (lo, r3) = hex4 r2
                 in go (chr (0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00)) : acc) r3
              _ -> error "json: bad surrogate pair"
            else go (chr cp : acc) r1
    go acc ('\\' : c : r) = go (unescape c : acc) r
    go acc (c : r) = go (c : acc) r
    go _ [] = error "json: unterminated string"
    hex4 r = case splitAt 4 r of
      (h, rest) | length h == 4 && all isHexDigit h -> (foldl (\a d -> a * 16 + digitToInt d) 0 h, rest)
      _ -> error "json: bad \\u escape"
    unescape 'n' = '\n'
    unescape 't' = '\t'
    unescape 'r' = '\r'
    unescape 'b' = '\b'
    unescape 'f' = '\f'
    unescape c = c

(.:) :: Value -> String -> Value
Object m .: k = maybe (error ("json: no member " ++ k)) id (M.lookup k m)
_ .: k = error ("json: not an object when looking up " ++ k)

str :: Value -> String
str (String s) = s
str v = error ("json: not a string: " ++ take 40 (show v))

int :: Value -> Integer
int (Number n) = n
int v = error ("json: not a number: " ++ take 40 (show v))

bool :: Value -> Bool
bool (Bool b) = b
bool v = error ("json: not a boolean: " ++ take 40 (show v))

arr :: Value -> [Value]
arr (Array xs) = xs
arr v = error ("json: not an array: " ++ take 40 (show v))
