local h = require("tests.helpers")
local test, eq = h.test, h.eq

local function entries(list)
  return vim.tbl_map(function(i)
    return { vim.fn.bufname(i.bufnr), i.lnum, i.end_lnum, i.text }
  end, list)
end

local function qf()
  return entries(vim.fn.getqflist())
end

test("fills and opens the quickfix list sorted by location", function()
  h.reset()
  h.answer("second", "first\n  more", "whole file")
  h.edit("b.lua", { "1", "2", "3" })
  vim.cmd("3RemarkComment")
  h.edit("a.lua", { "1", "2", "3" })
  vim.cmd("1,2RemarkComment")
  vim.cmd("RemarkComment!")
  vim.cmd("RemarkExport quickfix")
  eq(qf(), {
    { "a.lua", 0, 0, "whole file" },
    { "a.lua", 1, 2, "first more" },
    { "b.lua", 3, 3, "second" },
  })
  eq(vim.fn.getqflist({ title = 1 }).title, "remark")
  eq(vim.bo.buftype, "quickfix")
end)

test("uses the tracked lines after edits", function()
  h.reset()
  h.answer("a remark")
  h.edit("a.lua", { "1", "2" })
  vim.cmd("2RemarkComment")
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "new" })
  vim.cmd("RemarkExport quickfix")
  eq(qf(), { { "a.lua", 3, 3, "a remark" } })
end)

test("leaves the quickfix list alone w/o remarks", function()
  h.reset()
  vim.fn.setqflist({}, " ", { title = "other" })
  vim.cmd("RemarkExport quickfix")
  eq(vim.fn.getqflist({ title = 1 }).title, "other")
  eq(h.notes[#h.notes].msg, "remark: no remarks yet")
end)

test("loclist only has the current file's remarks", function()
  h.reset()
  h.answer("in b", "second", "first")
  h.edit("b.lua", { "1" })
  vim.cmd("1RemarkComment")
  h.edit("a.lua", { "1", "2" })
  vim.cmd("2RemarkComment")
  vim.cmd("1RemarkComment")
  local win = vim.api.nvim_get_current_win()
  vim.cmd("RemarkExport loclist")
  eq(entries(vim.fn.getloclist(win)), {
    { "a.lua", 1, 1, "first" },
    { "a.lua", 2, 2, "second" },
  })
  eq(vim.fn.getloclist(win, { title = 1 }).title, "remark")
  eq(vim.fn.getqflist(), {})
  eq(vim.bo.buftype, "quickfix")
end)

test("loclist warns when the file has no remarks", function()
  h.reset()
  h.answer("in b")
  h.edit("b.lua", { "1" })
  vim.cmd("1RemarkComment")
  h.edit("a.lua", { "1" })
  vim.cmd("RemarkExport loclist")
  eq(vim.fn.getloclist(0), {})
  eq(h.notes[#h.notes].msg, "remark: no remarks in this file")
  eq(h.notes[#h.notes].level, vim.log.levels.WARN)
end)

h.done()
