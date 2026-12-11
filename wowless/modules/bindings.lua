return function(vfs)
  -- Default key bindings, command -> keys in file order.
  local keys = {}
  local content = vfs.Read('', 'WTF/DefaultBindings.wtf')
  for line in (content or ''):gmatch('[^\r\n]+') do
    local key, command = line:match('^bind%s+(%S+)%s+(.-)%s*$')
    assert(key, 'malformed DefaultBindings.wtf line: ' .. line)
    keys[command] = keys[command] or {}
    table.insert(keys[command], key)
  end

  local function GetBindingKey(command)
    return unpack(keys[command] or {})
  end

  return {
    bindings = {},
    GetBindingKey = GetBindingKey,
  }
end
