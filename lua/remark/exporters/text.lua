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

function M.format(comments)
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

function M.export(review)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].filetype = "markdown"
    vim.api.nvim_buf_set_name(buf, "remark://review")
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, M.format(review.comments))
  vim.bo[buf].modified = false
  open_window(buf)
  return buf
end

return M
