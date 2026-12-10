-- A minimal JSON reader for the test suite only: enough to load vectors/vectors.json.
-- Numbers are returned as Lua numbers (the vectors hold only small integers as numbers;
-- big ones are strings); strings are decoded to UTF-8 including \uXXXX and surrogate pairs.
local json = {}

local function utf8_char(cp)
  if cp < 0x80 then
    return string.char(cp)
  elseif cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
  elseif cp < 0x10000 then
    return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64,
    0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

local ESCAPES = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

function json.decode(text)
  local pos = 1
  local value

  local function fail(what) error("json: " .. what .. " at offset " .. pos) end
  local function space() pos = text:find("[^ \n\r\t]", pos) or #text + 1 end

  local function str()
    pos = pos + 1 -- opening quote
    local parts = {}
    while true do
      local stop = text:find('["\\]', pos)
      if not stop then fail("unterminated string") end
      parts[#parts + 1] = text:sub(pos, stop - 1)
      if text:sub(stop, stop) == '"' then
        pos = stop + 1
        return table.concat(parts)
      end
      local e = text:sub(stop + 1, stop + 1)
      if e == "u" then
        local cp = tonumber(text:sub(stop + 2, stop + 5), 16) or fail("bad \\u escape")
        pos = stop + 6
        if cp >= 0xD800 and cp < 0xDC00 then -- high surrogate: a low one must follow
          local lo = text:sub(pos, pos + 1) == "\\u" and tonumber(text:sub(pos + 2, pos + 5), 16)
          if not lo or lo < 0xDC00 or lo > 0xDFFF then fail("bad surrogate pair") end
          cp = 0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00)
          pos = pos + 6
        end
        parts[#parts + 1] = utf8_char(cp)
      else
        parts[#parts + 1] = ESCAPES[e] or fail("bad escape")
        pos = stop + 2
      end
    end
  end

  function value()
    space()
    local c = text:sub(pos, pos)
    if c == "{" then
      local obj = {}
      pos = pos + 1
      space()
      if text:sub(pos, pos) == "}" then pos = pos + 1 return obj end
      while true do
        space()
        if text:sub(pos, pos) ~= '"' then fail("expected a key") end
        local key = str()
        space()
        if text:sub(pos, pos) ~= ":" then fail("expected ':'") end
        pos = pos + 1
        obj[key] = value()
        space()
        local d = text:sub(pos, pos)
        pos = pos + 1
        if d == "}" then return obj end
        if d ~= "," then fail("expected ',' or '}'") end
      end
    elseif c == "[" then
      local arr = {}
      pos = pos + 1
      space()
      if text:sub(pos, pos) == "]" then pos = pos + 1 return arr end
      while true do
        arr[#arr + 1] = value()
        space()
        local d = text:sub(pos, pos)
        pos = pos + 1
        if d == "]" then return arr end
        if d ~= "," then fail("expected ',' or ']'") end
      end
    elseif c == '"' then
      return str()
    elseif text:sub(pos, pos + 3) == "true" then
      pos = pos + 4
      return true
    elseif text:sub(pos, pos + 4) == "false" then
      pos = pos + 5
      return false
    elseif text:sub(pos, pos + 3) == "null" then
      pos = pos + 4
      return nil
    end
    local num = text:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    if not num or num == "" then fail("unexpected character") end
    pos = pos + #num
    return tonumber(num)
  end

  local result = value()
  space()
  if pos <= #text then fail("trailing data") end
  return result
end

return json
