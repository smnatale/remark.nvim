vim.opt.rtp:prepend(vim.fn.getcwd())

local M = {}

local passed, failed = 0, 0

function M.test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    print("FAIL " .. name .. "\n  " .. tostring(err))
  end
end

function M.eq(actual, expected)
  if not vim.deep_equal(actual, expected) then
    error(string.format("expected %s, got %s", vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function M.done()
  print(string.format("%d passed, %d failed", passed, failed))
  os.exit(failed > 0 and 1 or 0)
end

-- fake clipboard so tests never touch the real one
M.clipboard = {}
vim.g.clipboard = {
  name = "test",
  copy = {
    ["+"] = function(lines)
      M.clipboard = lines
    end,
    ["*"] = function(lines)
      M.clipboard = lines
    end,
  },
  paste = {
    ["+"] = function()
      return M.clipboard
    end,
    ["*"] = function()
      return M.clipboard
    end,
  },
}

M.notes = {}
vim.notify = function(msg, level)
  table.insert(M.notes, { msg = msg, level = level })
end

-- answers vim.fn.confirm w/ M.confirm_choice and counts how often it asked
M.confirm_choice, M.confirmed = 2, 0
vim.fn.confirm = function()
  M.confirmed = M.confirmed + 1
  return M.confirm_choice
end

-- queues answers for remark floats, nil means cancelled
local answers, answered = {}, 0
function M.answer(...)
  answers, answered = vim.F.pack_len(...), 0
end

function M.float_open()
  return vim.api.nvim_win_get_config(0).relative ~= ""
end

-- replaces the float's text, out of the insert mode it opens in
function M.type(text)
  vim.cmd.stopinsert()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(text, "\n", { plain = true }))
end

-- answers the open float like a user: types the next answer and :wq, or :q! when it's nil
function M.answer_float()
  answered = answered + 1
  local text = answers[answered]
  if text == nil then
    return vim.cmd("q!")
  end
  M.type(text)
  vim.cmd("wq")
  -- blank text isn't saved, so the float is still open
  if M.float_open() then
    vim.cmd("q!")
  end
end

-- runs a command and answers the float it opens
function M.cmd(command)
  vim.cmd(command)
  if M.float_open() then
    M.answer_float()
  end
end

-- picks vim.ui.select items by index in order
function M.pick(...)
  local picks = { ... }
  vim.ui.select = function(items, opts, cb)
    M.last_select = { items = items, opts = opts }
    cb(items[table.remove(picks, 1)])
  end
end

-- fresh modules, buffers and a temp cwd for each test
function M.reset()
  vim.cmd("silent! %bwipeout!")
  for name in pairs(package.loaded) do
    if name:match("^remark") then
      package.loaded[name] = nil
    end
  end
  M.notes = {}
  M.last_select, M.last_float = nil, nil
  answers, answered = {}, 0
  M.confirm_choice, M.confirmed = 2, 0
  M.clipboard = {}
  -- keeps files remark writes to stdpath("cache") out of the real one
  vim.env.XDG_CACHE_HOME = vim.fn.tempname()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  vim.cmd.cd(dir)
  vim.g.loaded_remark = nil
  vim.cmd.runtime("plugin/remark.lua")
  -- records what each float opened w/ (title, text)
  local float = require("remark.float")
  local open = float.open
  float.open = function(opts)
    M.last_float = opts
    open(opts)
  end
end

function M.write(path, lines)
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  vim.fn.writefile(lines, path)
end

function M.edit(path, lines)
  M.write(path, lines)
  vim.cmd.edit(path)
  return vim.api.nvim_get_current_buf()
end

function M.buf_lines(bufnr)
  return vim.api.nvim_buf_get_lines(bufnr or 0, 0, -1, false)
end

return M
