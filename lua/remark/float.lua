local M = {}

-- a centred markdown float for writing text. :w and <CR> save, q closes and asks before
-- throwing away unsaved text. on_save only gets non-blank text and runs again on later
-- writes. opts: title, name (buffer name), text (prefill), on_save
function M.open(opts)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].buftype = "acwrite"
  vim.bo[buf].bufhidden = "wipe"
  pcall(vim.api.nvim_buf_set_name, buf, opts.name)
  if opts.text then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(opts.text, "\n", { plain = true }))
  end
  vim.bo[buf].modified = false

  local width = math.min(60, vim.o.columns - 4)
  local height = math.min(7, vim.o.lines - 6)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = height,
    style = "minimal",
    border = vim.o.winborder ~= "" and vim.o.winborder or "rounded",
    title = " " .. opts.title .. " (enter to save) ",
    title_pos = "center",
  })
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  -- set after focusing so FileType autocmds (setlocal spell...) apply to this window
  vim.bo[buf].filetype = "markdown"

  vim.api.nvim_create_autocmd("BufWriteCmd", {
    buffer = buf,
    callback = function()
      local text = vim.trim(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
      if text == "" then
        return vim.notify("remark: nothing to save, it's empty", vim.log.levels.WARN)
      end
      opts.on_save(text)
      vim.bo[buf].modified = false
    end,
  })

  vim.keymap.set("n", "<CR>", "<cmd>wq<cr>", { buffer = buf, desc = "save and close" })
  vim.keymap.set("n", "q", function()
    if vim.bo[buf].modified then
      if vim.fn.confirm("Discard unsaved text?", "&Discard\n&Keep editing", 2) ~= 1 then
        return
      end
    end
    vim.cmd("q!")
  end, { buffer = buf, desc = "close" })

  vim.cmd("normal! G$")
  vim.cmd.startinsert({ bang = true })
end

return M
