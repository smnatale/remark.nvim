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

return M
