local M = {}

local function line_of(comment)
  return comment.start_line or 0
end

local function ordered_comments()
  local locations = require("remark.locations")
  local comments = vim.list_extend({}, require("remark.session").all())
  for _, comment in ipairs(comments) do
    locations.refresh(comment)
  end
  table.sort(comments, function(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    if line_of(a) ~= line_of(b) then
      return line_of(a) < line_of(b)
    end
    return a.id < b.id
  end)
  return comments
end

local function before(a, path, line)
  if a.path ~= path then
    return a.path < path
  end
  return line_of(a) < line
end

local function after(a, path, line)
  if a.path ~= path then
    return a.path > path
  end
  return line_of(a) > line
end

function M.jump(direction)
  local comments = ordered_comments()
  if #comments == 0 then
    require("remark.ui").notify("no remarks yet", vim.log.levels.WARN)
    return nil
  end

  local path = require("remark.locations").path(0) or ""
  local line = vim.fn.line(".")
  local target

  if direction > 0 then
    for _, comment in ipairs(comments) do
      if after(comment, path, line) then
        target = comment
        break
      end
    end
    target = target or comments[1]
  else
    for i = #comments, 1, -1 do
      if before(comments[i], path, line) then
        target = comments[i]
        break
      end
    end
    target = target or comments[#comments]
  end

  require("remark.ui").jump(target)
  return target
end

return M
