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
  vim.cmd("botright copen")
end

return M
