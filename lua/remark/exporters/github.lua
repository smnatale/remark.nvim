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
  local plan = { threads = {}, skipped = {} }
  for _, c in ipairs(review.comments) do
    local path = M.repo_path(c.path, ctx.root)
    local lines = path and ctx.diff[path]
    if lines and c.start_line and in_one_hunk(lines, c.start_line, c.end_line) then
      local thread = { path = path, line = c.end_line, side = "RIGHT", body = c.text }
      if c.start_line ~= c.end_line then
        thread.startLine = c.start_line
        thread.startSide = "RIGHT"
      end
      table.insert(plan.threads, thread)
    else
      table.insert(plan.skipped, c)
    end
  end
  return plan
end

return M
