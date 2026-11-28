local M = {}

-- { [path] = { [line] = hunk } } for lines on the new side of the diff, which
-- are the only ones github lets you comment on
function M.parse_diff(text)
  local files = {}
  local path, line, hunk = nil, nil, 0
  local in_header = false
  for _, l in ipairs(vim.split(text, "\n", { plain = true })) do
    if l:match("^diff %-%-git ") then
      in_header, path, line = true, nil, nil
      local p = l:match("^diff %-%-git a/.- b/(.+)$")
      if p then
        files[p] = files[p] or {}
      end
    elseif in_header then
      local p = l:match("^%+%+%+ b/(.+)$")
      if p then
        path = p
        files[p] = files[p] or {}
      elseif l:match("^@@") then
        in_header = false
      end
    end
    if not in_header and l:match("^@@") then
      line = tonumber(l:match("^@@ %-%d+,?%d* %+(%d+)"))
      hunk = hunk + 1
    elseif not in_header and path and line then
      local c = l:sub(1, 1)
      if c == "+" or c == " " then
        files[path][line] = hunk
        line = line + 1
      end
    end
  end
  return files
end

local function realpath(path)
  return vim.uv.fs_realpath(path) or path
end

local function failed(err)
  require("remark.ui").notify("github export failed: " .. tostring(err), vim.log.levels.ERROR)
end

-- export runs in a coroutine so gh doesn't freeze the editor, errors end up here
local function resume(co, ...)
  local ok, err = coroutine.resume(co, ...)
  if not ok then
    failed(err)
  end
end

-- swapped out in tests, returns stdout or nil + error. Inside a coroutine it
-- yields until the command exits instead of blocking
function M.run(cmd, stdin)
  local co, main = coroutine.running()
  local async = co and not main
  local on_exit = async
      and function(res)
        vim.schedule(function()
          resume(co, res)
        end)
      end
    or nil
  local ok, proc = pcall(vim.system, cmd, { text = true, stdin = stdin, timeout = 15000 }, on_exit)
  if not ok then
    return nil, tostring(proc)
  end
  local res = async and coroutine.yield() or proc:wait()
  if res.code ~= 0 then
    local err = vim.trim(res.stderr or "")
    return nil, err ~= "" and err or ("exited w/ " .. res.code)
  end
  return res.stdout
end

