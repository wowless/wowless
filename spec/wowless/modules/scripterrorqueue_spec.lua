describe('scripterrorqueue', function()
  local scripterrorqueuemodule = require('wowless.modules.scripterrorqueue')
  local datalua = {
    globals = {
      Enum = {
        ScriptErrorType = { Xml = 0, Lua = 1, Toc = 2, Runtime = 3 },
      },
    },
  }
  local function mkqueue()
    local sent = {}
    local queue = scripterrorqueuemodule(datalua, {
      SendEvent = function(event, ...)
        table.insert(sent, { event = event, args = { ... } })
      end,
    })
    return queue, sent
  end

  it('delivers Lua and Runtime errors in queue order with empty stack and locals', function()
    local queue, sent = mkqueue()
    queue.QueueRuntimeError('a')
    queue.QueueLuaError('b')
    queue.QueueRuntimeError('c')
    queue.DrainScriptErrors()
    assert.same({
      { event = 'SCRIPT_ERROR', args = { 3, 'a', '', '' } },
      { event = 'SCRIPT_ERROR', args = { 1, 'b', '', '' } },
      { event = 'SCRIPT_ERROR', args = { 3, 'c', '', '' } },
    }, sent)
  end)

  it('drops everything past the 200th error queued in one frame', function()
    local queue, sent = mkqueue()
    for i = 1, 250 do
      queue.QueueRuntimeError(tostring(i))
    end
    queue.DrainScriptErrors()
    assert.same({ n = 200, first = '1', last = '200' }, {
      n = #sent,
      first = sent[1].args[2],
      last = sent[200].args[2],
    })
  end)

  it('does not carry dropped errors over to the next frame', function()
    local queue, sent = mkqueue()
    for i = 1, 250 do
      queue.QueueRuntimeError(tostring(i))
    end
    queue.DrainScriptErrors()
    queue.DrainScriptErrors()
    assert.equals(200, #sent)
  end)
end)
