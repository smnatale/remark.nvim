local h = require("tests.helpers")
local test, eq = h.test, h.eq

-- don't depend on gh or a clipboard wherever the tests run
local gh_installed, clipboard = true, true
local executable, has = vim.fn.executable, vim.fn.has
vim.fn.executable = function(name)
  if name == "gh" then
    return gh_installed and 1 or 0
  end
  return executable(name)
end
vim.fn.has = function(feature)
  if feature == "clipboard" then
    return clipboard and 1 or 0
  end
  return has(feature)
end

local report
for _, kind in ipairs({ "start", "ok", "warn", "error" }) do
  vim.health[kind] = function(msg)
    table.insert(report, kind .. ": " .. msg)
  end
end

-- runs the check w/ gh auth status exiting w/ code and stderr
local function check(code, stderr)
  report = {}
  local system = vim.system
  vim.system = function(cmd)
    eq(cmd, { "gh", "auth", "status" })
    return {
      wait = function()
        return { code = code, stdout = "", stderr = stderr }
      end,
    }
  end
  -- checkhealth runs checks in a coroutine, so do the same
  local ok, err = coroutine.resume(coroutine.create(require("remark.health").check))
  vim.system = system
  assert(ok, err)
  return report
end

test("all good", function()
  h.reset()
  gh_installed, clipboard = true, true
  eq(check(0), {
    "start: remark",
    "ok: Neovim >= 0.12",
    "ok: clipboard provider found",
    'ok: open = "vsplit"',
    'ok: github.mode = "copy"',
    "start: remark: GitHub export (optional)",
    "ok: gh is installed",
    "ok: gh is logged in",
  })
end)

test("no clipboard warns about the unnamed register", function()
  h.reset()
  gh_installed, clipboard = true, false
  eq(check(0)[3], "warn: no clipboard provider, :RemarkDone copies to the unnamed register instead")
end)

test("bad config values are errors", function()
  h.reset()
  gh_installed, clipboard = true, true
  require("remark").setup({ open = "float", github = { mode = "post" } })
  local r = check(0)
  eq(r[4], 'error: open must be one of "vsplit", "split", "tab", "current", got "float"')
  eq(r[5], 'error: github.mode must be one of "copy", "run", got "post"')
end)

test("missing gh warns and skips the auth check", function()
  h.reset()
  gh_installed, clipboard = false, true
  local r = check(1, "should not run")
  eq(vim.list_slice(r, 6), {
    "start: remark: GitHub export (optional)",
    "warn: gh isn't installed, :RemarkExport github needs it",
  })
end)

test("gh not logged in warns w/ its output", function()
  h.reset()
  gh_installed, clipboard = true, true
  local r = check(1, "You are not logged into any GitHub hosts.")
  eq(r[#r], "warn: gh auth status failed: You are not logged into any GitHub hosts.")
end)

h.done()
