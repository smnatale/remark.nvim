# remark.nvim

Leave comments on code while you review it, then hand them all to your AI assistant or GitHub in one go.

<img width="800" height="665" alt="Screen Recording 2026-11-28 at 11 25 31" src="https://github.com/user-attachments/assets/54fc9edd-ddc5-47f4-89f5-7186acaaaf27" />

## Features

- **Review your way** - works with any diff plugin or plain buffers, no git needed
- **Line, range and file comments** - from normal mode, visual mode or `:RemarkComment!`
- **Comments follow your edits** - line numbers stay right as the code changes, and files are never modified
- **One command to export** - `:RemarkDone` copies everything, w/ code snippets, ready to paste into Claude Code, Codex, OpenCode etc
- **GitHub reviews** - `:RemarkExport github` turns your comments into a pending review on the PR

## Requirements

- Neovim >= 0.12
- Optional: [GitHub CLI](https://cli.github.com) for `:RemarkExport github`

## Installation

```lua
-- vim.pack
vim.pack.add({ "https://github.com/smnatale/remark.nvim" })

-- lazy.nvim
{ "smnatale/remark.nvim", opts = {} }
```

`setup()` is optional.

## Quick start

```vim
:RemarkComment        " comment on the current line
:'<,'>RemarkComment   " comment on the selected lines
:RemarkComment!       " comment on the whole file
:RemarkDone           " copy the review to the clipboard
```

Paste it wherever you like:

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
````

Suggested mappings:

```lua
vim.keymap.set({ "n", "x" }, "<leader>rc", "<cmd>RemarkComment<cr>")
vim.keymap.set("n", "<leader>rf", "<cmd>RemarkComment!<cr>")
vim.keymap.set("n", "<leader>rd", "<cmd>RemarkDone<cr>")
```

## Workflows

**Reviewing AI-written code**

1. Open the changes in your diff plugin and jump to the source line
2. `:RemarkComment` on anything you want changed
3. `:RemarkDone` to copy the review
4. Paste it into Claude Code, Codex, OpenCode etc and let it fix things
5. Your comments stick around, so check the fixes against them

**Reviewing a PR**

1. `gh pr checkout 123`
2. `:RemarkComment` as usual
3. `:RemarkExport github` to copy a `gh` command
4. Run it in your terminal, and your comments land on the PR as a pending review (or set `github = { mode = "run" }` to skip the copy-paste)
5. Check it on GitHub and submit

## Commands

| Command | |
| --- | --- |
| `:[range]RemarkComment[!]` | Comment on the line, range or selection. `!` for the whole file |
| `:RemarkComments` | Pick a comment and jump to it |
| `:RemarkEdit` / `:RemarkDelete` | Edit or delete the comment under the cursor, or pick one |
| `:RemarkDone` | Copy the review to the clipboard |
| `:RemarkView` | Open the review in a scratch buffer |
| `:RemarkExport [name]` | Export w/ `clipboard`, `buffer`, `github` or your own |
| `:RemarkStart` / `:RemarkClear` | Start fresh or clear all comments, both ask first |

Comments stick around after exporting, so you can keep going and export again.

## GitHub

Comments on changed lines go inline and file comments become file level comments. Anything GitHub won't take inline goes in the review body, so nothing gets lost. See `:h remark-github`.

## Options

```lua
require("remark").setup({
  open = "vsplit", -- where :RemarkView opens: "vsplit", "split", "tab", "current"
  snippets = true, -- include the commented code
  signs = true,
  sign_text = "▎",
  github = {
    mode = "copy", -- "run" creates the pending review w/o copy-pasting
    open = false, -- w/ "run", open the PR in the browser to submit the review
  },
})
```

Want to send reviews somewhere else? Add your own exporter, see `:h remark-exporters`.

## Roadmap

- **GitLab** - I don't use it myself, but happy to build it if there's enough demand. Give the [exporter request](https://github.com/smnatale/remark.nvim/issues/1) a 👍

## Recommended

remark.nvim doesn't do diffs itself. Use a diff plugin to find what changed, then comment in the actual file (the working tree side of a split diff, or jump to the source line):

> [!WARNING]
> You can't comment in the diff view itself (zdiff's multi-buffer, diffview's old side, fugitive blobs etc). Those lines don't map to real file lines, so remark refuses and asks you to jump to the source line first.

- [zdiff.nvim](https://github.com/martindur/zdiff.nvim) - every changed file in one buffer, like Zed's multi-buffer diff. `<CR>` jumps to the source line to comment on
- [codediff.nvim](https://github.com/esmuellert/codediff.nvim) - VSCode style side by side diffs
- [diffview.nvim](https://github.com/sindrets/diffview.nvim) - cycle through diffs for any git rev
- [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim) - jump between hunks (`:Gitsigns nav_hunk next`) and preview them right in the file, so you can comment as you go
- [GitHub CLI](https://cli.github.com) - `gh pr checkout 123` to grab a PR, and needed for `:RemarkExport github`
