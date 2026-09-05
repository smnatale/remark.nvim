local M = {}

function M.path(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return nil
  end
  -- non-file buffers (diffview://, fugitive:// etc) keep their full name
  if name:match("^%a[%w+.-]*://") then
    return name
  end
  return vim.fn.fnamemodify(name, ":.")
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
  if not comment.start_line then
    return comment.path
  end
  if comment.start_line == comment.end_line then
    return string.format("%s:%d", comment.path, comment.start_line)
  end
  return string.format("%s:%d-%d", comment.path, comment.start_line, comment.end_line)
end

return M