-- comment paths are relative to cwd, github wants them relative to the repo root
function M.repo_path(path, root)
  if path:match("^%a[%w+.-]*://") then
    return nil
  end
  local abs = realpath(vim.fn.fnamemodify(path, ":p"))
  local prefix = realpath(root) .. "/"
  if abs:sub(1, #prefix) ~= prefix then
    return nil
  end
  return abs:sub(#prefix + 1)
end

-- the whole range has to sit inside one hunk
local function in_one_hunk(lines, start_line, end_line)
  local hunk = lines[start_line]
  if not hunk then
    return false
  end
  for l = start_line + 1, end_line do
    if lines[l] ~= hunk then
      return false
    end
  end
  return true
end

-- ctx = { root, diff = parse_diff(...) }
function M.plan(review, ctx)
  local plan = { threads = {}, files = {}, folded = {} }
  for _, c in ipairs(review.comments) do
    local path = M.repo_path(c.path, ctx.root)
    local lines = path and ctx.diff[path]
    if lines and not c.start_line then
      table.insert(plan.files, { path = path, body = c.text })
    elseif lines and in_one_hunk(lines, c.start_line, c.end_line) then
      local thread = { path = path, line = c.end_line, side = "RIGHT", body = c.text }
      if c.start_line ~= c.end_line then
        thread.startLine = c.start_line
        thread.startSide = "RIGHT"
      end
      table.insert(plan.threads, thread)
    else
      local loc = { path = path or c.path, start_line = c.start_line, end_line = c.end_line }
      table.insert(plan.folded, { label = require("remark.locations").label(loc), body = c.text })
    end
  end
  return plan
end

-- github only takes inline comments on changed lines, everything else goes in the review body
function M.body(plan)
  if #plan.folded == 0 then
    return nil
  end
  local lines = { "Remarks that aren't on lines changed in this PR:", "" }
  for _, f in ipairs(plan.folded) do
    local text = vim.split(f.body, "\n", { plain = true })
    table.insert(lines, string.format("- `%s`: %s", f.label, text[1]))
    for i = 2, #text do
      table.insert(lines, "  " .. text[i])
    end
  end
  return table.concat(lines, "\n")
end

-- one graphql request that creates a pending review, see :h remark-github
function M.request(pr, plan)
  local defs = {
    "$pr: ID!",
    "$commit: GitObjectID",
    "$body: String",
    "$threads: [DraftPullRequestReviewThread]",
  }
  local fields = {
    "review: addPullRequestReview(input: {pullRequestId: $pr, commitOID: $commit, "
      .. "body: $body, threads: $threads}) { pullRequestReview { url } }",
  }
  local vars = { pr = pr.id, commit = pr.headRefOid, body = M.body(plan), threads = plan.threads }
  -- review threads can't be file level, so those get added to the pending review after
  for i, f in ipairs(plan.files) do
    vim.list_extend(defs, { string.format("$path%d: String!, $body%d: String!", i, i) })
    table.insert(
      fields,
      string.format(
        "file%d: addPullRequestReviewThread(input: {pullRequestId: $pr, path: $path%d, "
          .. "body: $body%d, subjectType: FILE}) { thread { id } }",
        i,
        i,
        i
      )
    )
    vars["path" .. i] = f.path
    vars["body" .. i] = f.body
  end
  return {
    query = "mutation(" .. table.concat(defs, ", ") .. ") { " .. table.concat(fields, " ") .. " }",
    variables = vars,
  }
end

function M.command(request)
  return "gh api graphql --input - <<'REMARK_EOF'\n" .. vim.json.encode(request) .. "\nREMARK_EOF"
end

local function gh(args, stdin)
  local out, err = M.run(vim.list_extend({ "gh" }, args), stdin)
  if not out then
    error(err, 0)
  end
  return out
end

-- line numbers come from the local files, so they're only right if those match the pr
local function check_drift(pr, root, plan)
  local warnings = {}
  local head = M.run({ "git", "rev-parse", "HEAD" })
  if head and vim.trim(head) ~= pr.headRefOid then
    table.insert(
      warnings,
      string.format("local HEAD isn't #%d's head commit, line numbers might be off", pr.number)
    )
  end
  local paths = {}
  for _, t in ipairs(vim.list_extend(vim.list_slice(plan.threads), plan.files)) do
    paths[t.path] = true
  end
  if vim.tbl_isempty(paths) then
    return warnings
  end
  local cmd =
    vim.list_extend({ "git", "-C", root, "status", "--porcelain", "--" }, vim.tbl_keys(paths))
  local status = M.run(cmd)
  if status and vim.trim(status) ~= "" then
    table.insert(
      warnings,
      "commented files have uncommitted changes, line numbers might not match the pr"
    )
  end
  return warnings
end

local function counts(plan)
  return string.format(
    "%d inline, %d file, %d in the body",
    #plan.threads,
    #plan.files,
    #plan.folded
  )
end

local function copy(pr, plan, request, warnings)
  local ui = require("remark.ui")
  local where = ui.copy(M.command(request)) and "clipboard" or "unnamed register"
  ui.notify(
    string.format(
      "copied gh command for #%d to the %s (%s), run it to create a pending review",
      pr.number,
      where,
      counts(plan)
    )
  )
  for _, w in ipairs(warnings) do
    ui.notify(w, vim.log.levels.WARN)
  end
end

-- vim.ui.select that yields for pickers that answer later, the default one answers straight away
local function select(items, opts)
  local co = coroutine.running()
  local answered, choice, waiting = false, nil, false
  vim.ui.select(items, opts, function(c)
    if waiting then
      resume(co, c)
    else
      answered, choice = true, c
    end
  end)
  if answered then
    return choice
  end
  waiting = true
  return coroutine.yield()
end

local function create(pr, plan, request)
  require("remark.ui").notify(string.format("creating pending review for #%d...", pr.number))
  local out = gh({ "api", "graphql", "--input", "-" }, vim.json.encode(request))
  local ok, res = pcall(vim.json.decode, out)
  local url = ok and vim.tbl_get(res, "data", "review", "pullRequestReview", "url")
  local ui = require("remark.ui")
  ui.notify(
    string.format("created pending review for #%d (%s): %s", pr.number, counts(plan), url or pr.url)
  )
  if require("remark.config").options.github.open then
    -- the files tab is where the pending comments show and the review gets submitted
    local _, err = vim.ui.open(pr.url .. "/files")
    if err then
      ui.notify("couldn't open the pr: " .. err, vim.log.levels.WARN)
    end
  end
end

local function run(pr, plan, request, warnings)
  if #warnings > 0 then
    local choice = select({ "Yes", "No" }, {
      prompt = table.concat(warnings, ", ") .. ". Create the review anyway?",
    })
    if choice ~= "Yes" then
      return
    end
  end
  create(pr, plan, request)
end

local modes = { copy = copy, run = run }

function M.export(review)
  local mode = require("remark.config").options.github.mode
  if not modes[mode] then
    error(string.format("github.mode must be 'copy' or 'run', got '%s'", tostring(mode)), 0)
  end
  if vim.fn.executable("gh") == 0 then
    error("gh isn't installed, see https://cli.github.com", 0)
  end
  require("remark.ui").notify("fetching the pr from github...")
  resume(coroutine.create(function()
    local pr = vim.json.decode(gh({ "pr", "view", "--json", "id,number,url,headRefOid" }))
    local root = M.run({ "git", "rev-parse", "--show-toplevel" })
    if not root then
      error("not in a git repo", 0)
    end
    root = vim.trim(root)
    local diff = gh({ "pr", "diff", "--color", "never" })

    local plan = M.plan(review, { root = root, diff = M.parse_diff(diff) })
    modes[mode](pr, plan, M.request(pr, plan), check_drift(pr, root, plan))
  end))
end

return M
