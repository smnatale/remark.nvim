local M = {}

function M.setup(opts)
  require("remark.config").setup(opts)
end

function M.start()
  require("remark.ui").start()
end

-- opts: { line1, line2 } for lines, or { file = true } for the whole file
function M.comment(opts)
  require("remark.ui").comment(opts or {})
end

function M.list()
  require("remark.ui").list()
end

function M.edit()
  require("remark.ui").edit()
end

function M.delete()
  require("remark.ui").delete()
end

function M.done()
  local comments = require("remark.ui").comments()
  if #comments == 0 then
    return require("remark.ui").notify("no remarks yet", vim.log.levels.WARN)
  end
  require("remark.exporters.text").export(comments)
end

return M
