local M = {}

function M.setup(opts)
  require("remark.config").setup(opts)
end

function M.start()
  require("remark.ui").start()
end

function M.comment(line1, line2)
  require("remark.ui").comment(line1, line2)
end

return M
