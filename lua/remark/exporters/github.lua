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

return M
