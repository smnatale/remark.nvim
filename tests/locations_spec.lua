local h = require("tests.helpers")
local test, eq = h.test, h.eq

local function tracked(lines, start_line, end_line)
  local bufnr = h.edit("lua/cart.lua", lines)
  local locations = require("remark.locations")
  local loc = locations.capture(bufnr, start_line, end_line)
  loc.text = "x"
  local c = require("remark.session").add(loc)
  locations.attach(c, bufnr)
  return c, bufnr
end

local function lines_of(c)
  require("remark.locations").refresh(c)
  return { c.start_line, c.end_line }
end

test("path is stored absolute and shown relative to cwd", function()
  h.reset()
  local locations = require("remark.locations")
  local bufnr = h.edit("lua/cart.lua", { "x" })
  local path = locations.path(bufnr)
  eq(path, vim.api.nvim_buf_get_name(bufnr))
  eq(locations.display(path), "lua/cart.lua")
  eq(locations.label({ path = path, start_line = 1, end_line = 1 }), "lua/cart.lua:1")
end)

test("short label drops the directories", function()
  local label = require("remark.locations").label
  local path = vim.fn.getcwd() .. "/lua/remark/cart.lua"
  eq(label({ path = path, start_line = 3, end_line = 3 }, true), "cart.lua:3")
  eq(label({ path = path, start_line = 3, end_line = 7 }, true), "cart.lua:3-7")
  eq(label({ path = path }, true), "cart.lua")
  eq(
    label({ path = "diffview:///repo/.git/abc/lua/cart.lua", start_line = 2, end_line = 2 }, true),
    "cart.lua:2"
  )
end)

test("path keeps non-file buffer names", function()
  h.reset()
  local bufnr = vim.api.nvim_create_buf(true, true)
  vim.api.nvim_buf_set_name(bufnr, "diffview:///repo/.git/abc/lua/cart.lua")
  eq(require("remark.locations").path(bufnr), "diffview:///repo/.git/abc/lua/cart.lua")
end)

test("capture needs a named buffer", function()
  h.reset()
  local loc, err = require("remark.locations").capture(vim.api.nvim_create_buf(true, true), 1, 1)
  eq(loc, nil)
  eq(err, "buffer has no name")
end)

test("capture needs a file buffer", function()
  h.reset()
  local bufnr = vim.api.nvim_create_buf(true, true)
  vim.api.nvim_buf_set_name(bufnr, "zdiff://uncommitted/abc123")
  local loc, err = require("remark.locations").capture(bufnr, 1, 1)
  eq(loc, nil)
  eq(err, "not a file buffer, jump to the source line first")
end)

test("capture orders a reversed range", function()
  h.reset()
  local bufnr = h.edit("a.lua", { "1", "2", "3" })
  local loc = require("remark.locations").capture(bufnr, 3, 1)
  eq({ loc.start_line, loc.end_line }, { 1, 3 })
end)

test("capture w/o line2 is a single line", function()
  h.reset()
  local bufnr = h.edit("a.lua", { "1", "2", "3" })
  local loc = require("remark.locations").capture(bufnr, 2)
  eq({ loc.start_line, loc.end_line }, { 2, 2 })
end)

test("follows lines inserted above", function()
  h.reset()
  local c, bufnr = tracked({ "1", "2", "3", "4" }, 2, 3)
  vim.api.nvim_buf_set_lines(bufnr, 0, 0, false, { "new", "new" })
  eq(lines_of(c), { 4, 5 })
end)

test("grows w/ lines inserted inside the range", function()
  h.reset()
  local c = tracked({ "1", "2", "3", "4" }, 2, 3)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  vim.cmd("normal! Oinside")
  eq(lines_of(c), { 2, 4 })
end)

test("ignores lines added right below the range", function()
  h.reset()
  local c = tracked({ "1", "2", "3", "4" }, 2, 3)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  vim.cmd("normal! obelow")
  eq(lines_of(c), { 2, 3 })
end)

test("shrinks when the last line of the range is deleted", function()
  h.reset()
  local c = tracked({ "1", "2", "3", "4", "5" }, 2, 4)
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  vim.cmd("normal! dd")
  eq(lines_of(c), { 2, 3 })
  eq(require("remark.locations").read_lines(c), { "2", "3" })
end)

test("shrinks when the last line of the buffer is deleted", function()
  h.reset()
  local c = tracked({ "1", "2", "3" }, 2, 3)
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  vim.cmd("normal! dd")
  eq(lines_of(c), { 2, 2 })
end)

test("single empty line moves w/ lines inserted above", function()
  h.reset()
  local c = tracked({ "1", "", "3" }, 2, 2)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.cmd("normal! oabove")
  eq(lines_of(c), { 3, 3 })
end)

test("keeps last known lines when the range is deleted", function()
  h.reset()
  local c = tracked({ "1", "2", "3", "4" }, 2, 3)
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "new" })
  eq(lines_of(c), { 3, 4 })
  vim.api.nvim_buf_set_lines(0, 2, 4, false, {})
  eq(lines_of(c), { 3, 4 })
end)

test("flags the range while its lines are deleted, undo brings it back", function()
  h.reset()
  local c = tracked({ "1", "2", "3", "4" }, 2, 3)
  vim.cmd("normal! 2G2dd")
  eq(lines_of(c), { 2, 3 })
  eq(c.lines_deleted, true)
  vim.cmd("normal! u")
  eq(lines_of(c), { 2, 3 })
  eq(c.lines_deleted, nil)
end)

test("doesn't reattach a remark whose lines were deleted", function()
  h.reset()
  local c = tracked({ "1", "2", "3" }, 2, 2)
  vim.cmd("normal! 2Gdd")
  vim.cmd("silent write | bwipeout")
  vim.cmd.edit("lua/cart.lua")
  eq(c.mark, nil)
  eq(c.lines_deleted, true)
end)

