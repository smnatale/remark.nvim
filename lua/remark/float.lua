local M = {}

-- buffers by name, so closing a float w/ unsaved text keeps it as a draft
local drafts = {}

local function new_buf(opts)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = "acwrite"
  -- :q hides the buffer w/ its unsaved text, :q! throws it away
  vim.bo[buf].bufhidden = "hide"
  pcall(vim.api.nvim_buf_set_name, buf, opts.name)
  if opts.text then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(opts.text, "\n", { plain = true }))
  end
  vim.bo[buf].modified = false

  vim.api.nvim_create_autocmd("BufWriteCmd", {
    buffer = buf,
    callback = function()
      if not vim.bo[buf].modified then
        return
      end
      local text = vim.trim(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
      if text == "" then
        return require("remark.ui").notify("nothing to save, it's empty", vim.log.levels.WARN)
      end
      opts.on_save(text)
      vim.bo[buf].modified = false
    end,
  })

  vim.keymap.set("n", "<CR>", "<cmd>wq<cr>", { buffer = buf, desc = "save and close" })
  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, "<cmd>q<cr>", { buffer = buf, desc = "close, keeping unsaved text" })
  end
  return buf
end

local function centred(height)
  local width = math.min(60, vim.o.columns - 4)
  return {
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
  }
end

-- under the last of lines (over the first when there's no room) in the current window,
-- lined up w/ the code after the gutter. centred when there are no lines or no room
local function placement(lines, height)
  if not lines then
    return centred(height)
  end
  local win = vim.api.nvim_get_current_win()
  local info = vim.fn.getwininfo(win)[1]
  local last = lines[2]
  -- the last screen row of the last line, in case it wraps
  local bottom = vim.fn.screenpos(win, last, math.max(#vim.fn.getline(last), 1)).row
  local top = vim.fn.screenpos(win, lines[1], 1).row
  -- screen rows count from 1 and are 0 off screen, float rows count from 0
  local rows = height + 2
  local row
  if bottom > 0 and info.winrow + info.height - 1 - bottom >= rows then
    row = bottom
  elseif top > 0 and top - info.winrow >= rows then
    row = top - 1 - rows
  else
    return centred(height)
  end
  return {
    row = row,
    col = info.wincol - 1 + info.textoff,
    width = math.max(math.min(60, info.width - info.textoff - 2), 20),
  }
end

-- a markdown float for writing text. :w and <CR> save, q or <Esc> close and keep unsaved
-- text as a draft that opening the same name again resumes, :q! throws it away. on_save
-- only gets non-blank text and runs again on later writes.
-- opts: title, name (buffer name), text (prefill), on_save, lines ({ first, last } to sit by)
function M.open(opts)
  local buf = drafts[opts.name]
  if not (buf and vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].modified) then
    -- a saved or discarded one still holds the name
    if buf and vim.api.nvim_buf_is_valid(buf) then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
    buf = new_buf(opts)
    drafts[opts.name] = buf
  end

  local height = math.min(7, vim.o.lines - 6)
  local win = vim.api.nvim_open_win(
    buf,
    true,
    vim.tbl_extend("force", placement(opts.lines, height), {
      relative = "editor",
      height = height,
      style = "minimal",
      border = vim.o.winborder ~= "" and vim.o.winborder or "rounded",
      title = " " .. opts.title .. " ",
      title_pos = "center",
      -- it opens in insert mode, where enter is just a newline
      footer = " <Esc><CR> to save ",
      footer_pos = "right",
    })
  )
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  -- set after focusing so FileType autocmds (setlocal spell...) apply to this window
  vim.bo[buf].filetype = "markdown"

  vim.cmd("normal! G$")
  vim.cmd.startinsert({ bang = true })
end

return M
