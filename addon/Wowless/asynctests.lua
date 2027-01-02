local _, G = ...

local assertEquals = G.assertEquals

G.asynctests = {
  ['event registration and dispatch order'] = function(done)
    local event = 'CHAT_MSG_SYSTEM'
    local msg = 'event registration and dispatch order'
    local log = {}
    local pending = 0
    local function mkframe(name)
      local f = CreateFrame('Frame')
      pending = pending + 1
      local logged = false
      f:SetScript('OnEvent', function(_, ev, m)
        if not logged and ev == event and m == msg then
          table.insert(log, name)
          logged = true
          pending = pending - 1
          f:UnregisterAllEvents()
          if pending == 0 then
            done(function()
              local t1 = 't32,t2,t24,t4,t30,t6,t18,t8,t28,t10,t22,t12,t26,t14,t20,t16'
              local t2 = 't1,t5,t9,t13,t17,t21,t25,t29,t3,t7,t11,t15,t19,t23,t27,t31'
              local a1 = 'a32,a2,a24,a4,a30,a6,a18,a8,a28,a10,a22,a12,a26,a14,a20,a16'
              local a2 = 'a1,a5,a9,a13,a17,a21,a25,a29,a3,a7,a11,a15,a19,a23,a27,a31'
              assertEquals(table.concat({ t1, t2, a1, a2 }, ','), table.concat(log, ','))
            end)
          end
        end
      end)
      return f
    end
    local before = { _G.GetFramesRegisteredForEvent(event) }
    local t, a = {}, {}
    for i = 1, 32 do
      table.insert(a, mkframe('a' .. i))
      table.insert(t, mkframe('t' .. i))
    end
    for _, f in ipairs(t) do
      f:RegisterEvent(event)
    end
    for _, f in ipairs(a) do
      f:RegisterAllEvents()
    end
    for i = 1, 32, 2 do
      t[i]:UnregisterEvent(event)
      a[i]:UnregisterAllEvents()
    end
    for i = 1, 32, 4 do
      t[i]:RegisterEvent(event)
      a[i]:RegisterAllEvents()
    end
    for i = 3, 32, 4 do
      t[i]:RegisterEvent(event)
      a[i]:RegisterAllEvents()
    end
    assertEquals(0, #log)
    local after = { _G.GetFramesRegisteredForEvent(event) }
    assertEquals(#before + pending, #after)
    SendSystemMessage(msg)
  end,
  ['individual event reg before all'] = function(done)
    local event = 'CHAT_MSG_SYSTEM'
    local msg = 'individual event reg before all'
    local log = {}
    local pending = 0
    local function mkframe(name)
      local f = CreateFrame('Frame')
      pending = pending + 1
      local logged = false
      f:SetScript('OnEvent', function(_, ev, m)
        if not logged and ev == event and m == msg then
          table.insert(log, name)
          logged = true
          pending = pending - 1
          f:UnregisterAllEvents()
          if pending == 0 then
            done(function()
              assertEquals('t1,t2,a1,a2', table.concat(log, ','))
            end)
          end
        end
      end)
      return f
    end
    mkframe('t1'):RegisterEvent(event)
    mkframe('a1'):RegisterAllEvents()
    mkframe('a2'):RegisterAllEvents()
    mkframe('t2'):RegisterEvent(event)
    SendSystemMessage(msg)
  end,
  RequestTimePlayed = function(done)
    local frame = CreateFrame('Frame')
    frame:RegisterEvent('TIME_PLAYED_MSG')
    frame:SetScript('OnEvent', function(_, _, total, level, ...)
      local nextra = select('#', ...)
      done(function()
        assertEquals(0, nextra)
        assertEquals('number', type(total))
        assertEquals('number', type(level))
        assert(total >= level)
      end)
    end)
    RequestTimePlayed()
  end,
  ['C_Timer.NewTimer'] = function(done)
    local t
    local function cb(...)
      local args = { ... }
      done(function()
        assertEquals(1, #args)
        assertEquals(t, args[1]) -- because of eq metamethod
        assertEquals(nil, ({ [t] = true })[args[1]]) -- they're still not the same object
        assertEquals('bar', args[1].foo)
        assertEquals(tostring(t), tostring(args[1]))
      end)
    end
    t = G.retn(1, _G.C_Timer.NewTimer(0, cb))
    t.foo = 'bar'
  end,
  ['C_Timer.NewTicker without iterations repeats until cancelled'] = function(done)
    local count = 0
    local ticker
    ticker = _G.C_Timer.NewTicker(0, function()
      count = count + 1
      if count == 2 then
        ticker:Cancel()
        -- A ticker that kept running would tick again in the next two frames.
        _G.C_Timer.After(0, function()
          _G.C_Timer.After(0, function()
            done(function()
              assertEquals(2, count)
            end)
          end)
        end)
      end
    end)
  end,
  ['C_Timer state not shared'] = function(done)
    local count = 5
    local cb = _G.C_FunctionContainers.CreateCallback(function()
      count = count - 1
      if count == 0 then
        done(function() end)
      end
    end)
    local obj1 = _G.C_Timer.NewTicker(0.05, cb, 3)
    _G.C_Timer.NewTicker(0.08, obj1, 2)
  end,
  ['OnUpdate invocation order'] = function(done)
    if _G.__wowless then -- issue #519
      return done(function() end)
    end
    local log = {}
    local function logit(k)
      return function()
        table.insert(log, k)
      end
    end
    _G.C_Timer.After(0, function()
      local frames = {}
      for i = 1, 4 do
        frames[i] = CreateFrame('Frame')
        frames[i]:SetScript('OnUpdate', logit(i))
      end
      _G.C_Timer.After(0, function()
        frames[2]:SetScript('OnUpdate', nil)
        frames[2]:SetScript('OnUpdate', logit(2))
        _G.C_Timer.After(0, function()
          frames[2]:SetScript('OnUpdate', nil)
          _G.C_Timer.After(0, function()
            frames[2]:SetScript('OnUpdate', logit(2))
            _G.C_Timer.After(0, function()
              done(function()
                assertEquals('4,3,2,1,4,3,2,1,4,3,1,2,4,3,1', table.concat(log, ','))
              end)
            end)
          end)
        end)
      end)
    end)
  end,
  ['securecallfunction error handler throws'] = function(done)
    local before = #G.ActualErrors
    local oldhandler = _G.geterrorhandler()
    _G.seterrorhandler(function()
      error('handler error', 0)
    end)
    _G.securecallfunction(error, 'original error')
    _G.seterrorhandler(oldhandler)
    assertEquals(before, #G.ActualErrors)
    G.ExpectLuaError('handler error')
    _G.C_Timer.After(0, function()
      -- The error arrives the next frame.
      done(function() end)
    end)
  end,
  ['C_ScriptErrors.Add'] = function(done)
    if not _G.C_ScriptErrors then
      done(function() end)
      return
    end
    local msg = 'WowlessScriptErrorsAdd message'
    local stack = 'WowlessScriptErrorsAdd stack'
    local locals = 'WowlessScriptErrorsAdd locals'
    G.check0(_G.C_ScriptErrors.Add(msg, stack, locals))
    G.ExpectLuaError(msg, stack, locals)
    _G.C_Timer.After(0, function()
      -- The error arrives the next frame.
      done(function() end)
    end)
  end,
  ['load errors reach the error handler'] = function(done)
    local root = 'Interface/AddOns/WowlessLoadErrors/'
    local syn = root .. 'syn.lua:3: unexpected symbol near \'<eof>\''
    local synx = root .. 'synx.lua:3: unexpected symbol near \'<eof>\''
    local synonload = '[string "*UnknownFile:25_OnLoad"]:3: unexpected symbol near \'end\''
    local synonevent = '[string "*UnknownFile:43_OnEvent"]:2: unexpected symbol near \'end\''
    local msgs = {}
    local oldhandler = _G.geterrorhandler()
    _G.seterrorhandler(function(msg)
      table.insert(msgs, msg)
    end)
    local loaded = (function(...)
      return { n = select('#', ...), ... }
    end)(_G.C_AddOns.LoadAddOn('WowlessLoadErrors'))
    _G.seterrorhandler(oldhandler)
    -- Syntax errors in files and script handlers are also reported as Lua
    -- errors, the next frame; ones in inline Scripts are not.
    G.ExpectLuaError(syn)
    G.ExpectLuaError(synx)
    G.ExpectLuaError(synonload)
    G.ExpectLuaError(synonevent)
    -- Later objects that use script text that did not compile are warned.
    G.ExpectRuntimeError('Frame WowlessLoadErrorsB: Attempt to reuse function 0 with different environment')
    _G.C_Timer.After(0, function()
      done(function()
        assertEquals(2, loaded.n)
        assertEquals(true, loaded[1])
        assertEquals(nil, loaded[2])
        return {
          handler = function()
            return G.assertRecursivelyEqual({
              root .. 'rt.lua:3: WowlessLoadErrors: runtime error in a TOC file',
              syn,
              root .. 'rtx.lua:3: WowlessLoadErrors: runtime error in a Script file',
              synx,
              -- Lua shortens the long chunk name.
              '[string "' .. root .. 'x.xml:<S..."]:2: WowlessLoadErrors: runtime error in an inline Script',
              '[string "*UnknownFile:10_OnLoad"]:2: WowlessLoadErrors: runtime error in OnLoad',
              -- Syntax errors shorten it less.
              '[string "' .. root .. 'x.xml:<Scripts>"]:3: unexpected symbol near \'<eof>\'',
              synonload,
              -- The client still calls an OnLoad that did not compile.
              'attempt to call a nil value',
              -- Reported once, for the first frame to use the template; the
              -- unused template is never compiled.
              synonevent,
            }, msgs)
          end,
          ran = function()
            return G.assertRecursivelyEqual(
              { 'rt.lua', 'rtx.lua', 'inline', 'OnLoad', 'inline after syntax', 'OnShow', 'last.lua' },
              _G.WowlessLoadErrorsRan
            )
          end,
          scripts = function()
            local onloadsyntax = _G.WowlessLoadErrorsOnLoadSyntax
            assertEquals(nil, onloadsyntax:GetScript('OnLoad'))
            assertEquals('function', type(onloadsyntax:GetScript('OnShow')))
            assertEquals(nil, _G.WowlessLoadErrorsA:GetScript('OnEvent'))
            assertEquals(nil, _G.WowlessLoadErrorsB:GetScript('OnEvent'))
          end,
        }
      end)
    end)
  end,
  ['FrameXML handler runs with the erroring taint'] = function(done)
    if _G.__wowless then -- TODO runtests has no FrameXML
      return done(function() end)
    end
    -- FrameXML's handler records errors in ScriptErrorsFrame.seen: directly
    -- under LUA_WARNING, and from the SCRIPT_ERROR it reports under
    -- SCRIPT_ERROR. Each entry's taint shows the taint it was written with.
    local marker = 'WowlessErrorHandler FrameXML taint'
    local seen = _G.ScriptErrorsFrame.seen
    local function entries()
      local found = {}
      for k in pairs(seen) do
        if type(k) == 'string' and k:sub(1, #marker + 1) == marker .. '\n' then
          table.insert(found, { _G.issecurevariable(seen, k) })
        end
      end
      return found
    end
    local collector = _G.geterrorhandler()
    _G.seterrorhandler(G.OriginalErrorHandler)
    _G.securecallfunction(error, marker, 0)
    _G.seterrorhandler(collector)
    local sync = entries()
    _G.C_Timer.After(1, function()
      local reported = {}
      for _, e in ipairs(G.ActualErrors) do
        if type(e) == 'table' and e[2] == marker then
          table.insert(reported, e)
          -- The stack and locals are FrameXML's own debugstack and
          -- debuglocals output; only the type and text are checked.
          G.ExpectLuaError(marker, e[3], e[4])
        end
      end
      done(function()
        local actual = { sync = sync, later = entries(), reported = #reported }
        if _G.WowlessData.Config.runtime.scripterror then
          -- The handler writes nothing itself; the entry comes from the
          -- SCRIPT_ERROR it reports, delivered securely.
          return G.assertRecursivelyEqual({ sync = {}, later = { { true } }, reported = 1 }, actual)
        else
          -- The handler writes the entry as it runs, with this addon's taint.
          local tainted = { { false, 'Wowless' } }
          return G.assertRecursivelyEqual({ sync = tainted, later = tainted, reported = 0 }, actual)
        end
      end)
    end)
  end,
  ['XML operations report their messages when they finish'] = function(done)
    local function anchor(name, relativeTo)
      return 'WowlessXmlOperations'
        .. name
        .. ': Couldn\'t find relative frame: WowlessXmlOperationsNoSuch'
        .. relativeTo
    end
    local unknown = 'Unknown frame type: WowlessEvenMoreIntrinsicType'
    -- OuterT's OnLoad creates <name>Inner from AnchorT.
    assertEquals(true, (_G.C_AddOns.LoadAddOn('WowlessXmlOperations')))
    CreateFrame('Frame', 'WowlessXmlOperationsA1', nil, 'WowlessXmlOperationsOuterT')
    if _G.WowlessData.Config.runtime.scripterror then
      -- In the order they happened.
      G.ExpectRuntimeError(anchor('X', 'X'))
      G.ExpectRuntimeError(unknown)
      G.ExpectRuntimeError(anchor('Z', 'Outer'))
      G.ExpectRuntimeError(anchor('ZInner', 'T'))
      G.ExpectRuntimeError(anchor('L1', 'T'))
      G.ExpectRuntimeError(unknown)
      G.ExpectRuntimeError(anchor('L3', 'Outer'))
      G.ExpectRuntimeError(anchor('L3Inner', 'T'))
      G.ExpectRuntimeError(anchor('A1', 'Outer'))
      G.ExpectRuntimeError(anchor('A1Inner', 'T'))
    else
      -- Each CreateFrame reports when it returns, so one made in an OnLoad
      -- reports before the CreateFrame that ran the OnLoad, and before the
      -- load. The load reports its XML elements' messages when LoadAddOn
      -- returns.
      G.ExpectRuntimeError(anchor('ZInner', 'T'))
      G.ExpectRuntimeError(anchor('L1', 'T'))
      G.ExpectRuntimeError(unknown)
      G.ExpectRuntimeError(anchor('L3Inner', 'T'))
      G.ExpectRuntimeError(anchor('L3', 'Outer'))
      G.ExpectRuntimeError(anchor('X', 'X'))
      G.ExpectRuntimeError(unknown)
      G.ExpectRuntimeError(anchor('Z', 'Outer'))
      G.ExpectRuntimeError(anchor('A1Inner', 'T'))
      G.ExpectRuntimeError(anchor('A1', 'Outer'))
    end
    _G.C_Timer.After(0, function()
      done(function() end)
    end)
  end,
  ['loader messages are held until LoadAddOn returns'] = function(done)
    local root = 'Interface/AddOns/WowlessErrorQueue/'
    local bad = root .. 'bad.lua:1: unexpected symbol near \'=\''
    local broken = '[string "*UnknownFile:4_OnEvent"]:1: unexpected symbol near \'=\''
    local late = '[string "*UnknownFile:9_OnEvent"]:1: unexpected symbol near \'=\''
    local function reuse(name)
      return 'Frame ' .. name .. ': Attempt to reuse function 0 with different environment'
    end
    -- A C function as OnEvent stores each event's first argument, keeping
    -- its taint.
    local observer = CreateFrame('Frame')
    observer:SetScript('OnEvent', _G.rawset)
    observer:RegisterEvent('ADDON_LOADED')
    local msgs = {}
    local oldhandler = _G.geterrorhandler()
    _G.seterrorhandler(function(msg)
      table.insert(msgs, msg)
    end)
    local loaded = (function(...)
      return { n = select('#', ...), ... }
    end)(_G.C_AddOns.LoadAddOn('WowlessErrorQueue'))
    CreateFrame('Frame', 'WowlessErrorQueueAfter', nil, 'WowlessErrorQueueBroken')
    _G.seterrorhandler(oldhandler)
    if _G.WowlessData.Config.runtime.scripterror then
      -- In the order they happened.
      G.ExpectLuaError(bad)
      G.ExpectLuaError(broken)
      G.ExpectRuntimeError(reuse('WowlessErrorQueueB'))
      G.ExpectRuntimeError(reuse('WowlessErrorQueueE'))
      G.ExpectLuaError(late)
      G.ExpectRuntimeError(reuse('WowlessErrorQueueC'))
      G.ExpectRuntimeError(reuse('WowlessErrorQueueDKid'))
      G.ExpectRuntimeError(reuse('WowlessErrorQueueAfter'))
    else
      -- Messages from Lua calls made during the load go straight to the
      -- queue: CreateFrame in an OnLoad, then in lua.lua, which compiles a
      -- template's script first.
      G.ExpectRuntimeError(reuse('WowlessErrorQueueE'))
      G.ExpectLuaError(late)
      G.ExpectRuntimeError(reuse('WowlessErrorQueueC'))
      G.ExpectRuntimeError(reuse('WowlessErrorQueueDKid'))
      -- The loader holds its own messages until LoadAddOn returns.
      G.ExpectLuaError(bad)
      G.ExpectLuaError(broken)
      G.ExpectRuntimeError(reuse('WowlessErrorQueueB'))
      G.ExpectRuntimeError(reuse('WowlessErrorQueueAfter'))
    end
    _G.C_Timer.After(0, function()
      observer:UnregisterAllEvents()
      done(function()
        assertEquals(2, loaded.n)
        assertEquals(true, loaded[1])
        assertEquals(nil, loaded[2])
        return {
          handler = function()
            return G.assertRecursivelyEqual({ bad, broken, late }, msgs)
          end,
          -- Even a client-generated argument is stored tainted by the code
          -- that set up the observer.
          observer = function()
            if _G.__wowless then -- TODO run handlers with the setter's taint, issue #929
              return
            end
            return G.assertRecursivelyEqual(
              { 'WowlessErrorQueue', false, 'Wowless' },
              { _G.rawget(observer, 'ADDON_LOADED'), _G.issecurevariable(observer, 'ADDON_LOADED') }
            )
          end,
          -- An XML object's source location is its element's line; a
          -- template's kid gets the template's line, even under CreateFrame.
          locations = function()
            if _G.__wowless then -- TODO implement Region:GetSourceLocation
              return
            end
            local locations = {}
            for _, name in ipairs({ 'A', 'B', 'C', 'D', 'DKid', 'E', 'F', 'L', 'After' }) do
              locations[name] = _G['WowlessErrorQueue' .. name]:GetSourceLocation()
            end
            return G.assertRecursivelyEqual({
              A = 'UnknownFile:17',
              B = 'UnknownFile:18',
              C = 'UnknownFile:0',
              D = 'UnknownFile:0',
              DKid = 'UnknownFile:14',
              E = 'UnknownFile:0',
              F = 'UnknownFile:19',
              L = 'UnknownFile:0',
              After = 'UnknownFile:0',
            }, locations)
          end,
        }
      end)
    end)
  end,
  ['broken script handlers report every dispatch'] = function(done)
    local function syntax(line, script)
      return ('[string "*UnknownFile:%d_%s"]:1: unexpected symbol near \'=\''):format(line, script)
    end
    local nilcall = 'attempt to call a nil value'
    local msgs = {}
    local oldhandler = _G.geterrorhandler()
    _G.seterrorhandler(function(msg)
      table.insert(msgs, msg)
    end)
    -- ADDON_LOADED for this load is the event frame's one dispatch.
    _G.C_AddOns.LoadAddOn('WowlessBrokenScripts')
    _G.WowlessBrokenScriptsEvent:UnregisterAllEvents()
    local show = _G.WowlessBrokenScriptsShow
    show:Show()
    show:Hide()
    show:Show()
    show:Hide()
    G.ExpectLuaError(syntax(4, 'OnLoad'))
    G.ExpectLuaError(syntax(10, 'OnEvent'))
    G.ExpectLuaError(syntax(15, 'OnShow'))
    G.ExpectLuaError(syntax(20, 'OnUpdate'))
    local update = _G.WowlessBrokenScriptsUpdate
    _G.C_Timer.After(0, function()
      -- OnUpdate runs after timers, this frame and the next.
      update:Show()
      _G.C_Timer.After(0, function()
        _G.C_Timer.After(0, function()
          update:Hide()
          _G.seterrorhandler(oldhandler)
          done(function()
            return G.assertRecursivelyEqual({
              syntax(4, 'OnLoad'),
              -- The client still calls a handler that did not compile.
              nilcall,
              syntax(10, 'OnEvent'),
              syntax(15, 'OnShow'),
              syntax(20, 'OnUpdate'),
              nilcall, -- OnEvent
              nilcall, -- OnShow
              nilcall, -- OnShow
              nilcall, -- OnUpdate
              nilcall, -- OnUpdate
            }, msgs)
          end)
        end)
      end)
    end)
  end,
  ['SuppressLocalTableRef does nothing in an insecure addon'] = function(done)
    local loaded = _G.C_AddOns.LoadAddOn('WowlessSuppressLocalTable')
    G.ExpectRuntimeError('WowlessSuppressLocalTableScopedGlobal: Has bad mixin: WowlessSuppressLocalTableGlobal')
    _G.C_Timer.After(0, function()
      done(function()
        local name = 'WowlessSuppressLocalTable'
        local args = _G.WowlessSuppressLocalTableArgs
        local env = args.toc[2]
        local plain = _G.WowlessSuppressLocalTablePlain
        local scoped = _G.WowlessSuppressLocalTableScoped
        local scoped2 = _G.WowlessSuppressLocalTableScoped2
        return {
          envtype = function()
            assertEquals('table', type(env))
          end,
          includedscriptargs = function()
            G.check2(name, env, unpack(args.includedscript, 1, args.includedscript.n))
          end,
          inlineargs = function()
            G.check0(unpack(args.inline, 1, args.inline.n))
          end,
          loaded = function()
            assertEquals(true, loaded)
          end,
          plainenv = function()
            assertEquals(_G, _G.getfenv(plain:GetScript('OnEvent')))
          end,
          scopedenv = function()
            assertEquals(env, _G.getfenv(scoped:GetScript('OnEvent')))
          end,
          scopedenv2 = function()
            assertEquals(env, _G.getfenv(scoped2:GetScript('OnEvent')))
          end,
          scopedframe = function()
            assertEquals(scoped, env.WowlessSuppressLocalTableScoped)
          end,
          scopedfunction = function()
            G.check1(name, scoped:GetScript('OnShow')())
          end,
          scopedglobalmixin = function()
            assertEquals(nil, _G.WowlessSuppressLocalTableScopedGlobal.cow)
          end,
          scopedinlineargs = function()
            G.check0(unpack(args.scopedinline, 1, args.scopedinline.n))
          end,
          scopedlocalmixin = function()
            assertEquals('local', _G.WowlessSuppressLocalTableScopedLocal.cow)
          end,
          scopedscriptargs = function()
            G.check2(name, env, unpack(args.scopedscript, 1, args.scopedscript.n))
          end,
          scopedscriptenv = function()
            G.check1(_G, unpack(args.scopedscriptenv, 1, args.scopedscriptenv.n))
          end,
          scopedwrite = function()
            scoped:GetScript('OnEvent')(scoped)
            assertEquals(true, env.WowlessSuppressLocalTableWritten)
            assertEquals(nil, _G.WowlessSuppressLocalTableWritten)
          end,
          scriptargs = function()
            G.check2(name, env, unpack(args.script, 1, args.script.n))
          end,
          tocargs = function()
            G.check2(name, env, unpack(args.toc, 1, args.toc.n))
          end,
        }
      end)
    end)
  end,
  MaskedTexture = function(done)
    local function key(name)
      return 'WowlessMaskedTexture' .. name
    end
    local function expect(name, childKey)
      local fmt = 'Texture %sMask: Can\'t find child texture to be masked %s'
      G.ExpectRuntimeError(fmt:format(key(name), childKey))
    end
    -- The client hasn't found any target we've tried.
    local function expectTarget(name, target)
      local fmt = 'Texture %sMask: Can\'t find texture to be masked %s'
      G.ExpectRuntimeError(fmt:format(key(name), target))
    end
    local loaded = _G.C_AddOns.LoadAddOn('WowlessMaskedTexture')
    -- A MaskTexture can't be a template, but it can inherit a Texture one.
    G.ExpectRuntimeError('Unrecognized XML: MaskTexture')
    G.ExpectRuntimeError('Unrecognized XML attribute: name')
    G.ExpectRuntimeError('Unrecognized XML attribute: virtual')
    expect('CaseMismatch', 'foo')
    expect('ChildFrame', 'Kid.Foo')
    expect('Empty', '')
    expect('FirstMissing', 'Nonsense')
    expect('FontString', 'Str')
    expect('Frame', '$parent')
    expect('LaterLayer', 'Later')
    expectTarget('TargetEmpty', '')
    expectTarget('TargetFrame', 'WowlessMaskedTextureTargetFrame')
    expectTarget('TargetKey', 'Foo')
    expectTarget('TargetKeyPath', '$parent.Foo')
    expectTarget('TargetLowerCase', 'wowlessmaskedtexturetargetlowercasefoo')
    expectTarget('TargetName', 'WowlessMaskedTextureTargetNameFoo')
    expectTarget('TargetOtherFrame', 'WowlessMaskedTextureOtherFoo')
    expectTarget('TargetParent', '$parent')
    expectTarget('TargetParentName', '$parentFoo')
    expectTarget('TargetWithChildKey', '$parentFoo')
    expect('TopParent', '$parent.$parent.Up')
    -- The textures that have the named frame's mask.
    local function masked(name)
      local f = _G[key(name)]
      local mask = _G[key(name) .. 'Mask']
      local parent = f:GetParent()
      local textures = {
        Bar = f.Bar,
        Foo = f.Foo,
        KidFoo = f.Kid and f.Kid.Foo,
        Later = f.Later,
        OtherFoo = _G.WowlessMaskedTextureOther.Foo,
        Up = parent and parent.Up,
      }
      local t = {}
      for k, v in pairs(textures) do
        for i = 1, v:GetNumMaskTextures() do
          if v:GetMaskTexture(i) == mask then
            table.insert(t, k)
          end
        end
      end
      table.sort(t)
      return table.concat(t, ',')
    end
    local expected = {
      CaseMismatch = '',
      ChildFrame = '',
      Empty = '',
      FirstMissing = '',
      FontString = '',
      Found = 'Foo',
      Frame = '',
      LastMissing = 'Foo',
      LaterLayer = '',
      Mask = '',
      MiddleMissing = 'Bar',
      NoChildKey = '',
      OtherFrame = 'OtherFoo',
      Parent = 'Up',
      TargetEmpty = '',
      TargetFrame = '',
      TargetKey = '',
      TargetKeyPath = '',
      TargetLowerCase = '',
      TargetName = '',
      TargetOtherFrame = '',
      TargetParent = '',
      TargetParentName = '',
      TargetWithChildKey = '',
      TopParent = '',
      Twice = 'Foo',
    }
    done(function()
      local tests = {
        loaded = function()
          assertEquals(true, loaded)
        end,
        ['mask template'] = function()
          assertEquals(nil, _G.C_XMLUtil.GetTemplateInfo('WowlessMaskedTextureMaskTemplate'))
        end,
        ['mask template in CreateMaskTexture'] = function()
          local f = CreateFrame('Frame')
          local msg = 'Frame:CreateMaskTexture(): Couldn\'t find inherited node "WowlessMaskedTextureMaskTemplate"'
          G.check2(
            false,
            msg .. '\nLua Taint: Wowless',
            pcall(f.CreateMaskTexture, f, nil, nil, 'WowlessMaskedTextureMaskTemplate')
          )
        end,
        ['texture template'] = function()
          G.check2(7, 9, _G.WowlessMaskedTextureInherits.Mask:GetSize())
        end,
        ['texture template in CreateMaskTexture'] = function()
          local mask = CreateFrame('Frame'):CreateMaskTexture(nil, nil, 'WowlessMaskedTextureTextureTemplate')
          assertEquals('MaskTexture', mask:GetObjectType())
          G.check2(7, 9, mask:GetSize())
        end,
      }
      for name, want in pairs(expected) do
        tests[name] = function()
          assertEquals(want, masked(name))
        end
      end
      return tests
    end)
  end,
  ['MaskedTexture on a full texture'] = function(done)
    local function masks(f)
      return function()
        local t = f.Foo
        G.check1(3, t:GetNumMaskTextures())
        G.check3(f.Mask1, f.Mask2, f.Mask3, t:GetMaskTexture(1), t:GetMaskTexture(2), (t:GetMaskTexture(3)))
      end
    end
    local function summarize(...)
      local ok, v = ...
      return ok and 'ok' or v
    end
    local load = summarize(pcall(_G.C_AddOns.LoadAddOn, 'WowlessFullMaskedTexture'))
    local function createFull(name)
      return summarize(pcall(CreateFrame, 'Frame', name, nil, 'WowlessFullMaskedTextureTemplate'))
    end
    local f = CreateFrame('Frame')
    local create = {
      createFull('WowlessFullMaskedTextureCreated'),
      summarize(pcall(CreateFrame, 'Frame')),
      summarize(pcall(f.CreateTexture, f, 'WowlessFullMaskedTextureCreated1')),
      summarize(pcall(f.CreateTexture, f)),
    }
    local named = CreateFrame('Frame', 'WowlessFullMaskedTextureNamed')
    local createNamed = {
      createFull(),
      summarize(pcall(named.CreateTexture, named)),
    }
    local scene = CreateFrame('ModelScene')
    local createActor = {
      createFull(),
      summarize(pcall(scene.CreateActor, scene)),
      summarize(pcall(f.CreateTexture, f)),
    }
    local full = 'Texture already has the maximum number of mask textures (3)\nLua Taint: '
    done(function()
      return {
        ['CreateFrame calls'] = function()
          local err = 'Frame:CreateTexture(): ' .. full .. 'WowlessFullMaskedTexture'
          return G.assertRecursivelyEqual({ 'ok', 'ok', err, 'ok' }, create)
        end,
        ['CreateFrame then CreateActor'] = function()
          return G.assertRecursivelyEqual({ 'ok', full .. 'WowlessFullMaskedTexture', 'ok' }, createActor)
        end,
        ['CreateFrame then named CreateTexture'] = function()
          local err = 'WowlessFullMaskedTextureNamed:CreateTexture(): ' .. full .. 'WowlessFullMaskedTexture'
          return G.assertRecursivelyEqual({ 'ok', err }, createNamed)
        end,
        ['CreateTexture texture'] = function()
          assertEquals('Texture', _G.WowlessFullMaskedTextureCreated1:GetObjectType())
        end,
        ['CreateFrame masks'] = masks(_G.WowlessFullMaskedTextureCreated),
        ['LoadAddOn after element'] = function()
          assertEquals('Frame', _G.WowlessFullMaskedTextureAfter:GetObjectType())
        end,
        ['LoadAddOn after file'] = function()
          assertEquals(true, _G.WowlessFullMaskedTextureAfterFile)
        end,
        ['LoadAddOn error'] = function()
          assertEquals('LoadAddOn(): ' .. full .. 'WowlessFullMaskedTexture', load)
        end,
        ['LoadAddOn masks'] = masks(_G.WowlessFullMaskedTexture),
        ['startup after element'] = function()
          assertEquals('Frame', _G.WowlessFullMaskedTextureStartupAfter:GetObjectType())
        end,
        ['startup calls'] = function()
          local calls = {}
          for i, call in ipairs(_G.WowlessFullMaskedTextureStartupCalls) do
            calls[i] = summarize(unpack(call))
          end
          local err = 'Frame:CreateTexture(): ' .. full .. 'WowlessFullMaskedTextureStartup'
          return G.assertRecursivelyEqual({ err, 'ok' }, calls)
        end,
        ['startup masks'] = masks(_G.WowlessFullMaskedTextureStartup),
      }
    end)
  end,
  ['Mixin source local'] = function(done)
    if not _G.WowlessData.Xml.Mixin then
      done(function() end)
      return
    end
    local loaded = _G.C_AddOns.LoadAddOn('WowlessSuppressLocalTableMixin')
    G.ExpectRuntimeError('WowlessSuppressLocalTableMixinA: Has bad mixin: WowlessSuppressLocalTableMixinGlobal')
    _G.C_Timer.After(0, function()
      done(function()
        local frame = _G.WowlessSuppressLocalTableMixinA
        return {
          globalmixin = function()
            assertEquals(nil, frame.cow)
          end,
          loaded = function()
            assertEquals(true, loaded)
          end,
          localmixin = function()
            assertEquals('local', _G.WowlessSuppressLocalTableMixinB.cow)
          end,
          onload = function()
            assertEquals(true, frame.loaded)
          end,
        }
      end)
    end)
  end,
  ['XML partitions'] = function(done)
    if not _G.WowlessData.Xml.Mixin then
      done(function() end)
      return
    end
    -- Tainted code can't use the forbidden partition.
    local suffix = ' a table that cannot be accessed while tainted (execution tainted by \'WowlessPartitions\')'
    G.ExpectRuntimeError(
      'WowlessPartitionsForbidden: Lua error occurred while processing mixin \'Forbidden\':'
        .. ' attempted to perform indexed assignment on'
        .. suffix
    )
    local badkey = '%s: Cannot assign to parent key \'%s\' (parent object table is inaccessible from this context)'
    G.ExpectRuntimeError(badkey:format('WowlessPartitionsForbiddenChild', 'ForbiddenChild'))
    G.ExpectRuntimeError(badkey:format('WowlessPartitionsOuter', 'Outer'))
    -- Nor can it use a mixin from the secure environment.
    local secure = {
      { 'Private', 'TargetFrameAuraButtonPrivateMixin' },
      { 'Shared', 'CallbackRegistryMixin' },
      { 'Global', 'WowlessPartitionsGlobalMixin' },
    }
    for _, scope in ipairs({ 'Scoped', '' }) do
      for _, case in ipairs(secure) do
        G.ExpectRuntimeError(('WowlessPartitions%sSecure%s: Has bad mixin: %s'):format(scope, case[1], case[2]))
      end
    end
    for _, kind in ipairs({ 'Function', 'Method', 'Missing', 'Text' }) do
      G.ExpectRuntimeError(
        ('WowlessPartitionsForbiddenScript%s: Cannot assign script handler for \'onload\''):format(kind)
          .. ' (execution tainted by WowlessPartitions)'
      )
    end
    local loaded = _G.C_AddOns.LoadAddOn('WowlessPartitions')
    -- A signed template puts its button's Icon on the forbidden side, where our
    -- own template's mask can't find it.
    local button
    local template = 'TargetFrameAuraButtonTemplate'
    if _G.C_XMLUtil.GetTemplateInfo(template) then
      button = CreateFrame('AuraButton', nil, nil, template .. ',WowlessPartitionsMaskTemplate')
      G.ExpectRuntimeError('Texture WowlessPartitionsMask: Can\'t find child texture to be masked Icon')
    end
    _G.C_Timer.After(0, function()
      done(function()
        local forbidden = _G.WowlessPartitionsForbidden
        local parent = _G.WowlessPartitionsParent
        return {
          canaccesstable = function()
            if _G.__wowless then -- TODO implement canaccesstable
              return
            end
            local canaccesstable = _G.canaccesstable
            return {
              frame = function()
                G.check1(true, canaccesstable(forbidden))
              end,
              framemetatable = function()
                G.check1(true, canaccesstable(getmetatable(forbidden)))
              end,
              noarguments = function()
                G.check1(false, canaccesstable())
              end,
              number = function()
                G.check1(false, canaccesstable(42))
              end,
              owntable = function()
                G.check1(true, canaccesstable({}))
              end,
              string = function()
                G.check1(false, canaccesstable('moo'))
              end,
            }
          end,
          forbiddenchild = function()
            assertEquals(nil, parent.ForbiddenChild)
          end,
          forbiddenmixin = function()
            assertEquals(nil, forbidden.cow)
          end,
          forbiddenmixinmethod = function()
            assertEquals(nil, forbidden.GetCow)
          end,
          forbiddenscript = function()
            local tests = {}
            for _, kind in ipairs({ 'Function', 'Method', 'Missing', 'Text' }) do
              local frame = _G['WowlessPartitionsForbiddenScript' .. kind]
              tests[kind] = function()
                return {
                  getscript = function()
                    G.check1(nil, frame:GetScript('OnLoad'))
                  end,
                  loaded = function()
                    assertEquals(nil, frame.loaded)
                  end,
                }
              end
            end
            return tests
          end,
          forbiddentable = function()
            if _G.__wowless then -- TODO reject tainted access to forbidden tables
              return
            end
            local ops = 'Interface/AddOns/WowlessPartitions/ops.lua'
            local caller = 'the calling function (expected \'WowlessPartitions\')'
            local iterate = 'attempted to iterate' .. suffix
            local expected = {
              canaccesstable = { true, false },
              chainget = { false, ops .. ':7: attempted to index' .. suffix },
              chainset = { false, ops .. ':10: attempted to perform indexed assignment on' .. suffix },
              concat = { false, 'attempted to get length of' .. suffix },
              equal = { true, true, false },
              freeze = { false, ops .. ':19: attempted to freeze a table not owned by ' .. caller },
              get = { false, ops .. ':22: attempted to index' .. suffix },
              getmetatable = { true, 'Forbidden' },
              getmissing = { false, ops .. ':28: attempted to index' .. suffix },
              insert = { false, 'attempted to get length of' .. suffix },
              ipairs = { true, 'function' },
              ipairsnext = { false, 'attempted to index' .. suffix },
              isfrozen = { true, false },
              length = { false, ops .. ':44: attempted to get length of' .. suffix },
              metaget = { false, 'attempted to index' .. suffix },
              metaindex = { true, nil },
              metalength = { true, 0 },
              metaset = { true },
              metatostring = { false, 'attempted to index' .. suffix },
              next = { false, iterate },
              pairs = { true, 'function' },
              pairsnext = { false, iterate },
              rawequal = { true, true },
              rawget = { false, 'attempted to index' .. suffix },
              rawset = { false, 'attempted to perform indexed assignment on' .. suffix },
              remove = { false, 'attempted to get length of' .. suffix },
              securecopy = { false, 'securecopy(): ' .. iterate .. '\nLua Taint: WowlessPartitions' },
              set = { false, ops .. ':87: attempted to perform indexed assignment on' .. suffix },
              setmetatable = { false, ops .. ':90: cannot change a protected metatable' },
              setnew = { false, ops .. ':93: attempted to perform indexed assignment on' .. suffix },
              sort = { false, 'attempted to get length of' .. suffix },
              tostring = { true, 'string' },
              type = { true, 'table' },
              unpack = { false, 'attempted to get length of' .. suffix },
              wipe = { false, iterate },
            }
            forbidden:CaptureInbound()
            local t = _G.WowlessPartitionsInbound
            local tests = {}
            for name, op in pairs(_G.WowlessPartitionsTableOps) do
              tests[name] = function()
                return G.assertRecursivelyEqual(expected[name], { pcall(op, t) })
              end
            end
            return tests
          end,
          inboundget = function()
            if not _G.__wowless then -- TODO reject tainted access to forbidden tables
              local err = 'Interface/AddOns/WowlessPartitions/lua.lua:12: attempted to index' .. suffix
              G.check2(false, err, pcall(forbidden.GetInboundCow, forbidden))
            end
          end,
          inboundset = function()
            if not _G.__wowless then -- TODO reject tainted access to forbidden tables
              local err = 'Interface/AddOns/WowlessPartitions/lua.lua:15: attempted to perform indexed assignment on'
                .. suffix
              G.check2(false, err, pcall(forbidden.SetInboundCow, forbidden))
            end
          end,
          loaded = function()
            assertEquals(true, loaded)
          end,
          nestedinner = function()
            assertEquals(_G.WowlessPartitionsInner, _G.WowlessPartitionsOuter.Inner)
          end,
          nestedouter = function()
            assertEquals(nil, _G.WowlessPartitionsNested.Outer)
          end,
          publicchild = function()
            assertEquals(_G.WowlessPartitionsPublicChild, parent.PublicChild)
          end,
          publicmixin = function()
            assertEquals('public', _G.WowlessPartitionsPublic.cow)
          end,
          publicscript = function()
            local tests = {}
            for _, kind in ipairs({ 'Function', 'Method', 'Text' }) do
              local frame = _G['WowlessPartitionsPublicScript' .. kind]
              tests[kind] = function()
                assertEquals(frame, frame.loaded)
              end
            end
            return tests
          end,
          relativekey = function()
            G.check5('TOP', parent, 'BOTTOM', 0, 0, _G.WowlessPartitionsSibling:GetPoint())
          end,
          -- The client ignores useForbiddenObjectTable in unsigned addons.
          scopeddefaultchild = function()
            assertEquals(_G.WowlessPartitionsScopedDefaultChild, _G.WowlessPartitionsScoped.DefaultChild)
          end,
          scopedkeyvalue = function()
            assertEquals('neigh', _G.WowlessPartitionsScoped.horse)
          end,
          scopedmethod = function()
            assertEquals(_G.WowlessPartitionsScoped, _G.WowlessPartitionsScoped.loaded)
          end,
          scopedmixin = function()
            assertEquals('public', _G.WowlessPartitionsScoped.cow)
          end,
          scopedpublicchild = function()
            assertEquals(_G.WowlessPartitionsScopedPublicChild, _G.WowlessPartitionsScoped.PublicChild)
          end,
          securemixin = function()
            local tests = {}
            for _, scope in ipairs({ 'Scoped', '' }) do
              for _, case in ipairs(secure) do
                local name = scope .. 'Secure' .. case[1]
                tests[name] = function()
                  local keys = {}
                  for k in pairs(_G['WowlessPartitions' .. name]) do
                    if k ~= 0 then
                      table.insert(keys, tostring(k))
                    end
                  end
                  table.sort(keys)
                  assertEquals('', table.concat(keys, ','))
                end
              end
            end
            return tests
          end,
          settablesecurity = function()
            if _G.__wowless then -- TODO implement settablesecurity
              return
            end
            -- Tainted calls do nothing, not even check their arguments.
            local option = _G.Enum.TableSecurityOption.DisallowTaintedAccess
            local settablesecurity = _G.settablesecurity
            return {
              badoption = function()
                G.check0(settablesecurity({}, 99))
              end,
              keepsaccess = function()
                local t = setmetatable({ cow = 'moo' }, { __index = { pig = 'oink' } })
                G.check0(settablesecurity(t, option))
                t.horse = 'neigh'
                G.check4(true, 'moo', 'neigh', 'oink', _G.canaccesstable(t), t.cow, t.horse, t.pig)
              end,
              noarguments = function()
                G.check0(settablesecurity())
              end,
              nooption = function()
                G.check0(settablesecurity({}))
              end,
              nottable = function()
                G.check0(settablesecurity(42, option))
              end,
            }
          end,
          signedkey = function()
            -- The anchor goes through SuperTrackedFrame's Icon and back up to
            -- SuperTrackedFrame's parent. Where Icon is on the forbidden side,
            -- we can't find it, and the anchor stops at SuperTrackedFrame.
            local signed = _G.SuperTrackedFrame
            local texture = _G.WowlessPartitionsSignedKey
            if signed and not signed.Icon and not _G.__wowless then -- issue #976
              return {
                getpoint = function()
                  local call = 'WowlessPartitionsSignedKey:GetPoint()'
                  local err = call
                    .. ': Action[FrameMeasurement] failed because[Can\'t measure restricted regions]: attempted from: '
                    .. call
                    .. '.\nLua Taint: Wowless'
                  G.check2(false, err, pcall(texture.GetPoint, texture))
                end,
                parent = function()
                  G.check1(false, texture:GetParent():IsAnchoringRestricted())
                end,
                region = function()
                  G.check1(true, texture:IsAnchoringRestricted())
                end,
                sibling = function()
                  G.check1(false, _G.WowlessPartitionsSignedParent:IsAnchoringRestricted())
                end,
              }
            else
              local relativeTo = not signed and _G.WowlessPartitionsSigned
                or signed.Icon and signed:GetParent()
                or signed
              G.check5('TOP', relativeTo, 'TOP', 0, 0, texture:GetPoint())
            end
          end,
          signedparent = function()
            local signed = _G.SuperTrackedFrame
            local relativeTo = signed and signed:GetParent() or _G.WowlessPartitionsSigned
            G.check5('TOP', relativeTo, 'TOP', 0, 0, _G.WowlessPartitionsSignedParent:GetPoint())
          end,
          signedscope = function()
            if button then
              return {
                forbidden = function()
                  assertEquals('Texture', button:GetIcon():GetObjectType())
                end,
                mask = function()
                  G.check1(0, button:GetIcon():GetNumMaskTextures())
                end,
                public = function()
                  assertEquals(nil, button.Icon)
                end,
              }
            end
          end,
        }
      end)
    end)
  end,
  ['heartbeat clears region dirty bits'] = function(done)
    local f = CreateFrame('Frame')
    f:SetSize(100, 100)
    f:SetPoint('CENTER')
    assert(f:GetRect())
    assertEquals(true, f:IsRectValid())
    f:SetWidth(200)
    assertEquals(false, f:IsRectValid())
    _G.C_Timer.After(0, function()
      done(function()
        assertEquals(true, f:IsRectValid())
      end)
    end)
  end,
  ['heartbeat does not clear dirty bits on hidden frame'] = function(done)
    local f = CreateFrame('Frame')
    f:SetSize(100, 100)
    f:SetPoint('CENTER')
    assert(f:GetRect())
    assertEquals(true, f:IsRectValid())
    f:Hide()
    f:SetWidth(200)
    assertEquals(false, f:IsRectValid())
    _G.C_Timer.After(0, function()
      done(function()
        assertEquals(false, f:IsRectValid())
      end)
    end)
  end,
  ['heartbeat does not clear dirty bits on shown but invisible frame'] = function(done)
    local p = CreateFrame('Frame')
    p:SetSize(100, 100)
    p:SetPoint('CENTER')
    local f = CreateFrame('Frame', nil, p)
    f:SetAllPoints()
    assert(f:GetRect())
    assertEquals(true, f:IsRectValid())
    assertEquals(true, f:IsVisible())
    p:Hide()
    assertEquals(true, f:IsShown())
    assertEquals(false, f:IsVisible())
    f:SetWidth(200)
    assertEquals(false, f:IsRectValid())
    _G.C_Timer.After(0, function()
      done(function()
        assertEquals(true, f:IsShown())
        assertEquals(false, f:IsVisible())
        assertEquals(false, f:IsRectValid())
      end)
    end)
  end,
  -- wowless/modules/warningqueue.lua caps real LUA_WARNING delivery at
  -- 100 per frame (client-verified). WowlessData.ContainmentWarnings is
  -- the full ordered list of warnings tools/gentest.lua's generated
  -- WowlessBatchN LoadOnDemand addons are built to produce (see
  -- warningBatchItems/batchSlice there) -- load them one at a time, a
  -- real frame apart (each LoadAddOn call is chained from inside the
  -- previous batch's C_Timer.After(0, ...) callback, not fired
  -- alongside it, so each batch's queued warnings get their own drain
  -- before the next batch loads), so every batch stays under the cap
  -- regardless of how large the full list is.
  ['queued warnings, batched'] = function(done)
    local items = _G.WowlessData.ContainmentWarnings
    local batchSize = _G.WowlessData.WarningBatchSize
    local numBatches = math.ceil(#items / batchSize)
    local function loadBatch(i)
      if i > numBatches then
        done(function() end)
        return
      end
      for j = (i - 1) * batchSize + 1, math.min(i * batchSize, #items) do
        G.ExpectRuntimeError(items[j])
      end
      local loaded = _G.C_AddOns.LoadAddOn('WowlessBatch' .. i)
      assertEquals(true, loaded)
      _G.C_Timer.After(0, function()
        loadBatch(i + 1)
      end)
    end
    loadBatch(1)
  end,
  ['heartbeat clears dirty bits on invisible frame anchored to by visible frame'] = function(done)
    local p = CreateFrame('Frame')
    p:SetSize(100, 100)
    p:SetPoint('CENTER')
    p:Hide()
    local f = CreateFrame('Frame')
    f:SetSize(50, 50)
    f:SetPoint('CENTER', p)
    assert(p:GetRect())
    assertEquals(true, p:IsRectValid())
    assert(f:GetRect())
    assertEquals(true, f:IsRectValid())
    assertEquals(false, p:IsVisible())
    assertEquals(true, f:IsVisible())
    p:SetWidth(200)
    assertEquals(false, p:IsRectValid())
    _G.C_Timer.After(0, function()
      done(function()
        assertEquals(false, p:IsVisible())
        assertEquals(true, p:IsRectValid())
      end)
    end)
  end,
}
