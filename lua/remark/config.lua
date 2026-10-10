local M = {}

M.defaults = {
  -- where the exported review opens: "vsplit", "split", "tab" or "current"
  open = "vsplit",
  -- include the commented code in exports
  snippets = true,
  signs = true,
  sign_text = "▎",
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  return M.options
end

return M
