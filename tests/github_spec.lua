local h = require("tests.helpers")
local test, eq = h.test, h.eq
local github = require("remark.exporters.github")

-- don't depend on gh being installed wherever the tests run
local gh_installed = true
local executable = vim.fn.executable
vim.fn.executable = function(name)
  if name == "gh" then
    return gh_installed and 1 or 0
  end
  return executable(name)
end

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

test("parse_diff unquotes paths git quoted", function()
  local files = github.parse_diff(table.concat({
    'diff --git "a/docs/caf\\303\\251.md" "b/docs/caf\\303\\251.md"',
    "index 1111111..2222222 100644",
    '--- "a/docs/caf\\303\\251.md"',
    '+++ "b/docs/caf\\303\\251.md"',
    "@@ -1 +1,2 @@",
    " one",
    "+two",
    'diff --git a/tab.md "b/a\\tb \\"\\\\101\\".md"',
    "new file mode 100644",
    'Binary files /dev/null and "b/a\\tb \\"\\\\101\\".md" differ',
  }, "\n"))
  eq(files["docs/café.md"], { [1] = 1, [2] = 1 })
  -- \\101 is an escaped backslash then 101, not the octal for A
  eq(files['a\tb "\\101".md'], {})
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
  eq(plan.folded, {})
end)

test("plan makes file threads for files in the pr", function()
  local ctx = in_repo()
  local plan = github.plan(review({ comment("lua/cart.lua", nil, nil, "whole file") }), ctx)
  eq(plan.files, { { path = "lua/cart.lua", body = "whole file" } })
  eq(plan.threads, {})
end)

