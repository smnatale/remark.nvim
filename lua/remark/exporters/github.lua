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

-- swapped out in tests, returns stdout or nil + error
function M.run(cmd)
  local ok, res = pcall(function()
    return vim.system(cmd, { text = true }):wait(15000)
  end)
  if not ok then
    return nil, tostring(res)
  end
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

local function gh(args)
  local out, err = M.run(vim.list_extend({ "gh" }, args))
  if not out then
    error(err, 0)
  end
  return out
end

-- line numbers come from the local files, so they're only right if those match the pr
local function check_drift(pr, root, plan)
  local ui = require("remark.ui")
  local head = M.run({ "git", "rev-parse", "HEAD" })
  if head and vim.trim(head) ~= pr.headRefOid then
    ui.notify(
      string.format("local HEAD isn't #%d's head commit, line numbers might be off", pr.number),
      vim.log.levels.WARN
    )
  end
  local paths = {}
  for _, t in ipairs(vim.list_extend(vim.list_slice(plan.threads), plan.files)) do
    paths[t.path] = true
  end
  if vim.tbl_isempty(paths) then
    return
  end
  local cmd =
    vim.list_extend({ "git", "-C", root, "status", "--porcelain", "--" }, vim.tbl_keys(paths))
  local status = M.run(cmd)
  if status and vim.trim(status) ~= "" then
    ui.notify(
      "commented files have uncommitted changes, line numbers might not match the pr",
      vim.log.levels.WARN
    )
  end
end

function M.export(review)
  if vim.fn.executable("gh") == 0 then
    error("gh isn't installed, see https://cli.github.com", 0)
  end
  local pr = vim.json.decode(gh({ "pr", "view", "--json", "id,number,url,headRefOid" }))
  local root = M.run({ "git", "rev-parse", "--show-toplevel" })
  if not root then
    error("not in a git repo", 0)
  end
  root = vim.trim(root)
  local diff = gh({ "pr", "diff", "--color", "never" })

  local plan = M.plan(review, { root = root, diff = M.parse_diff(diff) })
  local ui = require("remark.ui")
  local where = ui.copy(M.command(M.request(pr, plan))) and "clipboard" or "unnamed register"
  ui.notify(
    string.format(
      "copied gh command for #%d to the %s (%d inline, %d file, %d in the body), "
        .. "run it to create a pending review",
      pr.number,
      where,
      #plan.threads,
      #plan.files,
      #plan.folded
    )
  )
  check_drift(pr, root, plan)
end

return M
