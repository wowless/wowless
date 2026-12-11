describe('imports', function()
  local importsmodule = require('wowless.modules.imports')
  local nomodule = 'Invalid import: No module with that name exists'
  local nonmodule = 'Invalid import: Can\'t perform a relative import from a non-module'
  local root = 'Interface/AddOns/A'
  local secureenv = {}

  local function new()
    local addons = { a = { deps = {}, name = 'A', optionaldeps = {} } }
    return importsmodule({ addons = addons }, { secureenv = secureenv })
  end

  -- Returns the result of importing name from a chunk named chunkname running in env.
  local function import(imports, chunkname, env, name)
    -- Stands in for the C stub, so the caller is the third frame up from Import.
    local function stub(n)
      return (imports.Import(n))
    end
    local caller = assert(loadstring('local stub, name = ...; return (stub(name))', chunkname))
    setfenv(caller, env)
    return { pcall(caller, stub, name) }
  end

  describe('StartFile', function()
    local cases = {
      nested = { vpath = root .. '/Sub/Dir/M.lua', expected = { 'sub.dir.m' } },
      outside = { vpath = 'Interface/AddOns/B/m.lua', expected = {} },
      prefix_sibling = { vpath = 'Interface/AddOns/AB/m.lua', expected = {} },
      top = { vpath = root .. '/M.LUA', expected = { 'm' } },
    }
    for name, case in pairs(cases) do
      it(name, function()
        assert.same(case.expected, { new().StartFile('A', root, case.vpath) })
      end)
    end
  end)

  describe('environment registries', function()
    local cases = {
      both_from_global = {
        env = _G,
        expected = { true, 'g' },
        loads = { { secure = false, value = 'g' }, { secure = true, value = 's' } },
      },
      both_from_secure = {
        env = secureenv,
        expected = { true, 's' },
        loads = { { secure = false, value = 'g' }, { secure = true, value = 's' } },
      },
      global_from_global = { env = _G, expected = { true, 'g' }, loads = { { secure = false, value = 'g' } } },
      global_from_secure = {
        env = secureenv,
        expected = { false, 'test:1: ' .. nomodule },
        loads = { { secure = false, value = 'g' } },
      },
      latest_run = {
        env = _G,
        expected = { true, 'second' },
        loads = { { secure = false, value = 'first' }, { secure = false, value = 'second' } },
      },
      secure_from_global = {
        env = _G,
        expected = { false, 'test:1: ' .. nomodule },
        loads = { { secure = true, value = 's' } },
      },
      secure_from_secure = { env = secureenv, expected = { true, 's' }, loads = { { secure = true, value = 's' } } },
    }
    for name, case in pairs(cases) do
      it(name, function()
        local imports = new()
        for _, load in ipairs(case.loads) do
          imports.FinishFile('A', imports.StartFile('A', root, root .. '/m.lua'), load.secure, load.value)
        end
        assert.same(case.expected, import(imports, '=test', case.env, 'A.m'))
      end)
    end
  end)

  describe('callers', function()
    -- A/m.lua has started loading and A/v.lua has completed with value 'v'.
    local cases = {
      exact = { chunkname = '@' .. root .. '/m.lua', expected = { true, 'v' } },
      lowercase = {
        chunkname = '@' .. root:lower() .. '/m.lua',
        expected = { false, 'interface/addons/a/m.lua:1: ' .. nonmodule },
      },
      no_at = {
        chunkname = root .. '/m.lua',
        expected = { false, '[string "Interface/AddOns/A/m.lua"]:1: ' .. nonmodule },
      },
      unloaded = { chunkname = '@' .. root .. '/u.lua', expected = { false, root .. '/u.lua:1: ' .. nonmodule } },
    }
    for name, case in pairs(cases) do
      it(name, function()
        local imports = new()
        imports.StartFile('A', root, root .. '/m.lua')
        imports.FinishFile('A', imports.StartFile('A', root, root .. '/v.lua'), false, 'v')
        assert.same(case.expected, import(imports, case.chunkname, _G, '.v'))
      end)
    end
  end)

  it('does not make a started file importable', function()
    local imports = new()
    imports.StartFile('A', root, root .. '/m.lua')
    assert.same({ false, root .. '/m.lua:1: ' .. nomodule }, import(imports, '@' .. root .. '/m.lua', _G, '.m'))
  end)
end)
