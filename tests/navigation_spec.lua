local h = require("tests.helpers")
local test, eq = h.test, h.eq

local function add(path, bufnr, line)
  local comment = require("remark.session").add({
    path = path,
    start_line = line,
    end_line = line,
    text = "line " .. line,
  })
  require("remark.locations").attach(comment, bufnr)
  return comment
end

test("next and previous follow file and line order and wrap", function()
  h.reset()
  local a_buf = h.edit("a.lua", { "1", "2", "3", "4", "5" })
  local a_path = vim.api.nvim_buf_get_name(a_buf)
  local a2 = add(a_path, a_buf, 2)
  local a4 = add(a_path, a_buf, 4)

  local b_buf = h.edit("b.lua", { "1", "2" })
  local b_path = vim.api.nvim_buf_get_name(b_buf)
  local b1 = add(b_path, b_buf, 1)

  vim.api.nvim_set_current_buf(a_buf)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })

  eq(require("remark").next_remark().id, a2.id)
  eq(vim.fn.line("."), 2)
  eq(require("remark").next_remark().id, a4.id)
  eq(vim.fn.line("."), 4)
  eq(require("remark").next_remark().id, b1.id)
  eq(vim.api.nvim_get_current_buf(), b_buf)
  eq(require("remark").next_remark().id, a2.id)

  vim.api.nvim_set_current_buf(b_buf)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  eq(require("remark").prev_remark().id, a4.id)
  eq(require("remark").prev_remark().id, a2.id)
  eq(require("remark").prev_remark().id, b1.id)
end)

test("commands are registered and an empty review warns", function()
  h.reset()
  local commands = vim.api.nvim_get_commands({})
  assert(commands.RemarkNext)
  assert(commands.RemarkPrev)
  eq(require("remark").next_remark(), nil)
  eq(#h.notes, 1)
  eq(h.notes[1].msg, "remark: no remarks yet")
end)

h.done()
