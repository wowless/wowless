describe('errorhandler', function()
  local errorhandlermodule = require('wowless.modules.errorhandler')
  -- The module installs elune's error handler, so put the old one back.
  local function safely(fn)
    local oldhandler = geterrorhandler()
    local success, msg = pcall(fn)
    debug.settaintmode('disabled')
    debug.setstacktaint(nil)
    seterrorhandler(oldhandler)
    assert(success, msg)
  end

  -- A function with its own environment, as sandbox code has.
  local function sandboxed(fn)
    return setfenv(fn, setmetatable({}, { __index = _G }))
  end

  local function mode()
    return { taintmode = debug.gettaintmode(), stacktaint = debug.getstacktaint() }
  end

  local function mkhandler(deps)
    return errorhandlermodule(
      { config = { runtime = {} } },
      {},
      require('wowless.modules.security')({ ErrorHandler = error }),
      { UserData = deps.UserData or function() end },
      { GetObjectType = function() end },
      { QueueWarning = deps.QueueWarning or function() end }
    )
  end

  -- Raises an error from tainted sandbox code, as an addon's would be.
  local function raiseTainted(fn, ...)
    debug.settaintmode('rw')
    debug.setstacktaint('taintytaint')
    securecall(fn, ...)
    debug.settaintmode('disabled')
    debug.setstacktaint(nil)
  end

  describe('host and sandbox', function()
    it('calls the handler in sandbox mode with the erroring taint', function()
      safely(function()
        local seen
        local eh = mkhandler({})
        eh.seterrorhandler(sandboxed(function(msg)
          seen = { msg = msg, mode = mode() }
        end))
        raiseTainted(error, 'original error', 0)
        assert.same({ msg = 'original error', mode = { taintmode = 'rw', stacktaint = 'taintytaint' } }, seen)
      end)
    end)

    it('queues an error from the handler in host mode', function()
      safely(function()
        local seen
        local eh = mkhandler({
          QueueWarning = function(msg)
            seen = { msg = msg, mode = mode() }
          end,
        })
        eh.seterrorhandler(sandboxed(function()
          error('handler error', 0)
        end))
        raiseTainted(error, 'original error', 0)
        assert.same({ msg = 'handler error', mode = { taintmode = 'disabled' } }, seen)
      end)
    end)

    it('looks up the erroring object in host mode', function()
      safely(function()
        local frame = {}
        local lookups = {}
        local received
        local eh = mkhandler({
          UserData = function(obj)
            table.insert(lookups, mode())
            return obj == frame and { name = 'WowlessFrame' } or nil
          end,
        })
        eh.seterrorhandler(sandboxed(function(msg)
          received = msg
        end))
        local chunk = loadstring('local _ = ...; local x; return x + 1', '*:OnFoo')
        raiseTainted(chunk, frame)
        assert.same({ { taintmode = 'disabled' } }, lookups)
        local expected = [[[string "WowlessFrame:OnFoo"]:1: attempt to perform arithmetic on local 'x' (a nil value)]]
        assert.same(expected, received)
      end)
    end)
  end)

  describe('ReportError', function()
    local cases = {
      ['calls the handler with the given taint'] = {
        taint = 'taintytaint',
        expected = { msg = 'load error', mode = { taintmode = 'rw', stacktaint = 'taintytaint' } },
      },
      ['calls the handler securely for no taint'] = {
        taint = nil,
        expected = { msg = 'load error', mode = { taintmode = 'rw' } },
      },
    }
    for name, case in pairs(cases) do
      it(name, function()
        safely(function()
          local seen
          local eh = mkhandler({})
          eh.seterrorhandler(sandboxed(function(msg)
            seen = { msg = msg, mode = mode() }
          end))
          eh.ReportError(case.taint, 'load error')
          assert.same(case.expected, seen)
          assert.same({ taintmode = 'disabled' }, mode())
        end)
      end)
    end

    local queued = {
      ['queues an error from the handler'] = {
        handler = sandboxed(function()
          error('handler error', 0)
        end),
        expected = { 'handler error' },
      },
      ['queues an error for no handler'] = {
        handler = nil,
        expected = { 'attempt to call a nil value' },
      },
    }
    for name, case in pairs(queued) do
      it(name, function()
        safely(function()
          local warnings = {}
          local eh = mkhandler({
            QueueWarning = function(msg)
              table.insert(warnings, msg)
            end,
          })
          eh.seterrorhandler(case.handler)
          eh.ReportError('taintytaint', 'load error')
          assert.same(case.expected, warnings)
        end)
      end)
    end
  end)
end)
