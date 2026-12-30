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

  describe('CallSandboxWithArgTaint', function()
    local function tainted(taint)
      return debug.setvaluetaint({}, taint)
    end
    local cases = {
      ['last tainted argument wins over given taint'] = {
        args = { 'first', 'last' },
        expected = 'last',
        taint = 'given',
      },
      ['no arguments, given taint'] = {
        args = {},
        expected = 'given',
        taint = 'given',
      },
      ['no arguments, secure'] = {
        args = {},
        expected = nil,
        taint = nil,
      },
      ['secure arguments, given taint'] = {
        args = { false, false },
        expected = 'given',
        taint = 'given',
      },
    }
    for name, case in pairs(cases) do
      it(name, function()
        safely(function()
          local args = {}
          for i, taint in ipairs(case.args) do
            args[i] = tainted(taint or nil)
          end
          local fn = sandboxed(function()
            return debug.getstacktaint()
          end)
          local results = { security.CallSandboxWithArgTaint(case.taint, fn, unpack(args)) }
          assert.same({ true, case.expected }, results)
          assert.same({ taintmode = 'disabled' }, mode())
        end)
      end)
    end

    it('passes on more arguments than fit in LUAI_MAXCSTACK', function()
      safely(function()
        local args = {}
        for i = 1, 7900 do
          args[i] = i
        end
        local fn = sandboxed(function(...)
          return select('#', ...), (select(7900, ...))
        end)
        assert.same({ true, 7900, 7900 }, { security.CallSandboxWithArgTaint(nil, fn, unpack(args)) })
      end)
    end)

    it('passes arguments and results through', function()
      safely(function()
        local arg = tainted('arg')
        local results = {
          security.CallSandboxWithArgTaint(
            nil,
            sandboxed(function(...)
              return ...
            end),
            arg,
            1
          ),
        }
        assert.same(true, results[1])
        assert.equals(arg, results[2])
        assert.same(1, results[3])
      end)
    end)
  end)
end)
