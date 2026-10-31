local M = {}

local function sorted(comments)
  local list = vim.list_slice(comments)
  table.sort(list, function(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    -- file level comments go first within a file
    local al, bl = a.start_line or 0, b.start_line or 0
    if al ~= bl then
      return al < bl
    end
    return a.id < b.id
  end)
  return list
end

local function snippet(c)
  local fence = "```"
  -- make sure the fence is longer than any backtick run in the code
  while vim.iter(c.code):any(function(l)
    return l:find(fence, 1, true) ~= nil
  end) do
    fence = fence .. "`"
  end
  local lang = vim.filetype.match({ filename = c.path }) or ""
  local lines = { "", fence .. lang }
  vim.list_extend(lines, c.code)
  table.insert(lines, fence)
  return lines
end

function M.format(comments, opts)
  opts = opts or {}
  local lines = { "Review Comments", "===============", "" }
  if #comments == 0 then
    table.insert(lines, "No comments.")
    return lines
  end

  for i, c in ipairs(sorted(comments)) do
    if i > 1 then
      vim.list_extend(lines, { "---", "" })
    end
    table.insert(lines, "File: " .. c.path)
    if c.start_line == nil then
      vim.list_extend(lines, { "", "File-level comment:" })
    else
      if c.start_line == c.end_line then
        table.insert(lines, "Line: " .. c.start_line)
      else
        table.insert(lines, string.format("Lines: %d-%d", c.start_line, c.end_line))
      end
      if opts.snippets and c.code and #c.code > 0 then
        vim.list_extend(lines, snippet(c))
      end
      vim.list_extend(lines, { "", "Comment:" })
    end
    vim.list_extend(lines, vim.split(c.text, "\n", { plain = true }))
    table.insert(lines, "")
  end
  return lines
end

local buf = nil

local function open_window(bufnr)
  local win = vim.fn.bufwinid(bufnr)
  if win ~= -1 then
    vim.api.nvim_set_current_win(win)
    return
  end
  local open = require("remark.config").options.open
  if open == "vsplit" then
    vim.cmd("vsplit")
  elseif open == "split" then
    vim.cmd("split")
  elseif open == "tab" then
    vim.cmd("tab split")
  end
  vim.api.nvim_win_set_buf(0, bufnr)
end

function M.lines(review)
  return M.format(review.comments, { snippets = require("remark.config").options.snippets })
end

function M.copy(review)
  local ui = require("remark.ui")
  local text = table.concat(M.lines(review), "\n")
  local count = #review.comments
  if vim.fn.has("clipboard") == 1 then
    vim.fn.setreg("+", text)
    ui.notify(string.format("copied %d remark(s) to the clipboard", count))
  else
    vim.fn.setreg('"', text)
    ui.notify(
      string.format("no clipboard, copied %d remark(s) to the unnamed register", count),
      vim.log.levels.WARN
    )
  end
end

function M.open(review)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].filetype = "markdown"
    vim.api.nvim_buf_set_name(buf, "remark://review")
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, M.lines(review))
  vim.bo[buf].modified = false
  open_window(buf)
  return buf
end

return M
