rockspec_format = "3.0"
package = "earthmetrictime"
version = "0.1.0-1"
source = {
   -- Not published. Point this at the repository once it has a public URL.
   url = "git+https://earthmetrictime.com/earthmetrictime.git",
   dir = "libs/lua",
}
description = {
   summary = "Earth Metric Time: one decimal clock and calendar for the whole Earth (2026@346.534)",
   homepage = "https://earthmetrictime.com",
   -- The owner has not chosen a licence yet.
   license = "Proprietary (no licence chosen yet; all rights reserved)",
   maintainer = "Earth Metric Time contributors",
}
dependencies = { "lua >= 5.1" }
build = {
   type = "builtin",
   modules = { emt = "emt.lua" },
   install = { bin = { emt = "bin/emt.lua" } },
}
