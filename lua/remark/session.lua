local M = {}

local current = nil

local function new_id()
  return string.format("%s-%04x", os.date("%Y%m%d-%H%M%S"), math.random(0, 0xffff))
end

function M.start()
  current = {
    id = new_id(),
    created_at = os.time(),
    comments = {},
    next_id = 1,
  }
  return current
end

function M.clear()
  current = nil
end

function M.current()
  return current
end

-- starts a session if there isn't one
-- second return is true when a new one was started
function M.ensure()
  if current then
    return current, false
  end
  return M.start(), true
end

function M.add(fields)
  local s = M.ensure()
  local comment = {
    id = s.next_id,
    path = fields.path,
    start_line = fields.start_line,
    end_line = fields.end_line or fields.start_line,
    text = fields.text,
    created_at = os.time(),
  }
  s.next_id = s.next_id + 1
  table.insert(s.comments, comment)
  return comment
end

function M.get(id)
  if not current then
    return nil
  end
  for _, c in ipairs(current.comments) do
    if c.id == id then
      return c
    end
  end
end

function M.update(id, text)
  local c = M.get(id)
  if c then
    c.text = text
  end
  return c
end

function M.remove(id)
  if not current then
    return nil
  end
  for i, c in ipairs(current.comments) do
    if c.id == id then
      return table.remove(current.comments, i)
    end
  end
end

function M.all()
  return current and current.comments or {}
end

return M
