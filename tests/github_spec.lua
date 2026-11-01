local h = require("tests.helpers")
local test, eq = h.test, h.eq
local github = require("remark.exporters.github")

local diff = table.concat({
  "diff --git a/lua/cart.lua b/lua/cart.lua",
  "index 1111111..2222222 100644",
  "--- a/lua/cart.lua",
  "+++ b/lua/cart.lua",
  "@@ -1,3 +1,4 @@",
  " local M = {}",
  "+local log = require('log')",
  "-local old = true",
  " ",
  "+++ looks like a header but isn't",
  "@@ -20,2 +21,2 @@ function M.total(items)",
  "-  return 0",
  "+  return total",
  " end",
  "\\ No newline at end of file",
  "diff --git a/old.lua b/old.lua",
  "deleted file mode 100644",
  "--- a/old.lua",
  "+++ /dev/null",
  "@@ -1 +0,0 @@",
  "-gone",
  "diff --git a/assets/logo.png b/assets/logo.png",
  "new file mode 100644",
  "Binary files /dev/null and b/assets/logo.png differ",
}, "\n")

test("parse_diff maps new side lines to hunks", function()
  local files = github.parse_diff(diff)
  -- the "+++" line inside the hunk is an added line, not a file header
  eq(files["lua/cart.lua"], { [1] = 1, [2] = 1, [3] = 1, [4] = 1, [21] = 2, [22] = 2 })
end)

test("parse_diff keeps files w/o commentable lines", function()
  local files = github.parse_diff(diff)
  eq(files["old.lua"], {})
  eq(files["assets/logo.png"], {})
end)

test("parse_diff on an empty diff", function()
  eq(github.parse_diff(""), {})
end)

h.done()