test("plan folds what can't go inline", function()
  local ctx = in_repo()
  local plan = github.plan(
    review({
      comment("lua/cart.lua", 10, 10, "off diff"),
      comment("lua/cart.lua", 4, 21, "across hunks"),
      comment("lua/api.lua", 1, 1, "not in pr"),
      comment("lua/api.lua", nil, nil, "file not in pr"),
      comment("diffview:///x/lua/cart.lua", 2, 2, "not a file"),
    }),
    ctx
  )
  eq(#plan.threads, 0)
  eq(#plan.files, 0)
  eq(plan.folded, {
    { label = "lua/cart.lua:10", body = "off diff" },
    { label = "lua/cart.lua:4-21", body = "across hunks" },
    { label = "lua/api.lua:1", body = "not in pr" },
    { label = "lua/api.lua", body = "file not in pr" },
    { label = "diffview:///x/lua/cart.lua:2", body = "not a file" },
  })
end)

test("body lists folded remarks", function()
  eq(github.body({ folded = {} }), nil)
  local body = github.body({
    folded = {
      { label = "a.lua:3", body = "one" },
      { label = "b.lua", body = "two\nlines" },
    },
  })
  eq(vim.split(body, "\n"), {
    "Remarks that aren't on lines changed in this PR:",
    "",
    "- `a.lua:3`: one",
    "- `b.lua`: two",
    "  lines",
  })
end)

local pr = { id = "PR_1", number = 30, url = "https://github.com/o/r/pull/30", headRefOid = "abc" }

test("request creates a pending review w/ the threads", function()
  local threads = { { path = "a.lua", line = 1, side = "RIGHT", body = "x" } }
  local req = github.request(pr, { threads = threads, files = {}, folded = {} })
  eq(req.variables, { pr = "PR_1", commit = "abc", threads = threads })
  assert(req.query:find("addPullRequestReview(input: {pullRequestId: $pr", 1, true))
  assert(not req.query:find("event"), "no event means the review stays pending")
end)

test("request adds file threads to the pending review", function()
  local files = { { path = "a.lua", body = "one" }, { path = "b.lua", body = "two" } }
  local req = github.request(pr, { threads = {}, files = files, folded = {} })
  eq(req.variables.path1, "a.lua")
  eq(req.variables.body2, "two")
  assert(req.query:find("$path2: String!, $body2: String!", 1, true))
  local _, count = req.query:gsub("subjectType: FILE", "")
  eq(count, 2)
  local review_at = req.query:find("addPullRequestReview(", 1, true)
  assert(review_at < req.query:find("addPullRequestReviewThread(", 1, true), "review comes first")
end)

test("save_request writes the request to a file per pr", function()
  h.reset()
  local req = { query = "q", variables = { body = 'it\'s $HOME `x` \\ "q"\nnext' } }
  local path = github.save_request({ number = 30 }, req)
  eq(path, vim.fn.stdpath("cache") .. "/remark/github-30.json")
  eq(vim.json.decode(table.concat(vim.fn.readfile(path), "\n")), req)
end)

test("command is one line that reads the request file", function()
  eq(github.command("/a b/github-30.json"), 'gh api graphql --input "/a b/github-30.json"')
end)

-- stubs gh/git, responses keyed by the joined command
local function stub(ctx, overrides)
  local responses = vim.tbl_extend("force", {
    ["gh pr view --json id,number,url,headRefOid"] = vim.json.encode(pr),
    ["gh pr diff --color never"] = diff,
    ["git rev-parse --show-toplevel"] = ctx.root .. "\n",
  }, overrides or {})
  local mod = require("remark.exporters.github")
  mod.stdin = {}
  mod.run = function(cmd, stdin)
    local key = table.concat(cmd, " ")
    mod.stdin[key] = stdin
    local out = responses[key]
    if type(out) == "table" then
      return nil, out.err, out.stdout
    end
    return out
  end
  return mod
end

local function add(range, text)
  h.answer(text)
  vim.cmd(range == "!" and "RemarkComment!" or (range .. "RemarkComment"))
end

test("export copies the gh command", function()
  local ctx = in_repo()
  stub(ctx)
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  add("10", "off diff")
  add("!", "file")
  vim.cmd("RemarkExport github")
  local path = vim.fn.stdpath("cache") .. "/remark/github-30.json"
  eq(h.clipboard, { 'gh api graphql --input "' .. path .. '"' })
  local req = vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
  eq(
    req.variables.threads,
    { { path = "lua/cart.lua", line = 2, side = "RIGHT", body = "inline" } }
  )
  eq({ req.variables.path1, req.variables.body1 }, { "lua/cart.lua", "file" })
  assert(req.variables.body:find("`lua/cart.lua:10`: off diff", 1, true))
  eq(
    h.notes[#h.notes].msg,
    "remark: copied gh command for #30 to the clipboard (1 inline, 1 file, 1 in the body), "
      .. "run it to create a pending review"
  )
end)

test("export warns when local lines might not match the pr", function()
  local ctx = in_repo()
  stub(ctx, {
    ["git rev-parse HEAD"] = "def\n",
    ["git -C " .. ctx.root .. " status --porcelain -- lua/cart.lua"] = " M lua/cart.lua\n",
  })
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  vim.cmd("RemarkExport github")
  eq(#h.clipboard, 1)
  eq(vim.list_slice(h.notes, #h.notes - 1), {
    {
      msg = "remark: local HEAD isn't #30's head commit, line numbers might be off",
      level = vim.log.levels.WARN,
    },
    {
      msg = "remark: commented files have uncommitted changes, line numbers might not match the pr",
      level = vim.log.levels.WARN,
    },
  })
end)

test("export doesn't warn when in sync", function()
  local ctx = in_repo()
  stub(ctx, {
    ["git rev-parse HEAD"] = "abc\n",
    ["git -C " .. ctx.root .. " status --porcelain -- lua/cart.lua"] = "",
  })
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  vim.cmd("RemarkExport github")
  for _, n in ipairs(h.notes) do
    assert(n.level ~= vim.log.levels.WARN, n.msg)
  end
end)

local graphql = "gh api graphql --input -"
local review_url = "https://github.com/o/r/pull/30#pullrequestreview-1"
local created =
  vim.json.encode({ data = { review = { pullRequestReview = { url = review_url } } } })

local function run_mode()
  require("remark").setup({ github = { mode = "run" } })
end

test("run mode creates the pending review", function()
  local ctx = in_repo()
  run_mode()
  local mod = stub(ctx, {
    ["git rev-parse HEAD"] = "abc\n",
    ["git -C " .. ctx.root .. " status --porcelain -- lua/cart.lua"] = "",
    [graphql] = created,
  })
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  add("10", "off diff")
  add("!", "file")
  vim.cmd("RemarkExport github")
  local req = vim.json.decode(mod.stdin[graphql])
  eq(
    req.variables.threads,
    { { path = "lua/cart.lua", line = 2, side = "RIGHT", body = "inline" } }
  )
  eq(req.variables.path1, "lua/cart.lua")
  eq(h.clipboard, {})
  eq(h.last_select, nil)
  eq(
    h.notes[#h.notes].msg,
    "remark: created pending review for #30 (1 inline, 1 file, 1 in the body): " .. review_url
  )
end)

-- runs an in sync run mode export, returns what vim.ui.open got
local function export_opening(github_opts, open_err)
  local ctx = in_repo()
  require("remark").setup({ github = github_opts })
  stub(ctx, {
    ["git rev-parse HEAD"] = "abc\n",
    ["git -C " .. ctx.root .. " status --porcelain -- lua/cart.lua"] = "",
    [graphql] = created,
  })
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  local opened = {}
  local ui_open = vim.ui.open
  vim.ui.open = function(url)
    table.insert(opened, url)
    return nil, open_err
  end
  vim.cmd("RemarkExport github")
  vim.ui.open = ui_open
  return opened
end

test("run mode doesn't open the pr by default", function()
  eq(export_opening({ mode = "run" }), {})
end)

test("run mode opens the pr's files tab w/ open", function()
  eq(export_opening({ mode = "run", open = true }), { "https://github.com/o/r/pull/30/files" })
  eq(h.notes[#h.notes].msg:match("^remark: created"), "remark: created")
end)

test("run mode warns when the pr can't be opened", function()
  export_opening({ mode = "run", open = true }, "no handler found")
  eq(h.notes[#h.notes], {
    msg = "remark: couldn't open the pr: no handler found",
    level = vim.log.levels.WARN,
  })
end)

test("copy mode ignores open", function()
  eq(export_opening({ mode = "copy", open = true }), {})
end)

local function drifted(ctx)
  return {
    ["git rev-parse HEAD"] = "def\n",
    ["git -C " .. ctx.root .. " status --porcelain -- lua/cart.lua"] = "",
    [graphql] = created,
  }
end

test("run mode asks first when lines might not match the pr", function()
  local ctx = in_repo()
  run_mode()
  local mod = stub(ctx, drifted(ctx))
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  h.pick(2)
  vim.cmd("RemarkExport github")
  eq(
    h.last_select.opts.prompt,
    "local HEAD isn't #30's head commit, line numbers might be off. Create the review anyway?"
  )
  eq(mod.stdin[graphql], nil)
  h.pick(1)
  vim.cmd("RemarkExport github")
  assert(mod.stdin[graphql], "runs after confirming")
  eq(
    h.notes[#h.notes].msg:match("^remark: created pending review"),
    "remark: created pending review"
  )
end)

test("run mode reports gh errors after confirming", function()
  local ctx = in_repo()
  run_mode()
  local responses = drifted(ctx)
  local err = "gh: User can only have one pending review per pull request"
  responses[graphql] = { err = err }
  stub(ctx, responses)
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  h.pick(1)
  vim.cmd("RemarkExport github")
  eq(h.notes[#h.notes], {
    msg = "remark: github export failed: " .. err,
    level = vim.log.levels.ERROR,
  })
end)

test("run mode reports file comments that failed after creating the review", function()
  local ctx = in_repo()
  run_mode()
  local err = "Could not comment on lua/cart.lua"
  stub(ctx, {
    ["git rev-parse HEAD"] = "abc\n",
    ["git -C " .. ctx.root .. " status --porcelain -- lua/cart.lua"] = "",
    -- gh exits 1 on any graphql error but still prints what succeeded
    [graphql] = {
      err = "gh: " .. err,
      stdout = vim.json.encode({
        data = { review = { pullRequestReview = { url = review_url } }, file1 = vim.NIL },
        errors = { { type = "UNPROCESSABLE", path = { "file1" }, message = err } },
      }),
    },
  })
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  add("!", "file")
  vim.cmd("RemarkExport github")
  eq(vim.list_slice(h.notes, #h.notes - 1), {
    {
      msg = "remark: created pending review for #30 (1 inline, 0 file, 0 in the body): "
        .. review_url,
      level = vim.log.levels.INFO,
    },
    {
      msg = "remark: couldn't add the file comment on lua/cart.lua: " .. err,
      level = vim.log.levels.WARN,
    },
  })
end)

test("run returns stdout as well when the command fails", function()
  h.reset()
  local mod = require("remark.exporters.github")
  eq({ mod.run({ "sh", "-c", "echo out; exit 1" }) }, { nil, "exited w/ 1", "out\n" })
end)

test("run yields inside a coroutine instead of blocking", function()
  h.reset()
  local mod = require("remark.exporters.github")
  local out, err, _
  local co = coroutine.create(function()
    out = mod.run({ "sh", "-c", "sleep 0.1; echo hi" })
    _, err = mod.run({ "false" })
  end)
  coroutine.resume(co)
  eq(coroutine.status(co), "suspended")
  assert(vim.wait(2000, function()
    return coroutine.status(co) == "dead"
  end))
  eq({ out, err }, { "hi\n", "exited w/ 1" })
end)

test("run mode waits for pickers that answer later", function()
  local ctx = in_repo()
  run_mode()
  local mod = stub(ctx, drifted(ctx))
  h.edit("lua/cart.lua", vim.fn["repeat"]({ "x" }, 25))
  add("2", "inline")
  vim.ui.select = function(items, _, cb)
    vim.schedule(function()
      cb(items[1])
    end)
  end
  vim.cmd("RemarkExport github")
  eq(mod.stdin[graphql], nil)
  assert(vim.wait(1000, function()
    return mod.stdin[graphql] ~= nil
  end))
  eq(
    h.notes[#h.notes].msg,
    "remark: created pending review for #30 (1 inline, 0 file, 0 in the body): " .. review_url
  )
end)

test("export w/ an unknown mode", function()
  local ctx = in_repo()
  require("remark").setup({ github = { mode = "execute" } })
  stub(ctx)
  h.edit("lua/cart.lua", { "x", "y" })
  add("2", "hm")
  vim.cmd("RemarkExport github")
  eq(
    h.notes[#h.notes].msg,
    "remark: github export failed: github.mode must be 'copy' or 'run', got 'execute'"
  )
end)

test("export w/o gh", function()
  in_repo()
  gh_installed = false
  h.edit("lua/cart.lua", { "x" })
  add("1", "hm")
  vim.cmd("RemarkExport github")
  gh_installed = true
  eq(
    h.notes[#h.notes].msg,
    "remark: github export failed: gh isn't installed, see https://cli.github.com"
  )
end)

test("export w/o a pr", function()
  local ctx = in_repo()
  stub(ctx, {
    ["gh pr view --json id,number,url,headRefOid"] = {
      err = 'no pull requests found for branch "main"',
    },
  })
  h.edit("lua/cart.lua", { "x", "y" })
  add("2", "hm")
  vim.cmd("RemarkExport github")
  eq(
    h.notes[#h.notes].msg,
    'remark: github export failed: no pull requests found for branch "main"'
  )
  eq(h.notes[#h.notes].level, vim.log.levels.ERROR)
end)

h.done()
