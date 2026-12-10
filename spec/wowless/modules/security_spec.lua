describe('security', function()
  local security = require('wowless.modules.security')({ ErrorHandler = error })
  local function safely(fn)
    local success, msg = pcall(fn)
    debug.settaintmode('disabled')
    debug.setstacktaint(nil)
    assert(success, msg)
  end
  -- A function with its own environment, as sandbox code has.
  local function sandboxed(fn)
    return setfenv(fn, setmetatable({}, { __index = _G }))
  end

  local function mode()
    return { taintmode = debug.gettaintmode(), stacktaint = debug.getstacktaint() }
  end

  describe('CallSandboxAs', function()
    local cases = {
      ['runs tainted'] = {
        taint = 'taintytaint',
        expected = { taintmode = 'rw', stacktaint = 'taintytaint' },
      },
      ['runs secure'] = {
        taint = nil,
        expected = { taintmode = 'rw' },
      },
    }
    for name, case in pairs(cases) do
      it(name, function()
        safely(function()
          local seen
          local results = {
            security.CallSandboxAs(
              case.taint,
              sandboxed(function(...)
                seen = mode()
                return ...
              end),
              1,
              2
            ),
          }
          assert.same({ true, 1, 2 }, results)
          assert.same(case.expected, seen)
          assert.same({ taintmode = 'disabled' }, mode())
        end)
      end)
    end

    it('returns the error and goes back to host mode', function()
      safely(function()
        assert.same({ false, 'moo' }, { security.CallSandboxAs('taintytaint', error, 'moo', 0) })
        assert.same({ taintmode = 'disabled' }, mode())
      end)
    end)

    it('fails if called from the sandbox', function()
      safely(function()
        debug.settaintmode('rw')
        local success, msg = pcall(security.CallSandboxAs, nil, print)
        debug.settaintmode('disabled')
        assert.same(false, success)
        assert.same('wowless bug: host taint mode 3', msg)
      end)
    end)
  end)
end)
