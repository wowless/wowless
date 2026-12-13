local T, securecopy = ...
-- The stack taint of this loadstring'd test file, as securecopy errors name it.
local taint = '\nLua Taint: *** ForceTaint_Strong ***'
local primitives = {
  ['empty string'] = { value = '' },
  ['false'] = { value = false },
  fraction = { value = -12.5 },
  string = { value = 'hello' },
  ['true'] = { value = true },
  zero = { value = 0 },
}
local tests = {
  cycle = function()
    local source = { child = {} }
    source.self = source
    source.child.parent = source
    local copy = securecopy(source)
    return T.match(3, copy, copy, false, copy.self, copy.child.parent, copy == source)
  end,
  ['deep copy'] = function()
    local source = { key = 'value', nested = { value = 42 } }
    local copy = securecopy(source)
    T.assertEquals(false, copy == source)
    T.assertEquals(false, copy.nested == source.nested)
    return T.assertRecursivelyEqual(source, copy)
  end,
  ['depth limit allows flat table'] = function()
    local copy = securecopy({ key = 'value' }, { maxTraversalDepth = 1 })
    return T.match(1, 'value', copy.key)
  end,
  ['depth limit rejects nested table'] = function()
    return T.match(
      2,
      false,
      'securecopy(): attempted to deep copy a table exceeding the maximum traversal depth of 1' .. taint,
      pcall(securecopy, { key = {} }, { maxTraversalDepth = 1 })
    )
  end,
  ['depth zero rejects table'] = function()
    return T.match(
      2,
      false,
      'securecopy(): attempted to deep copy a table exceeding the maximum traversal depth of 0' .. taint,
      pcall(securecopy, {}, { maxTraversalDepth = 0 })
    )
  end,
  ['explicit nil'] = function()
    return T.match(1, nil, securecopy(nil))
  end,
  ['function unwrapped'] = function()
    local f = function() end
    return T.match(1, f, securecopy(f, { wrapUntrustedFunctions = false }))
  end,
  ['function wrapped'] = function()
    local f = function(v)
      return v + 1
    end
    local copy = securecopy(f)
    T.assertEquals(false, copy == f)
    return T.match(1, 3, copy(2))
  end,
  ['no args'] = function()
    return T.match(1, nil, securecopy())
  end,
  ['script object permitted'] = function()
    local frame = T.env.CreateFrame('Frame')
    return T.match(1, frame, securecopy(frame, { permitScriptObjects = true }))
  end,
  ['script object rejected'] = function()
    return T.match(
      2,
      false,
      'securecopy(): cannot securely copy a script object table (operation not permitted by this call)' .. taint,
      pcall(securecopy, T.env.CreateFrame('Frame'))
    )
  end,
  ['separate copies'] = function()
    local source = {}
    return T.match(1, false, securecopy(source) == securecopy(source))
  end,
  ['shared table'] = function()
    local shared = {}
    local copy = securecopy({ first = shared, second = shared })
    return T.match(2, copy.first, false, copy.second, copy.first == shared)
  end,
}
for name, case in pairs(primitives) do
  tests[name] = function()
    return T.match(1, case.value, securecopy(case.value))
  end
end
return tests
