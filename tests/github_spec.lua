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

local function review(comments)
  return { comments = comments }
end

local function comment(path, start_line, end_line, text)
  return { path = path, start_line = start_line, end_line = end_line, text = text or "x" }
end

-- repo root w/ cwd set to a subdir, like opening nvim in a monorepo package
local function in_repo(subdir)
  h.reset()
  local root = vim.fn.getcwd()
  if subdir then
    vim.fn.mkdir(subdir, "p")
    vim.cmd.cd(subdir)
  end
  return { root = root, diff = github.parse_diff(diff) }
end

test("repo_path maps cwd relative paths to the repo root", function()
  local ctx = in_repo("lua")
  eq(github.repo_path("cart.lua", ctx.root), "lua/cart.lua")
  eq(github.repo_path("../README.md", ctx.root), "README.md")
  eq(github.repo_path("/somewhere/else.lua", ctx.root), nil)
  eq(github.repo_path("diffview:///repo/.git/abc/lua/cart.lua", ctx.root), nil)
end)

test("plan makes threads for lines in the diff", function()
  local ctx = in_repo()
  local plan = github.plan(
    review({ comment("lua/cart.lua", 2, 2, "one"), comment("lua/cart.lua", 21, 22, "range") }),
    ctx
  )
  eq(plan.threads, {
    { path = "lua/cart.lua", line = 2, side = "RIGHT", body = "one" },
    {
      path = "lua/cart.lua",
      line = 22,
      side = "RIGHT",
      startLine = 21,
      startSide = "RIGHT",
      body = "range",
    },
  })
  eq(plan.skipped, {})
end)

test("plan skips lines outside the diff and ranges across hunks", function()
  local ctx = in_repo()
  local plan = github.plan(
    review({
      comment("lua/cart.lua", 10, 10),
      comment("lua/cart.lua", 4, 21),
      comment("lua/api.lua", 1, 1),
      comment("lua/cart.lua"),
    }),
    ctx
  )
  eq(#plan.threads, 0)
  eq(#plan.skipped, 4)
end)

h.done()
