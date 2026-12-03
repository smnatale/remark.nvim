local M = {}

-- file level remarks get lnum 0 so they still open the file
function M.items(comments)
  return vim.tbl_map(function(c)
    return {
      filename = c.path,
      lnum = c.start_line or 0,
      end_lnum = c.end_line,
      text = table.concat(vim.split(vim.trim(c.text), "%s*\n%s*"), " "),
    }
  end, require("remark.exporters.text").sorted(comments))
end

function M.export(review)
  vim.fn.setqflist({}, " ", { title = "remark", items = M.items(review.comments) })
  vim.cmd("copen")
end

-- just the current file's remarks, in the current window's location list
function M.loclist(review)
  local locations = require("remark.locations")
  local path = locations.path(0)
  local display = path and locations.display(path)
  local comments = vim.tbl_filter(function(c)
    return c.path == display
  end, review.comments)
  if #comments == 0 then
    return require("remark.ui").notify("no remarks in this file", vim.log.levels.WARN)
  end
  vim.fn.setloclist(0, {}, " ", { title = "remark", items = M.items(comments) })
  vim.cmd("lopen")
end

return M
