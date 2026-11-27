local M = {}

M.ns = vim.api.nvim_create_namespace("remark")

-- absolute, so remarks still point at the right file after a :cd
function M.path(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return nil
  end
  return name
end

-- relative to the current cwd for showing and exporting
-- non-file buffers (diffview://, fugitive:// etc) keep their full name
function M.display(path)
  if path:match("^%a[%w+.-]*://") then
    return path
  end
  return vim.fn.fnamemodify(path, ":.")
end

function M.capture(bufnr, line1, line2)
  local path = M.path(bufnr)
  if not path then
    return nil, "buffer has no name"
  end
  if not line1 then
    return { path = path, bufnr = bufnr }
  end
  if line1 > line2 then
    line1, line2 = line2, line1
  end
  return { path = path, start_line = line1, end_line = line2, bufnr = bufnr }
end

function M.label(comment)
  local path = M.display(comment.path)
  if not comment.start_line then
    return path
  end
  if comment.start_line == comment.end_line then
    return string.format("%s:%d", path, comment.start_line)
  end
  return string.format("%s:%d-%d", path, comment.start_line, comment.end_line)
end

local function loaded(bufnr)
  return bufnr ~= nil and vim.api.nvim_buf_is_loaded(bufnr)
end

function M.attach(comment, bufnr)
  if not comment.start_line or not loaded(bufnr) then
    return
  end
  if comment.end_line > vim.api.nvim_buf_line_count(bufnr) then
    return
  end
  comment.bufnr = bufnr
  local opts = {
    end_row = comment.end_line - 1,
    end_col = 0,
    end_right_gravity = true,
    invalidate = true,
  }
  local cfg = require("remark.config").options
  if cfg.signs then
    opts.sign_text = cfg.sign_text
    opts.sign_hl_group = "RemarkSign"
  end
  comment.mark = vim.api.nvim_buf_set_extmark(bufnr, M.ns, comment.start_line - 1, 0, opts)
end

function M.detach(comment)
  if comment.mark and loaded(comment.bufnr) then
    vim.api.nvim_buf_del_extmark(comment.bufnr, M.ns, comment.mark)
  end
  comment.bufnr, comment.mark = nil, nil
end

-- pulls current line numbers from the extmark, keeps the last known ones if it's gone
function M.refresh(comment)
  if not (comment.mark and loaded(comment.bufnr)) then
    return
  end
  local pos =
    vim.api.nvim_buf_get_extmark_by_id(comment.bufnr, M.ns, comment.mark, { details = true })
  if not pos[1] or pos[3].invalid then
    return
  end
  comment.start_line = pos[1] + 1
  comment.end_line = pos[3].end_row + 1
end

function M.read_lines(comment)
  if not comment.start_line then
    return nil
  end
  if loaded(comment.bufnr) then
    return vim.api.nvim_buf_get_lines(
      comment.bufnr,
      comment.start_line - 1,
      comment.end_line,
      false
    )
  end
  if vim.fn.filereadable(comment.path) == 1 then
    local lines = vim.fn.readfile(comment.path, "", comment.end_line)
    return vim.list_slice(lines, comment.start_line, comment.end_line)
  end
end

local group = vim.api.nvim_create_augroup("remark", { clear = true })

vim.api.nvim_create_autocmd("BufUnload", {
  group = group,
  callback = function(args)
    for _, c in ipairs(require("remark.session").all()) do
      if c.bufnr == args.buf then
        M.refresh(c)
        c.bufnr, c.mark = nil, nil
      end
    end
  end,
})

vim.api.nvim_create_autocmd("BufReadPost", {
  group = group,
  callback = function(args)
    local path = M.path(args.buf)
    for _, c in ipairs(require("remark.session").all()) do
      if c.path == path and not c.mark then
        M.attach(c, args.buf)
      end
    end
  end,
})

return M
