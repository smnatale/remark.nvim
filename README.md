# remark.nvim

Leave comments on code while you review it, then compile them into one document to paste into Claude Code, ChatGPT, Cursor or whatever you use.

It doesn't care how you review. Use diffview.nvim, zdiff.nvim, plain buffers, anything. No git, no external services, no dependencies.

## Install

Requires Neovim >= 0.10.

```lua
-- vim.pack
vim.pack.add({ "https://github.com/smnatale/remark.nvim" })

-- lazy.nvim
{ "smnatale/remark.nvim", opts = {} }
```

`setup()` is optional, see [config](#config).

## Usage

```vim
:RemarkStart          " start a review (optional, commenting starts one)
:RemarkComment        " comment on the current line
:'<,'>RemarkComment   " comment on the selected lines
:RemarkComment!       " comment on the whole file
:RemarkDone           " copy all comments to the clipboard
```

Then paste into your AI assistant. You get something like this:

````text
Review Comments
===============

File: lua/cart.lua
Lines: 4-6

```lua
for _, item in ipairs(items) do
  total = total + item.price
end
```

Comment:
Should we account for items that don't have a price?

---

File: lua/api.lua

File-level comment:
I think we should reconsider the structure of this module.
````

Want to check it first? `:RemarkView` opens the same thing in a scratch buffer.

Comments aren't cleared after `:RemarkDone`, so you can keep going and export again. Use `:RemarkClear` when you're done with them. Line numbers follow your edits, and source files are never touched.

| Command | |
| --- | --- |
| `:RemarkStart` | Start a new review, asks before throwing away existing comments |
| `:RemarkClear` | Clear all comments, asks first |
| `:[range]RemarkComment[!]` | Comment on the line, range or selection. `!` for the whole file |
| `:RemarkComments` | Pick a comment and jump to it |
| `:RemarkEdit` | Edit the comment under the cursor, or pick one |
| `:RemarkDelete` | Delete the comment under the cursor, or pick one |
| `:RemarkDone` | Copy the review to the clipboard |
| `:RemarkView` | Open the review in a scratch buffer |
| `:RemarkExport [name]` | Export w/ the named exporter |

Mappings I use:

```lua
vim.keymap.set({ "n", "x" }, "<leader>rc", "<cmd>RemarkComment<cr>")
vim.keymap.set("n", "<leader>rf", "<cmd>RemarkComment!<cr>")
vim.keymap.set("n", "<leader>rd", "<cmd>RemarkDone<cr>")
vim.keymap.set("n", "<leader>rv", "<cmd>RemarkView<cr>")
```

## Config

Defaults:

```lua
require("remark").setup({
  open = "vsplit", -- where :RemarkView opens: "vsplit", "split", "tab", "current"
  snippets = true, -- include the commented code
  signs = true,
  sign_text = "▎",
})
```

## GitHub

Reviewing a PR? Check out its branch, leave your comments as usual, then:

```vim
:RemarkExport github
```

This copies a `gh` command to your clipboard. Run it and your comments land on the PR as a **pending review**, so nothing is posted until you check it on GitHub and hit submit.

- Comments on changed lines go inline, ranges included
- File comments (`:RemarkComment!`) become file level comments
- Anything GitHub won't take inline (lines outside the diff, files the PR doesn't touch) goes in the review body so nothing gets lost
- You get a warning if your local branch or files don't match the PR, since line numbers come from your local copy

Needs the [GitHub CLI](https://cli.github.com) and a PR open for the current branch.

## Exporters

`clipboard` (what `:RemarkDone` uses), `buffer` (what `:RemarkView` uses) and `github` are built in. You can add your own, it gets the whole review:

```lua
require("remark").register_exporter("file", function(review)
  -- review = { id, created_at, comments = { { path, start_line, end_line, text, code }, ... } }
  local lines = require("remark.exporters.text").format(review.comments, { snippets = true })
  vim.fn.writefile(lines, "review.md")
end)
```

Then `:RemarkExport file`. See `:h remark-exporters` for the details.

## Development

```sh
make test
make lint
```
