local session = require("remark.session")
local locations = require("remark.locations")

local M = {}

local function notify(msg, level)
  vim.notify("remark: " .. msg, level or vim.log.levels.INFO)
end
M.notify = notify

function M.comment(opts)
  local bufnr = vim.api.nvim_get_current_buf()
  local loc, err
  if opts.file then
    loc, err = locations.capture(bufnr)
  else
    loc, err = locations.capture(bufnr, opts.line1, opts.line2)
  end
  if not loc then
    return notify("can't comment here, " .. err, vim.log.levels.WARN)
  end

  vim.ui.input({ prompt = "Remark (" .. locations.label(loc) .. "): " }, function(text)
    if not text or vim.trim(text) == "" then
      return
    end
    local _, started = session.ensure()
    if started then
      notify("started a new review")
    end
    loc.text = text
    locations.attach(session.add(loc), bufnr)
  end)
end

function M.start()
  local function start()
    for _, c in ipairs(session.all()) do
      locations.detach(c)
    end
    session.start()
    notify("started a new review")
  end

  local count = #session.all()
  if count == 0 then
    return start()
  end
  vim.ui.select({ "Yes", "No" }, {
    prompt = string.format("Discard %d remark(s) and start a new review?", count),
  }, function(choice)
    if choice == "Yes" then
      start()
    end
  end)
end

function M.comments()
  local comments = session.all()
  for _, c in ipairs(comments) do
    locations.refresh(c)
  end
  return comments
end

return M
