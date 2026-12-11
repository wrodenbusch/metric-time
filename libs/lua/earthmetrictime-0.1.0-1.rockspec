rockspec_format = "3.0"
package = "earthmetrictime"
version = "0.1.0-1"
source = {
   -- TODO(owner): create and push the tag "lua-v0.1.0" on the commit to release before
   -- uploading this rockspec; LuaRocks builds from exactly that tag.
   url = "git+https://github.com/wrodenbusch/metric-time.git",
   tag = "lua-v0.1.0",
   -- A git source is cloned into a directory named after the repository.
   dir = "metric-time/libs/lua",
}
description = {
   summary = "Earth Metric Time: one decimal clock and calendar for the whole Earth (2026@346.534)",
   detailed = [[
Converts POSIX time to and from Earth Metric Time, formats and strictly parses every
written form (stamps, times, MJD, durations in d/dd/cd/md/ud and in words, dates in
words, moons), with exact nanosecond resolution on Lua 5.1-5.4 and LuaJIT. One
pure-Lua file, no dependencies.]],
   homepage = "https://earthmetrictime.org",
   issues_url = "https://github.com/wrodenbusch/metric-time/issues",
   license = "MIT OR Apache-2.0",
   maintainer = "Earth Metric Time contributors", -- TODO(owner): a real name and e-mail
   labels = { "time", "date", "calendar" },
}
dependencies = { "lua >= 5.1" }
build = {
   type = "builtin",
   modules = { emt = "emt.lua" },
   -- Named emt-lua so it cannot shadow the project's operating-system tool, also "emt".
   install = { bin = { ["emt-lua"] = "bin/emt.lua" } },
}
