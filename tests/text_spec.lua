local h = require("tests.helpers")
local test, eq = h.test, h.eq
local text = require("remark.exporters.text")

local function comment(id, path, start_line, end_line, body, code)
  return {
    id = id,
    path = path,
    start_line = start_line,
    end_line = end_line,
    text = body,
    code = code,
  }
end

test("formats line, range and file comments", function()
  local lines = text.format({
    comment(1, "lua/cart.lua", 4, 6, "Should we account for items that don't have a price?"),
    comment(2, "lua/cart.lua", 12, 12, "Is this error handling necessary here?"),
    comment(
      3,
      "lua/api.lua",
      nil,
      nil,
      "I think we should reconsider the structure of this module."
    ),
  })
  eq(lines, {
    "Review Comments",
    "===============",
    "",
    "File: lua/api.lua",
    "",
    "File-level comment:",
    "I think we should reconsider the structure of this module.",
    "",
    "---",
    "",
    "File: lua/cart.lua",
    "Lines: 4-6",
    "",
    "Comment:",
    "Should we account for items that don't have a price?",
    "",
    "---",
    "",
    "File: lua/cart.lua",
    "Line: 12",
    "",
    "Comment:",
    "Is this error handling necessary here?",
    "",
  })
end)

test("sorts by path, file level first, then line", function()
  local lines = text.format({
    comment(1, "b.lua", 9, 9, "b9"),
    comment(2, "a.lua", 5, 5, "a5"),
    comment(3, "a.lua", nil, nil, "afile"),
    comment(4, "a.lua", 2, 3, "a2"),
  })
  local order = {}
  for _, l in ipairs(lines) do
    if l:match("^[ab]%w+$") then
      table.insert(order, l)
    end
  end
  eq(order, { "afile", "a2", "a5", "b9" })
end)

test("snippets in a fenced block w/ the filetype", function()
  local c = comment(1, "lua/cart.lua", 1, 2, "hmm", { "local x = 1", "return x" })
  local lines = text.format({ c }, { snippets = true })
  eq(vim.list_slice(lines, 5, 10), { "Lines: 1-2", "", "```lua", "local x = 1", "return x", "```" })
  eq(#text.format({ c }, { snippets = false }), 9)
end)

test("fence outgrows backticks in the code", function()
  local c = comment(1, "notes.md", 1, 1, "hmm", { "```sh" })
  local lines = text.format({ c }, { snippets = true })
  eq(vim.list_slice(lines, 7, 9), { "````markdown", "```sh", "````" })
end)

test("multi-line comment text", function()
  local lines = text.format({ comment(1, "a.lua", 1, 1, "one\ntwo") })
  eq(vim.list_slice(lines, 8, 9), { "one", "two" })
end)

test("empty review", function()
  eq(text.format({}), { "Review Comments", "===============", "", "No comments." })
end)

h.done()
