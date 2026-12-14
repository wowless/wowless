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

  -- Declared bindings in declaration order: { name, category, runonup, fn },
  -- fn absent when the binding has no body.
  local bindings = {}
  local declared = {}

  -- The client keeps the first declaration of a binding name, there or by an
  -- earlier addon, header included, and never compiles a later one's body.
  local function HasBinding(name)
    return declared[name] == true
  end

  -- Declares a binding from a Bindings.xml element; fn is absent if it has
  -- no body or the body did not compile. The client lists a header as its own
  -- binding, before the one that names it. It compiles a CLICK binding's body
  -- but never runs it, so that binding keeps no fn.
  local function AddBinding(b)
    assert(not declared[b.name], 'wowless bug: binding declared twice')
    declared[b.name] = true
    local fn = b.fn
    if b.name:match('^CLICK ') then
      fn = nil
    end
    if b.header then
      table.insert(bindings, { category = b.category, name = 'HEADER_' .. b.header })
    end
    table.insert(bindings, {
      category = b.category,
      fn = fn,
      name = b.name,
      runonup = b.runonup,
    })
  end

  local function GetBinding(index)
    local b = bindings[index]
    return b.name, b.category, GetBindingKey(b.name)
  end

  local function GetNumBindings()
    return #bindings
  end

  return {
    AddBinding = AddBinding,
    bindings = bindings,
    GetBinding = GetBinding,
    GetBindingKey = GetBindingKey,
    GetNumBindings = GetNumBindings,
    HasBinding = HasBinding,
  }
end
