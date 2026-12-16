return function(log, security, uiobjecttypes)
  -- Each slot of obj.scripts[bindingType] is { fn = handler, taint = taint },
  -- where taint is that of the code that set the handler: a dispatch calls fn
  -- with it, whoever dispatches. -- issue #929
  -- The client binds script text that does not compile as a slot with no fn:
  -- GetScript reports nil, but every dispatch calls it.

  local function GetScript(obj, name, bindingType)
    local slot = obj.scripts[bindingType or 1][string.lower(name)]
    return slot and slot.fn
  end

  local function HasScript(obj, script)
    return uiobjecttypes.HasScript(obj.type, script:lower())
  end

  -- The hooked handler runs with its caller's taint, the hook with the taint
  -- of the code that hooked it.
  local function HookScript(obj, name, script, bindingType)
    local btype = bindingType or 1
    local lname = string.lower(name)
    local scripts = obj.scripts[btype]
    local slot = scripts[lname]
    if not slot and btype ~= 1 then
      log(1, 'cannot hook nonexistent intrinsic precall/postcall')
      return false
    end
    local fn = security.WrapHook(slot ~= nil, slot and slot.fn, script, _G.THETAINT)
    if slot then
      scripts[lname] = { fn = fn, taint = slot.taint }
    else
      scripts[lname] = { fn = fn, taint = _G.THETAINT }
    end
    return true
  end

  local function RunScript(obj, name, ...)
    if obj.scripts then
      local lname = string.lower(name)
      for i = 0, 2 do
        local slot = obj.scripts[i][lname]
        if slot then
          security.CallSandboxTainted(slot.taint, slot.fn, obj.luarep, ...)
        end
      end
    end
  end

  local function SetScriptWithBindingType(obj, name, bindingType, slot)
    local fn = slot and slot.fn
    assert(fn == nil or getfenv(fn) ~= _G, 'wowless bug: scripts must run in the sandbox')
    obj.scripts[bindingType][string.lower(name)] = slot
  end

  local function SetScript(obj, name, script)
    if not HasScript(obj, name) then
      error(('object type %s does not support script type %s'):format(obj.type, name))
    end
    return SetScriptWithBindingType(obj, name, 1, script and { fn = script, taint = _G.THETAINT })
  end

  return {
    GetScript = GetScript,
    HasScript = HasScript,
    HookScript = HookScript,
    RunScript = RunScript,
    SetScript = SetScript,
    SetScriptWithBindingType = SetScriptWithBindingType,
  }
end
