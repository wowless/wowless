local T, debugstack, loadstring = ...

-- Each case compiles a chunk under a chosen chunkname, so the rendering of
-- that chunkname in debugstack() is tested independently of where wowless
-- itself loads files from.

-- Returns the top stack frame as rendered from inside a function defined in
-- a chunk named chunkname, called (not tail called) as a named local.
local function named(chunkname, args)
  local src = table.concat({
    'local debugstack = ...',
    'local function probe()',
    '  local s = debugstack(' .. (args or '1, 1, 0') .. ')',
    '  return s',
    'end',
    'local s = probe()',
    'return s',
  }, '\n')
  local s = loadstring(src, chunkname)(debugstack)
  return s
end

local function check(expected, chunkname)
  T.assertEquals(expected, named(chunkname))
end

return {
  ['at file path'] = function()
    check('[Interface/AddOns/Foo/Bar.lua]:3: in function \'probe\'\n...', '@Interface/AddOns/Foo/Bar.lua')
  end,
  ['at file path with backslashes'] = function()
    check('[Interface\\AddOns\\Foo\\Bar.lua]:3: in function \'probe\'\n...', '@Interface\\AddOns\\Foo\\Bar.lua')
  end,
  ['at file path longer than short_src'] = function()
    local path = 'Interface/AddOns/' .. string.rep('Long', 15) .. '/Bar.lua'
    check('[' .. path .. ']:3: in function \'probe\'\n...', '@' .. path)
  end,
  ['equals source'] = function()
    check('[=Custom]:3: in function \'probe\'\n...', '=Custom')
  end,
  ['string source'] = function()
    check('[Custom]:3: in function \'probe\'\n...', 'Custom')
  end,
  ['frame after elision'] = function()
    local s = named('@Interface/AddOns/Foo/Bar.lua', '1, 1, 1')
    local prefix = '[Interface/AddOns/Foo/Bar.lua]:3: in function \'probe\'\n...'
    T.assertEquals(prefix, s:sub(1, #prefix))
    -- No newline after the elision marker; then exactly one more frame (the
    -- bottom of the stack), ending in a newline.
    T.assertEquals(#s, s:find('\n', #prefix + 1, true), s:sub(#prefix + 1))
  end,
  ['very long chunkname'] = function()
    -- The client renders @ chunknames of at least 16M characters in full;
    -- 64K keeps the test cheap.
    local path = string.rep('x', 65536)
    local s = loadstring('local s = (...)(1, 1, 0) return s', '@' .. path)(debugstack)
    T.assertEquals('[' .. path .. ']:1: in main chunk\n...', s)
  end,
  ['main chunk'] = function()
    local s = loadstring('local s = (...)(1, 1, 0) return s', '@Interface/AddOns/Foo/Main.lua')(debugstack)
    T.assertEquals('[Interface/AddOns/Foo/Main.lua]:1: in main chunk\n...', s)
  end,
  ['anonymous function called from C'] = function()
    local src = 'local debugstack = ... return function() local s = debugstack(1, 2, 0) return s end'
    local fn = loadstring(src, '@Interface/AddOns/Foo/C.lua')(debugstack)
    local _, s = T.env.pcall(fn)
    T.assertEquals(
      '[Interface/AddOns/Foo/C.lua]:1: in function <Interface/AddOns/Foo/C.lua:1>\n[C]: in function \'pcall\'\n...',
      s
    )
  end,
  ['known chunknames'] = function()
    if T.wowless then -- TODO make wowless chunknames match the client, issue #925
      return
    end
    local function framesource(s)
      return s:match('^%[(.-)%]:')
    end
    local tests = {
      addon = function()
        -- Level 2 is the pcall in the Wowless addon's framework.lua that
        -- runs each test; level 3 is the framework.lua function calling it.
        local s = debugstack(3, 1, 0)
        T.assertEquals(('Interface/AddOns/%s/framework.lua'):format(T.addonName), framesource(s), s)
      end,
    }
    if not (T.wowless and T.wowless.lite) then
      tests.framexml = function()
        local s
        T.env.CreateAndInitFromMixin({
          Init = function()
            s = debugstack(2, 1, 0)
          end,
        })
        T.assertEquals('Interface/AddOns/Blizzard_SharedXMLBase/Mixin.lua', framesource(s), s)
      end
    end
    return tests
  end,
}