test("label of a remark whose lines were deleted is just the file", function()
  h.reset()
  local c = tracked({ "1", "2", "3" }, 2, 2)
  vim.cmd("normal! 2Gdd")
  require("remark.locations").refresh(c)
  eq(require("remark.locations").label(c), "lua/cart.lua")
end)

test("syncs on unload and reattaches on reopen", function()
  h.reset()
  local c = tracked({ "1", "2", "3" }, 2, 2)
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "new" })
  vim.cmd("silent write | bwipeout")
  eq(c.mark, nil)
  eq(lines_of(c), { 3, 3 })
  vim.cmd.edit("lua/cart.lua")
  assert(c.mark, "should reattach")
  vim.api.nvim_buf_set_lines(0, 0, 0, false, { "again" })
  eq(lines_of(c), { 4, 4 })
end)

test("detach removes the extmark", function()
  h.reset()
  local locations = require("remark.locations")
  local c, bufnr = tracked({ "1", "2" }, 1, 1)
  locations.detach(c)
  eq(#vim.api.nvim_buf_get_extmarks(bufnr, locations.ns, 0, -1, {}), 0)
end)

-- { start_row, end_row, sign_text } of every sign that's drawn, invalid marks are hidden
local function signs(bufnr)
  local ns = require("remark.locations").ns
  local out = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })) do
    if m[4].sign_text and not m[4].invalid then
      table.insert(out, { m[2], m[4].end_row, m[4].sign_text })
    end
  end
  return out
end

test("signs cover exactly the commented lines", function()
  h.reset()
  local _, bufnr = tracked({ "1", "2", "3", "4" }, 2, 3)
  -- nvim pads sign text to 2 cells
  eq(signs(bufnr), { { 1, 2, "▎ " } })
end)

test("signs follow the range after deleting its last line", function()
  h.reset()
  local _, bufnr = tracked({ "1", "2", "3", "4", "5" }, 2, 4)
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  vim.cmd("normal! dd")
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = bufnr })
  eq(signs(bufnr), { { 1, 2, "▎ " } })
end)

test("signs go away when the whole range is deleted", function()
  h.reset()
  local _, bufnr = tracked({ "1", "2", "3", "4" }, 2, 3)
  vim.api.nvim_buf_set_lines(bufnr, 1, 3, false, {})
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = bufnr })
  eq(signs(bufnr), {})
end)

test("no signs when disabled", function()
  h.reset()
  require("remark").setup({ signs = false })
  local locations = require("remark.locations")
  local _, bufnr = tracked({ "1", "2" }, 1, 1)
  local marks = vim.api.nvim_buf_get_extmarks(bufnr, locations.ns, 0, -1, { details = true })
  eq(marks[1][4].sign_text, nil)
end)

-- { row, text } of every virtual text that's drawn, invalid marks are hidden
local function virt_texts(bufnr)
  local ns = require("remark.locations").ns
  local out = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })) do
    if m[4].virt_text and not m[4].invalid then
      table.insert(out, { m[2], m[4].virt_text[1][1], m[4].virt_text[1][2] })
    end
  end
  return out
end

local function reset_w_virtual_text()
  h.reset()
  require("remark").setup({ virtual_text = true })
end

test("virtual text shows the remark's first line", function()
  reset_w_virtual_text()
  h.answer("first\nsecond")
  local bufnr = h.edit("lua/cart.lua", { "1", "2", "3" })
  vim.cmd("2,3RemarkComment")
  eq(virt_texts(bufnr), { { 1, "■ first", "RemarkText" } })
end)

test("virtual text follows edits to the remark", function()
  reset_w_virtual_text()
  h.answer("old", "new")
  local bufnr = h.edit("lua/cart.lua", { "1", "2" })
  vim.cmd("2RemarkComment")
  vim.cmd("2RemarkComment")
  eq(virt_texts(bufnr), { { 1, "■ new", "RemarkText" } })
end)

test("virtual text goes away w/ the range or the remark", function()
  reset_w_virtual_text()
  local locations = require("remark.locations")
  local c, bufnr = tracked({ "1", "2", "3" }, 2, 2)
  eq(#virt_texts(bufnr), 1)
  vim.api.nvim_buf_set_lines(bufnr, 1, 2, false, {})
  vim.api.nvim_exec_autocmds("TextChanged", { buffer = bufnr })
  eq(virt_texts(bufnr), {})
  locations.detach(c)
  eq(#vim.api.nvim_buf_get_extmarks(bufnr, locations.ns, 0, -1, {}), 0)
end)

test("no virtual text for file remarks", function()
  reset_w_virtual_text()
  h.answer("whole file")
  local bufnr = h.edit("lua/cart.lua", { "1" })
  vim.cmd("RemarkComment!")
  eq(virt_texts(bufnr), {})
end)

test("no virtual text by default, signs still show", function()
  h.reset()
  local _, bufnr = tracked({ "1", "2" }, 1, 1)
  eq(virt_texts(bufnr), {})
  eq(signs(bufnr), { { 0, 0, "▎ " } })
end)

test("read_lines from the buffer or disk", function()
  h.reset()
  local locations = require("remark.locations")
  local c = tracked({ "1", "2", "3" }, 2, 3)
  vim.api.nvim_buf_set_text(0, 1, 0, 1, 1, { "unsaved" })
  eq(locations.read_lines(c), { "unsaved", "3" })
  vim.cmd("bwipeout!")
  eq(locations.read_lines(c), { "2", "3" })
  eq(locations.read_lines({ path = "lua/cart.lua" }), nil)
end)

h.done()
