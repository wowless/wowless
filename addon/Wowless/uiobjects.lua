local addonName, G = ...
G.testsuite.uiobjects = function()
  local assertEquals = G.assertEquals
  local check0 = G.check0
  local check1 = G.check1
  local check2 = G.check2
  local check3 = G.check3
  local check4 = G.check4
  local check5 = G.check5
  local check6 = G.check6
  local match = G.match
  local retn = G.retn
  return {
    Animation = function()
      return {
        target = function()
          local f = CreateFrame('Frame')
          local a = f:CreateAnimationGroup():CreateAnimation()
          check1(f, a:GetTarget())
          assertEquals(false, pcall(a.SetTarget, a))
          assertEquals(false, pcall(a.SetTarget, a, nil))
        end,
      }
    end,

    AnimationGroup = function()
      return {
        ['animation order'] = function()
          -- Animations cannot be unparented (confirmed against a real
          -- client: Animation:SetParent(nil) errors), so nil is not a way
          -- to exercise swap-remove reordering here. Reparenting to a
          -- different frame's animation group and back works though, and
          -- demonstrates the same reordering: b moves to the end of g's
          -- list on return, having been swapped out and appended.
          local g = CreateFrame('Frame'):CreateAnimationGroup()
          local a = g:CreateAnimation()
          local b = g:CreateAnimation()
          local c = g:CreateAnimation()
          check3(a, b, c, g:GetAnimations())
          local err = 'Animation:SetParent(): Cannot set a \'nil\' parent'
          check2(false, err, pcall(b.SetParent, b, nil))
          check3(a, b, c, g:GetAnimations())
          local h = CreateFrame('Frame'):CreateAnimationGroup()
          b:SetParent(h)
          check2(a, c, g:GetAnimations())
          check1(b, h:GetAnimations())
          b:SetParent(g)
          check3(a, c, b, g:GetAnimations())
          check0(h:GetAnimations())
        end,
      }
    end,

    EditBox = function()
      return {
        fontobject = function()
          if _G.__wowless then
            return
          end
          local eb = CreateFrame('EditBox')
          eb:Hide()
          local fo = assert(retn(1, eb:GetFontObject()))
          local eb2 = CreateFrame('EditBox')
          eb2:Hide()
          local fo2 = assert(retn(1, eb2:GetFontObject()))
          assert(fo ~= fo2)
          check1('Font', fo:GetObjectType())
          check1(nil, fo:GetFontObject())
          check3(nil, 0, '', fo:GetFont())
          check1(fo, eb:GetFontObject())
          check0(eb:SetFontObject(fo2))
          check1(fo, eb:GetFontObject())
          assert(not pcall(eb.SetFontObject, eb, nil))
        end,
      }
    end,

    Font = function()
      return {
        loop0 = function()
          local font = CreateFont('WowlessFontObjectLoop0Test')
          local err = 'WowlessFontObjectLoop0Test:SetFontObject(): Can\'t create a font object loop'
          check2(false, err, pcall(font.SetFontObject, font, font))
        end,
        loop1 = function()
          local font1 = CreateFont('WowlessFontObjectLoop1Test1')
          local font2 = CreateFont('WowlessFontObjectLoop1Test2')
          check0(font2:SetFontObject(font1))
          local err = 'WowlessFontObjectLoop1Test1:SetFontObject(): Can\'t create a font object loop'
          check2(false, err, pcall(font1.SetFontObject, font1, font2))
        end,
        name = function()
          local name = 'WowlessFontObjectNameTest'
          local font1 = retn(1, CreateFont(name))
          assertEquals(font1, _G[name])
          check1(name, font1:GetName())
          check1(font1, CreateFont(name))
          _G[name] = nil
          check1(name, font1:GetName())
          check1(font1, CreateFont(name))
        end,
        noname = function()
          local usage = 'Usage: CreateFont("name")'
          check2(false, usage, pcall(CreateFont))
          check2(false, usage, pcall(CreateFont, nil))
        end,
        numbername = function()
          local n = 1759244889
          local s = tostring(n)
          local font = retn(1, CreateFont(n))
          assertEquals(nil, _G[n])
          assertEquals(font, _G[s])
          check1(s, font:GetName())
          assertEquals(font, retn(1, CreateFont(s)))
        end,
        setfontobjectbyname = function()
          local font1 = CreateFont('WowlessSetFontObjectByNameTest1')
          local font2 = CreateFont('WowlessSetFontObjectByNameTest2')
          check0(font2:SetFontObject(font1:GetName()))
          check1(font1, font2:GetFontObject())
        end,
        vfs = function()
          if _G.__wowless then -- TODO support
            return
          end
          local font = CreateFont('WowlessFontObjectVfsTest')
          local fontname = ('Interface\\AddOns\\%s\\framework.lua'):format(addonName)
          check1(nil, font:GetFontObject())
          check3(nil, 0, '', font:GetFont())
          check0(font:SetFont(fontname, 12, ''))
          check1(nil, font:GetFontObject())
          check3(fontname, 12, '', font:GetFont())
        end,
      }
    end,

    Frame = function()
      return {
        ExecuteAttribute = function()
          local f = CreateFrame('Frame')
          local t = {}
          f:SetAttribute('echo', function(...)
            return select('#', ...), ...
          end)
          f:SetAttribute('error', function()
            error('ExecuteAttribute error', 0)
          end)
          f:SetAttribute('nothing', function() end)
          f:SetAttribute('string', 'value')
          return {
            args = function()
              return match(6, true, 4, 'a', nil, t, nil, f:ExecuteAttribute('echo', 'a', nil, t, nil))
            end,
            error = function()
              return match(2, false, 'ExecuteAttribute error', pcall(f.ExecuteAttribute, f, 'error'))
            end,
            missing = function()
              return match(1, false, f:ExecuteAttribute('missing'))
            end,
            noargs = function()
              return match(2, true, 0, f:ExecuteAttribute('echo'))
            end,
            nothing = function()
              return match(1, true, f:ExecuteAttribute('nothing'))
            end,
            string = function()
              return match(1, false, f:ExecuteAttribute('string'))
            end,
            taint = function()
              -- The function runs with its last argument's taint, even though
              -- GetTime reads none, or with the setter's if there are none.
              -- Each role is played by code with our taint and by code with
              -- loadstring's. Ours is created first: loadstring taints the
              -- function that calls it.
              local ours = {
                execute = function(frame, ...)
                  return frame:ExecuteAttribute('time', ...)
                end,
                new = function()
                  return {}
                end,
                set = function(frame, value)
                  frame:SetAttribute('time', value)
                end,
              }
              local theirs = assert(loadstring([[
                return {
                  execute = function(frame, ...)
                    return frame:ExecuteAttribute('time', ...)
                  end,
                  new = function()
                    return {}
                  end,
                  set = function(frame, value)
                    frame:SetAttribute('time', value)
                  end,
                }
              ]]))()
              local sides = { loadstring = theirs, ours = ours }
              local taints = {
                loadstring = '*** ForceTaint_Strong ***',
                ours = addonName,
              }
              local arglists = {
                {},
                { 'loadstring' },
                { 'loadstring', 'ours' },
                { 'ours' },
                { 'ours', 'loadstring' },
              }
              local tests = {}
              for sk, setter in pairs(sides) do
                tests['new by ' .. sk] = function()
                  return match(2, false, taints[sk], _G.issecurevalue(setter.new()))
                end
                for ek, executor in pairs(sides) do
                  for _, arglist in ipairs(arglists) do
                    local key = ('set by %s, executed by %s, args (%s)'):format(sk, ek, table.concat(arglist, ', '))
                    tests[key] = function()
                      local frame = CreateFrame('Frame')
                      setter.set(frame, _G.GetTime)
                      local args = {}
                      for i, ak in ipairs(arglist) do
                        args[i] = sides[ak].new()
                      end
                      local _, time = executor.execute(frame, unpack(args))
                      return match(2, false, taints[arglist[#arglist] or sk], _G.issecurevalue(time))
                    end
                  end
                end
              end
              return tests
            end,
          }
        end,
        ['attribute taint'] = function()
          -- Three taints tell apart whose an attribute carries: name and value
          -- have WowlessData's, SetAttribute's caller has loadstring's, and
          -- OnAttributeChanged's handler and GetAttribute's caller have ours.
          local issecurevalue = _G.issecurevalue
          local name, value = _G.WowlessData.Build.version, _G.WowlessData.Build
          local f = CreateFrame('Frame')
          local handlerName, handlerValue
          f:SetScript('OnAttributeChanged', function(_, n, v)
            handlerName = { issecurevalue(n) }
            handlerValue = { issecurevalue(v) }
          end)
          local set = assert(loadstring([[
            local fresh = { issecurevalue({}) }
            local f, name, value = ...
            f:SetAttribute(name, value)
            return fresh, { issecurevalue(name) }, { issecurevalue(value) }
          ]]))
          local callerFresh, callerName, callerValue = set(f, name, value)
          return {
            callerFresh = function()
              check2(false, '*** ForceTaint_Strong ***', unpack(callerFresh))
            end,
            callerName = function()
              check2(false, 'WowlessData', unpack(callerName))
            end,
            callerValue = function()
              check2(false, 'WowlessData', unpack(callerValue))
            end,
            getAttribute = function()
              check2(false, addonName, issecurevalue(f:GetAttribute(name)))
            end,
            handlerName = function()
              check2(false, addonName, unpack(handlerName))
            end,
            handlerValue = function()
              check2(false, addonName, unpack(handlerValue))
            end,
          }
        end,
        ['attributes'] = function()
          local attrs = {
            a = 'va',
            aa = 'vaa',
            aaa = 'vaaa',
            b = false,
          }
          local f = CreateFrame('Frame')
          for k, v in pairs(attrs) do
            local t, n
            check0(f:SetScript('OnAttributeChanged', function(...)
              t, n = { ... }, select('#', ...)
            end))
            check0(f:SetAttribute(k, v))
            assertEquals(3, n)
            check3(f, k, v, unpack(t, 1, 3))
            check0(f:SetScript('OnAttributeChanged', nil))
          end
          local err = 'Arguments: ("name")\nLua Taint: ' .. addonName
          local function happy(v, ...)
            local t, n = { ... }, select('#', ...)
            return function()
              return match(1, v, f:GetAttribute(unpack(t, 1, n)))
            end
          end
          local function errcase(...)
            local t, n = { ... }, select('#', ...)
            return function()
              return match(2, false, err, pcall(f.GetAttribute, f, unpack(t, 1, n)))
            end
          end
          return {
            a = happy('va', 'a'),
            aa = happy('vaa', 'aa'),
            aaa = happy('vaaa', 'aaa'),
            allnil = errcase(nil, nil, nil),
            b = happy(false, 'b'),
            bx = happy(false, '', 'b', nil),
            extranil = happy('va', 'a', nil),
            justnil = errcase(nil),
            justpost = errcase(nil, nil, 'a'),
            justpre = happy('va', 'a', nil, nil),
            noarg = errcase(),
            preaa = happy('vaa', 'a', 'a', nil),
            prepostaaa = happy('vaaa', 'a', 'a', 'a'),
            postaa = happy('vaa', nil, 'a', 'a'),
            threearg = happy('va', nil, 'a', nil),
            twoargoutofthree = errcase(nil, 'a'),
          }
        end,
        ['creation with frame in name position'] = function()
          local f = CreateFrame('Frame')
          local g = CreateFrame('Frame', f)
          assert(g:GetName() == nil)
          assert(g:GetParent() == nil)
        end,
        ['creation with number name'] = function()
          assertEquals(nil, _G['999'])
          local f = retn(1, CreateFrame('Frame', 999))
          check1('999', f:GetName())
          assertEquals(f, _G['999'])
        end,
        ['does not overflow the stack when OnShow/OnHide call themselves'] = function()
          local f = retn(1, CreateFrame('Frame'))
          check0(f:SetScript('OnShow', function(self)
            self:Show()
          end))
          check0(f:SetScript('OnHide', function(self)
            self:Hide()
          end))
          check0(f:Hide())
          check0(f:Show())
        end,
        ['gets a new script handler when hooked'] = function()
          local f = retn(1, CreateFrame('frame'))
          check0(f:SetScript('OnShow', function() end))
          local h = retn(1, f:GetScript('OnShow'))
          check1(true, f:HookScript('OnShow', function() end))
          assert(h ~= retn(1, f:GetScript('OnShow')))
        end,
        ['handles show/hide across three generations'] = function()
          local a = retn(1, CreateFrame('Frame'))
          local b = retn(1, CreateFrame('Frame', nil, a))
          local c = retn(1, CreateFrame('Frame', nil, b))
          local function state()
            return a:IsShown(), a:IsVisible(), b:IsShown(), b:IsVisible(), c:IsShown(), c:IsVisible()
          end
          check6(true, true, true, true, true, true, state())
          b:Hide()
          check6(true, true, false, false, true, false, state())
          c:Show()
          check6(true, true, false, false, true, false, state())
          c:Hide()
          check6(true, true, false, false, false, false, state())
          a:Show()
          check6(true, true, false, false, false, false, state())
          b:Show()
          check6(true, true, true, true, false, false, state())
          c:Show()
          check6(true, true, true, true, true, true, state())
          a:Hide()
          check6(false, false, true, false, true, false, state())
        end,
        ['has expected defaults'] = function()
          local f = CreateFrame('Frame')
          check1(0, f:GetHeight())
          check1(0, f:GetNumPoints())
          check1(true, f:IsShown())
          check2(0, 0, f:GetSize())
          check1(true, f:IsVisible())
          check1(0, f:GetWidth())
        end,
        ['identity'] = function()
          local a = CreateFrame('Frame')
          local b = CreateFrame('Frame')
          a.SetParent({ [0] = a[0] }, { [0] = b[0] })
          check1(b, a:GetParent())
        end,
        ['kid order'] = function()
          return {
            ['three'] = function()
              local f = CreateFrame('Frame')
              local g = CreateFrame('Frame', nil, f)
              local h = CreateFrame('Frame', nil, f)
              local i = CreateFrame('Frame', nil, f)
              check1(3, f:GetNumChildren())
              check3(g, h, i, f:GetChildren())
              h:SetParent(nil)
              check1(2, f:GetNumChildren())
              check2(g, i, f:GetChildren())
              h:SetParent(f)
              check1(3, f:GetNumChildren())
              check3(g, i, h, f:GetChildren())
            end,
            ['two'] = function()
              local f = CreateFrame('Frame')
              local g = CreateFrame('Frame')
              local h = CreateFrame('Frame')
              g:SetParent(f)
              h:SetParent(f)
              check1(2, f:GetNumChildren())
              check2(g, h, f:GetChildren())
              g:SetParent(f)
              check1(2, f:GetNumChildren())
              check2(g, h, f:GetChildren())
            end,
            ['children, regions, and animation groups'] = function()
              -- Frame children, regions, and animation groups each live in
              -- their own ordered list. Children and regions each have
              -- independent swap-remove reordering on reinsertion (see the
              -- 'three' case above); animation groups have no public
              -- SetParent, so their list can only ever grow and its order
              -- is just creation order. Churning one list must never
              -- perturb the other two.
              -- Objects are mapped to their local names below so a failure
              -- reports readable labels instead of raw userdata pointers.
              local f = CreateFrame('Frame')
              local a = CreateFrame('Frame', nil, f)
              local b = CreateFrame('Frame', nil, f)
              local c = CreateFrame('Frame', nil, f)
              local x = f:CreateTexture()
              local y = f:CreateTexture()
              local z = f:CreateTexture()
              local p = f:CreateAnimationGroup()
              local q = f:CreateAnimationGroup()
              local r = f:CreateAnimationGroup()
              local names = {
                [a] = 'a',
                [b] = 'b',
                [c] = 'c',
                [x] = 'x',
                [y] = 'y',
                [z] = 'z',
                [p] = 'p',
                [q] = 'q',
                [r] = 'r',
              }
              local function named(...)
                local n = select('#', ...)
                local t = {}
                for i = 1, n do
                  local v = select(i, ...)
                  t[i] = names[v] or tostring(v)
                end
                return unpack(t, 1, n)
              end
              check1(3, f:GetNumChildren())
              check3('a', 'b', 'c', named(f:GetChildren()))
              check1(3, f:GetNumRegions())
              check3('x', 'y', 'z', named(f:GetRegions()))
              check3('p', 'q', 'r', named(f:GetAnimationGroups()))
              b:SetParent(nil)
              b:SetParent(f)
              check3('a', 'c', 'b', named(f:GetChildren()))
              check3('x', 'y', 'z', named(f:GetRegions()))
              check3('p', 'q', 'r', named(f:GetAnimationGroups()))
              y:SetParent(nil)
              y:SetParent(f)
              check3('a', 'c', 'b', named(f:GetChildren()))
              check3('x', 'z', 'y', named(f:GetRegions()))
              check3('p', 'q', 'r', named(f:GetAnimationGroups()))
            end,
          }
        end,
        ['level'] = function()
          local f = CreateFrame('Frame')
          local g = CreateFrame('Frame')
          local h = CreateFrame('Frame')
          assertEquals(0, f:GetFrameLevel())
          g:SetParent(f)
          assertEquals(1, g:GetFrameLevel())
          f:SetFrameLevel(5)
          assertEquals(5, f:GetFrameLevel())
          assertEquals(6, g:GetFrameLevel())
          f:SetParent(h)
          assertEquals(0, h:GetFrameLevel())
          assertEquals(1, f:GetFrameLevel())
          assertEquals(2, g:GetFrameLevel())
          f:SetParent(nil)
          f:SetFrameLevel(42)
          assertEquals(false, f:HasFixedFrameLevel())
          f:SetFixedFrameLevel(true)
          assertEquals(true, f:HasFixedFrameLevel())
          assertEquals(42, f:GetFrameLevel())
          assertEquals(43, g:GetFrameLevel())
          f:SetParent(h)
          assertEquals(42, f:GetFrameLevel())
          assertEquals(43, g:GetFrameLevel())
          f:SetFixedFrameLevel(false)
          assertEquals(false, f:HasFixedFrameLevel())
          assertEquals(42, f:GetFrameLevel())
          assertEquals(43, g:GetFrameLevel())
          f:SetParent(h)
          assertEquals(42, f:GetFrameLevel())
          assertEquals(43, g:GetFrameLevel())
          f:SetParent(nil)
          f:SetParent(h)
          assertEquals(1, f:GetFrameLevel())
          assertEquals(2, g:GetFrameLevel())
        end,
        ['OnShow/OnHide mutual recursion terminates'] = function()
          if _G.__wowless then -- TODO remove this
            return
          end
          local log = {}
          local f = retn(1, CreateFrame('Frame'))
          check0(f:SetScript('OnShow', function(self)
            table.insert(log, self:IsVisible() and 'A' or 'a')
            self:Hide()
            table.insert(log, self:IsVisible() and 'B' or 'b')
          end))
          check0(f:SetScript('OnHide', function(self)
            table.insert(log, self:IsVisible() and 'C' or 'c')
            self:Show()
            table.insert(log, self:IsVisible() and 'D' or 'd')
          end))
          check1(true, f:IsVisible())
          check0(f:Hide())
          check1(false, f:IsVisible())
          check1(('cDAb'):rep(6), table.concat(log))
        end,
        ['parent keys'] = function()
          local up = CreateFrame('Frame')
          local down = CreateFrame('Frame', nil, up)
          check1(nil, down:GetParentKey())
          up.moo = down
          check1('moo', down:GetParentKey())
          check0(down:SetParentKey('cow'))
          assertEquals(down, up.cow)
          assertEquals(down, up.moo)
          check1('moo', down:GetParentKey())
          check0(down:SetParentKey('cow', true))
          assertEquals(down, up.cow)
          assertEquals(nil, up.moo)
          check1('cow', down:GetParentKey())
          up.cow = nil
          check1(nil, down:GetParentKey())
        end,
        ['parent keys and metamethods'] = function()
          local f = CreateFrame('Frame')
          local g = CreateFrame('Frame', nil, f)
          local mt, mk, mv
          setmetatable(f, {
            __newindex = function(t, k, v)
              mt = t
              mk = k
              mv = v
            end,
          })
          g:SetParentKey('moo')
          local cfg = _G.WowlessData.Config.modules and _G.WowlessData.Config.modules.parentkey or {}
          if cfg.rawset then
            assertEquals(nil, mt)
            assertEquals(nil, mk)
            assertEquals(nil, mv)
            assertEquals(g, f.moo)
          else
            assertEquals(f, mt)
            assertEquals('moo', mk)
            assertEquals(g, mv)
            assertEquals(nil, f.moo)
          end
        end,
        ['RegisterEventCallback accepts funtainer arg'] = function()
          local f = retn(1, CreateFrame('Frame'))
          if not f.RegisterEventCallback then
            return
          end
          local ft = _G.C_FunctionContainers.CreateCallback(function() end)
          return match(1, true, f:RegisterEventCallback('ENCOUNTER_STATE_CHANGED', ft))
        end,
        ['event callback registration'] = function()
          local switch = _G.C_ClassTalents and _G.C_ClassTalents.SwitchToLoadoutByIndex
          if not switch then
            return
          end
          local event = 'CLASS_TALENTS_SWITCH_TO_LOADOUT_BY_INDEX'
          -- Each step registers a callback (ft* = funtainer, fn* = raw function)
          -- for an owner (f* = frame, global = _G.RegisterEventCallback), or with
          -- unregister set, removes it via _G.UnregisterEventCallback. A step with
          -- unregisterall or unregisterevent set calls UnregisterAllEvents or
          -- UnregisterEvent on its frame. Expected
          -- values are the callbacks fired for each owner, in order. Global
          -- callbacks fire first, then each frame's callbacks as a group. The
          -- order of the frame groups varies between runs of the client.
          local cases = {
            ['funtainer twice on one frame'] = {
              expected = { f1 = { 'ft1' } },
              steps = { { 'f1', 'ft1' }, { 'f1', 'ft1' } },
            },
            ['funtainer twice globally'] = {
              expected = { global = { 'ft1' } },
              steps = { { 'global', 'ft1' }, { 'global', 'ft1' } },
            },
            ['funtainer on two frames'] = {
              expected = { f1 = { 'ft1' }, f2 = { 'ft1' } },
              steps = { { 'f1', 'ft1' }, { 'f2', 'ft1' } },
            },
            ['funtainer on a frame then globally'] = {
              expected = { f1 = { 'ft1' }, global = { 'ft1' } },
              steps = { { 'f1', 'ft1' }, { 'global', 'ft1' } },
            },
            ['funtainer on five frames then globally'] = {
              expected = {
                f1 = { 'ft1' },
                f2 = { 'ft1' },
                f3 = { 'ft1' },
                f4 = { 'ft1' },
                f5 = { 'ft1' },
                global = { 'ft1' },
              },
              steps = {
                { 'f1', 'ft1' },
                { 'f2', 'ft1' },
                { 'f3', 'ft1' },
                { 'f4', 'ft1' },
                { 'f5', 'ft1' },
                { 'global', 'ft1' },
              },
            },
            ['funtainer re-registered after others on one frame'] = {
              expected = { f1 = { 'ft1', 'ft2', 'ft3' } },
              steps = { { 'f1', 'ft1' }, { 'f1', 'ft2' }, { 'f1', 'ft3' }, { 'f1', 'ft1' } },
            },
            ['funtainer re-registered after others globally'] = {
              expected = { global = { 'ft1', 'ft2', 'ft3' } },
              steps = { { 'global', 'ft1' }, { 'global', 'ft2' }, { 'global', 'ft3' }, { 'global', 'ft1' } },
            },
            ['funtainer unregistered globally'] = {
              expected = { global = { 'ft3', 'ft2' } },
              steps = {
                { 'global', 'ft1' },
                { 'global', 'ft2' },
                { 'global', 'ft3' },
                { 'global', 'ft1', unregister = true },
              },
            },
            ['funtainer unregistered globally when not registered'] = {
              expected = { global = { 'ft1' } },
              steps = { { 'global', 'ft1' }, { 'global', 'ft2', unregister = true } },
            },
            ['funtainer on a frame unregistered globally'] = {
              expected = { f1 = { 'ft1' } },
              steps = { { 'f1', 'ft1' }, { 'global', 'ft1', unregister = true } },
            },
            ['funtainer on a frame and globally unregistered globally'] = {
              expected = { f1 = { 'ft1' } },
              steps = { { 'f1', 'ft1' }, { 'global', 'ft1' }, { 'global', 'ft1', unregister = true } },
            },
            ['funtainer on a frame removed by UnregisterAllEvents'] = {
              expected = {},
              steps = { { 'f1', 'ft1' }, { 'f1', unregisterall = true } },
            },
            ['funtainer on a frame removed by UnregisterEvent'] = {
              expected = {},
              steps = { { 'f1', 'ft1' }, { 'f1', unregisterevent = true } },
            },
            ['funtainers interleaved across frames and global'] = {
              expected = { f1 = { 'ft1', 'ft4' }, f2 = { 'ft3', 'ft6' }, global = { 'ft2', 'ft5' } },
              steps = {
                { 'f1', 'ft1' },
                { 'global', 'ft2' },
                { 'f2', 'ft3' },
                { 'f1', 'ft4' },
                { 'global', 'ft5' },
                { 'f2', 'ft6' },
              },
            },
            ['function twice on one frame'] = {
              expected = { f1 = { 'fn1', 'fn1' } },
              steps = { { 'f1', 'fn1' }, { 'f1', 'fn1' } },
            },
            ['function twice globally'] = {
              expected = { global = { 'fn1', 'fn1' } },
              steps = { { 'global', 'fn1' }, { 'global', 'fn1' } },
            },
          }
          local tests = {}
          for name, case in pairs(cases) do
            tests[name] = function()
              local calls = {}
              local frames = {}
              local owners = {}
              local callbacks = {}
              for _, step in ipairs(case.steps) do
                local oname, cname = unpack(step)
                if cname and not callbacks[cname] then
                  local function fn(owner, index, ...)
                    table.insert(calls, { cname = cname, extra = select('#', ...), index = index, owner = owner })
                  end
                  callbacks[cname] = cname:sub(1, 2) == 'ft' and _G.C_FunctionContainers.CreateCallback(fn) or fn
                end
                if step.unregisterall then
                  check0(frames[oname]:UnregisterAllEvents())
                elseif step.unregisterevent then
                  check1(true, frames[oname]:UnregisterEvent(event))
                elseif step.unregister then
                  check1(true, _G.UnregisterEventCallback(event, callbacks[cname]))
                elseif oname == 'global' then
                  check1(true, _G.RegisterEventCallback(event, callbacks[cname]))
                else
                  if not frames[oname] then
                    frames[oname] = retn(1, CreateFrame('Frame'))
                    owners[frames[oname]] = oname
                  end
                  check1(true, frames[oname]:RegisterEventCallback(event, callbacks[cname]))
                end
              end
              check0(switch(12345))
              local actual = {}
              local order = {}
              for _, call in ipairs(calls) do
                assertEquals(12345, call.index)
                assertEquals(0, call.extra)
                local oname = call.owner == nil and 'global' or owners[call.owner] or tostring(call.owner)
                if order[#order] ~= oname then
                  assertEquals(nil, actual[oname])
                  actual[oname] = {}
                  table.insert(order, oname)
                end
                table.insert(actual[oname], call.cname)
              end
              if actual.global then
                assertEquals('global', order[1])
              end
              return G.assertRecursivelyEqual(case.expected, actual)
            end
          end
          return tests
        end,
        ['support $parent in frame names'] = function()
          local parent = retn(1, CreateFrame('Frame', 'WowlessParentNameTestMoo'))
          local t = {
            embeddedsubstitution = {
              arg = 'Wowless$parentCowSubstitution',
              name = 'Wowless$parentCowSubstitution',
              parent = parent,
            },
            embeddedtop = {
              arg = 'Wowless$parentCowTop',
              name = 'Wowless$parentCowTop',
            },
            ignoresanonsubtitution = {
              arg = '$parentIgnoreAnonSub',
              name = 'WowlessParentNameTestMooIgnoreAnonSub',
              parent = CreateFrame('Frame', nil, parent),
            },
            ignoresanontop = {
              arg = '$parentIgnoreAnonTop',
              name = 'TopIgnoreAnonTop',
              parent = CreateFrame('Frame'),
            },
            mixedcase = {
              arg = '$pArEnTMixed',
              name = 'WowlessParentNameTestMooMixed',
              parent = parent,
            },
            multisubstitution = {
              arg = '$parent$parentWowless$parentCow',
              name = 'WowlessParentNameTestMoo$parentWowless$parentCow',
              parent = parent,
            },
            multitop = {
              arg = '$parent$parentWowless$parentCow',
              name = 'Top$parentWowless$parentCow',
            },
            substitution = {
              arg = '$parentWowlessCow',
              name = 'WowlessParentNameTestMooWowlessCow',
              parent = parent,
            },
            top = {
              arg = '$parentWowlessCow',
              name = 'TopWowlessCow',
            },
          }
          local tests = {}
          for k, v in pairs(t) do
            tests[k] = function()
              local frame = retn(1, CreateFrame('Frame', v.arg, v.parent))
              check1(v.name, frame:GetName())
              assertEquals(frame, _G[v.name])
            end
          end
          return tests
        end,
      }
    end,

    GameTooltip = function()
      local f = G.retn
      return {
        init = function()
          local gt = f(1, CreateFrame('GameTooltip'))
          return {
            -- The client gives a new tooltip whichever anchor type an earlier one
            -- left behind, even across a /reload, so the value is unpredictable.
            GetAnchorType = function()
              assertEquals('ANCHOR_', f(1, gt:GetAnchorType()):sub(1, 7))
            end,
            GetChildren = function()
              f(0, gt:GetChildren())
            end,
            GetNumChildren = function()
              assertEquals(0, f(1, gt:GetNumChildren()))
            end,
            GetNumRegions = function()
              assertEquals(0, f(1, gt:GetNumRegions()))
            end,
            GetOwner = function()
              assertEquals(nil, f(1, gt:GetOwner()))
            end,
            GetRegions = function()
              f(0, gt:GetRegions())
            end,
            NumLines = function()
              assertEquals(0, f(1, gt:NumLines()))
            end,
          }
        end,
        Hide = function()
          if _G.__wowless then
            return
          end
          local gt = f(1, CreateFrame('GameTooltip'))
          f(0, gt:SetOwner(f(1, CreateFrame('Frame')), 'ANCHOR_CURSOR'))
          check0(gt:SetText('x'))
          f(0, gt:Show())
          local before = f(1, gt:GetAnchorType())
          f(0, gt:Hide())
          local after = f(1, gt:GetAnchorType())
          return {
            after = function()
              assertEquals('ANCHOR_NONE', after)
            end,
            before = function()
              assertEquals('ANCHOR_CURSOR', before)
            end,
          }
        end,
        SetOwner = function()
          return {
            AnchorTypes = function()
              local gt = f(1, CreateFrame('GameTooltip'))
              local owner = f(1, CreateFrame('Frame'))
              local anchorTypes = {
                'ANCHOR_BOTTOM',
                'ANCHOR_BOTTOMLEFT',
                'ANCHOR_BOTTOMRIGHT',
                'ANCHOR_CURSOR',
                'ANCHOR_LEFT',
                'ANCHOR_NONE',
                'ANCHOR_PRESERVE',
                'ANCHOR_RIGHT',
                'ANCHOR_TOP',
                'ANCHOR_TOPLEFT',
                'ANCHOR_TOPRIGHT',
              }
              local tests = {}
              for _, anchorType in ipairs(anchorTypes) do
                tests[anchorType] = function()
                  f(0, gt:SetOwner(owner, anchorType))
                  assertEquals(anchorType, f(1, gt:GetAnchorType()))
                end
              end
              return tests
            end,
            HidesEmpty = function()
              if _G.__wowless then
                return
              end
              local gt = f(1, CreateFrame('GameTooltip'))
              local before = f(1, gt:IsShown())
              f(0, gt:SetOwner(f(1, CreateFrame('Frame')), 'ANCHOR_CURSOR'))
              local after = f(1, gt:IsShown())
              return {
                after = function()
                  assertEquals(false, after)
                end,
                before = function()
                  assertEquals(true, before)
                end,
              }
            end,
            InvalidAnchorType = function()
              local gt = f(1, CreateFrame('GameTooltip'))
              local owner = f(1, CreateFrame('Frame'))
              f(0, gt:SetOwner(owner, 'invalid'))
              assertEquals('ANCHOR_LEFT', f(1, gt:GetAnchorType()))
            end,
            NoArgs = function()
              local gt = f(1, CreateFrame('GameTooltip'))
              assertEquals(false, pcall(gt.SetOwner, gt))
            end,
            OneArg = function()
              local gt = f(1, CreateFrame('GameTooltip'))
              local owner = f(1, CreateFrame('Frame'))
              f(0, gt:SetOwner(owner))
              return {
                GetAnchorType = function()
                  assertEquals('ANCHOR_LEFT', f(1, gt:GetAnchorType()))
                end,
                GetOwner = function()
                  assertEquals(owner, f(1, gt:GetOwner()))
                end,
                IsOwned = function()
                  assertEquals(true, f(1, gt:IsOwned(owner)))
                end,
              }
            end,
          }
        end,
        SetText = function()
          local gt = CreateFrame('GameTooltip')
          check0(gt:SetText('x'))
        end,
        SetToDefaults = function()
          local gt = f(1, CreateFrame('GameTooltip'))
          local owner = f(1, CreateFrame('Frame'))
          f(0, gt:SetOwner(owner, 'ANCHOR_CURSOR'))
          f(0, gt:SetToDefaults())
          return {
            GetAnchorType = function()
              assertEquals('ANCHOR_CURSOR', f(1, gt:GetAnchorType()))
            end,
            GetOwner = function()
              assertEquals(owner, f(1, gt:GetOwner()))
            end,
            IsShown = function()
              assertEquals(true, f(1, gt:IsShown()))
            end,
          }
        end,
      }
    end,

    MessageFrame = function()
      return {
        fontobject = function()
          if _G.__wowless then
            return
          end
          local mf = CreateFrame('MessageFrame')
          mf:Hide()
          local fo = assert(retn(1, mf:GetFontObject()))
          local mf2 = CreateFrame('MessageFrame')
          mf2:Hide()
          local fo2 = assert(retn(1, mf2:GetFontObject()))
          assert(fo ~= fo2)
          check1('Font', fo:GetObjectType())
          check1(nil, fo:GetFontObject())
          check3(nil, 0, '', fo:GetFont())
          check1(fo, mf:GetFontObject())
          check0(mf:SetFontObject(fo2))
          check1(fo, mf:GetFontObject())
          assert(not pcall(mf.SetFontObject, mf, nil))
        end,
      }
    end,

    Region = function()
      return {
        points = function()
          return {
            dag = function()
              local function rstr(r)
                local hex = tostring(r):gsub('^.*0x(.*)$', '%1')
                return _G.IsWindowsClient() and hex:sub(-8):lower() or hex
              end
              return {
                ['0'] = function()
                  local f = CreateFrame('Frame')
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to itself]: ',
                    'attempted from: Frame:SetPoint.',
                  })
                  check2(false, msg, pcall(f.SetPoint, f, 'CENTER', f))
                end,
                ['1'] = function()
                  local f = CreateFrame('Frame')
                  local g = CreateFrame('Frame')
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to a region dependent on it]: ',
                    'attempted from: Frame:SetPoint.\n',
                    'Relative: [' .. rstr(g) .. ']\n',
                    'Dependent: [' .. rstr(g) .. ']',
                  })
                  check0(g:SetPoint('CENTER', f))
                  check2(false, msg, pcall(f.SetPoint, f, 'CENTER', g))
                end,
                ['2'] = function()
                  local f = CreateFrame('Frame')
                  local g = CreateFrame('Frame')
                  local h = CreateFrame('Frame')
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to a region dependent on it]: ',
                    'attempted from: Frame:SetPoint.\n',
                    'Relative: [' .. rstr(h) .. ']\n',
                    'Dependent: [' .. rstr(g) .. ']\n',
                    'Dependent ancestors:\n',
                    '[' .. rstr(h) .. ']',
                  })
                  check0(g:SetPoint('CENTER', f))
                  check0(h:SetPoint('CENTER', g))
                  check2(false, msg, pcall(f.SetPoint, f, 'CENTER', h))
                end,
                ['3'] = function()
                  local f = CreateFrame('Frame')
                  local g = CreateFrame('Frame')
                  local h = CreateFrame('Frame')
                  local i = CreateFrame('Frame')
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to a region dependent on it]: ',
                    'attempted from: Frame:SetPoint.\n',
                    'Relative: [' .. rstr(i) .. ']\n',
                    'Dependent: [' .. rstr(g) .. ']\n',
                    'Dependent ancestors:\n',
                    '[' .. rstr(h) .. ']\n',
                    '[' .. rstr(i) .. ']',
                  })
                  check0(g:SetPoint('CENTER', f))
                  check0(h:SetPoint('CENTER', g))
                  check0(i:SetPoint('CENTER', h))
                  check2(false, msg, pcall(f.SetPoint, f, 'CENTER', i))
                end,
                all0 = function()
                  local f = CreateFrame('Frame')
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to itself]: ',
                    'attempted from: Frame:SetAllPoints.',
                  })
                  check2(false, msg, pcall(f.SetAllPoints, f, f))
                end,
                all3 = function()
                  local f = CreateFrame('Frame')
                  local g = CreateFrame('Frame')
                  local h = CreateFrame('Frame')
                  local i = CreateFrame('Frame')
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to a region dependent on it]: ',
                    'attempted from: Frame:SetAllPoints.\n',
                    'Relative: [' .. rstr(i) .. ']\n',
                    'Dependent: [' .. rstr(g) .. ']\n',
                    'Dependent ancestors:\n',
                    '[' .. rstr(h) .. ']\n',
                    '[' .. rstr(i) .. ']',
                  })
                  check0(g:SetAllPoints(f))
                  check0(h:SetAllPoints(g))
                  check0(i:SetAllPoints(h))
                  check2(false, msg, pcall(f.SetAllPoints, f, i))
                end,
                allimplicitparent = function()
                  local p = CreateFrame('Frame')
                  local c = CreateFrame('Frame', nil, p)
                  check0(p:SetAllPoints(c))
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to a region dependent on it]: ',
                    'attempted from: Frame:SetAllPoints.\n',
                    'Relative: [' .. rstr(p) .. ']\n',
                    'Dependent: [' .. rstr(p) .. ']',
                  })
                  check2(false, msg, pcall(c.SetAllPoints, c))
                end,
                implicitparent = function()
                  local p = CreateFrame('Frame')
                  local c = CreateFrame('Frame', nil, p)
                  check0(p:SetPoint('CENTER', c))
                  local msg = table.concat({
                    'Action[SetPoint] failed because',
                    '[Cannot anchor to a region dependent on it]: ',
                    'attempted from: Frame:SetPoint.\n',
                    'Relative: [' .. rstr(p) .. ']\n',
                    'Dependent: [' .. rstr(p) .. ']',
                  })
                  check2(false, msg, pcall(c.SetPoint, c, 'CENTER'))
                end,
              }
            end,
          }
        end,
        ClearAllPoints = function()
          local f = CreateFrame('Frame')
          check0(f:SetAllPoints())
          f:GetRect()
          check1(true, f:IsRectValid())
          check0(f:ClearAllPoints())
          check1(false, f:IsRectValid())
        end,
        ClearPoint = function()
          local f = CreateFrame('Frame')
          check0(f:SetPoint('TOPLEFT'))
          check0(f:SetPoint('BOTTOMRIGHT'))
          check1(2, f:GetNumPoints())
          f:GetRect()
          check1(true, f:IsRectValid())
          check0(f:ClearPoint('TOP'))
          check1(2, f:GetNumPoints())
          check0(f:ClearPoint('TOPLEFT'))
          check1(1, f:GetNumPoints())
          check1(true, f:IsRectValid())
          f:GetRect()
          check1(true, f:IsRectValid())
          check1('BOTTOMRIGHT', (f:GetPoint(1)))
        end,
        GetPoint = function()
          local f = CreateFrame('Frame')
          f:SetPoint('TOPRIGHT')
          f:SetPoint('LEFT')
          f:SetPoint('BOTTOM')
          f:SetPoint('TOP')
          f:SetPoint('RIGHT')
          f:SetPoint('BOTTOMLEFT')
          f:SetPoint('CENTER')
          f:SetPoint('TOPLEFT')
          f:SetPoint('BOTTOMRIGHT')
          local function p(k, s)
            return function()
              return match(5, s, nil, s, 0, 0, f:GetPoint(k))
            end
          end
          return {
            num = function()
              return match(1, 9, f:GetNumPoints())
            end,
            p1 = p(1, 'TOPLEFT'),
            p2 = p(2, 'TOP'),
            p3 = p(3, 'TOPRIGHT'),
            p4 = p(4, 'LEFT'),
            p5 = p(5, 'CENTER'),
            p6 = p(6, 'RIGHT'),
            p7 = p(7, 'BOTTOMLEFT'),
            p8 = p(8, 'BOTTOM'),
            p9 = p(9, 'BOTTOMRIGHT'),
          }
        end,
        GetPointByName = function()
          local f = CreateFrame('Frame')
          check0(f:GetPointByName('CENTER'))
          check0(f:SetPoint('CENTER'))
          check5('CENTER', nil, 'CENTER', 0, 0, f:GetPointByName('CENTER'))
        end,
        IsCollapsed = function()
          local f = CreateFrame('Frame')
          local p = CreateFrame('Frame')
          p:Hide()
          local states = {
            ['hidden, will collapse, collapsed'] = function()
              check1(false, f:IsShown())
              check1(false, f:IsVisible())
              check1(true, f:CollapsesLayout())
              check1(true, f:IsCollapsed())
            end,
            ['hidden, will not collapse, not collapsed'] = function()
              check1(false, f:IsShown())
              check1(false, f:IsVisible())
              check1(false, f:CollapsesLayout())
              check1(false, f:IsCollapsed())
            end,
            ['invisible, will collapse, collapsed'] = function()
              check1(true, f:IsShown())
              check1(false, f:IsVisible())
              check1(true, f:CollapsesLayout())
              check1(true, f:IsCollapsed())
            end,
            ['invisible, will not collapse, not collapsed'] = function()
              check1(true, f:IsShown())
              check1(false, f:IsVisible())
              check1(false, f:CollapsesLayout())
              check1(false, f:IsCollapsed())
            end,
            ['shown, will collapse, not collapsed'] = function()
              check1(true, f:IsShown())
              check1(true, f:IsVisible())
              check1(true, f:CollapsesLayout())
              check1(false, f:IsCollapsed())
            end,
            ['shown, will not collapse, not collapsed'] = function()
              check1(true, f:IsShown())
              check1(true, f:IsVisible())
              check1(false, f:CollapsesLayout())
              check1(false, f:IsCollapsed())
            end,
          }
          local transitions = {
            hide = {
              edges = {
                ['shown, will collapse, not collapsed'] = 'hidden, will collapse, collapsed',
                ['shown, will not collapse, not collapsed'] = 'hidden, will not collapse, not collapsed',
              },
              func = function()
                check0(f:Hide())
              end,
            },
            setCollapsesLayoutFalse = {
              edges = {
                ['hidden, will collapse, collapsed'] = 'hidden, will not collapse, not collapsed',
                ['invisible, will collapse, collapsed'] = 'invisible, will not collapse, not collapsed',
                ['shown, will collapse, not collapsed'] = 'shown, will not collapse, not collapsed',
              },
              func = function()
                check0(f:SetCollapsesLayout(false))
              end,
            },
            setCollapsesLayoutTrue = {
              edges = {
                ['hidden, will not collapse, not collapsed'] = 'hidden, will collapse, collapsed',
                ['invisible, will not collapse, not collapsed'] = 'invisible, will collapse, collapsed',
                ['shown, will not collapse, not collapsed'] = 'shown, will collapse, not collapsed',
              },
              func = function()
                check0(f:SetCollapsesLayout(true))
              end,
            },
            setParentFrame = {
              edges = {
                ['shown, will collapse, not collapsed'] = 'invisible, will collapse, collapsed',
                ['shown, will not collapse, not collapsed'] = 'invisible, will not collapse, not collapsed',
              },
              func = function()
                check0(f:SetParent(p))
              end,
            },
            setParentNil = {
              edges = {
                ['invisible, will collapse, collapsed'] = 'shown, will collapse, not collapsed',
                ['invisible, will not collapse, not collapsed'] = 'shown, will not collapse, not collapsed',
              },
              func = function()
                check0(f:SetParent(nil))
              end,
            },
            show = {
              edges = {
                ['hidden, will collapse, collapsed'] = 'shown, will collapse, not collapsed',
                ['hidden, will not collapse, not collapsed'] = 'shown, will not collapse, not collapsed',
              },
              func = function()
                check0(f:Show())
              end,
            },
          }
          return G.checkStateMachine(states, transitions, 'shown, will not collapse, not collapsed')
        end,
        SetAllPoints = function()
          return {
            relativeTo = function()
              local t = {
                explicitregion = function()
                  local r = CreateFrame('Frame')
                  return r, r
                end,
                explicitscreen = function(f)
                  local r = CreateFrame('Frame')
                  f:SetParent(r)
                  return nil, nil
                end,
                implicitparent = function(f)
                  local r = CreateFrame('Frame')
                  f:SetParent(r)
                  return r
                end,
                implicitscreen = function()
                  return nil
                end,
              }
              local function docheck(f, r, ...)
                check0(f:SetAllPoints(...))
                return {
                  num = function()
                    return match(1, 2, f:GetNumPoints())
                  end,
                  pt1 = function()
                    return match(5, 'TOPLEFT', r, 'TOPLEFT', 0, 0, f:GetPoint(1))
                  end,
                  pt2 = function()
                    return match(5, 'BOTTOMRIGHT', r, 'BOTTOMRIGHT', 0, 0, f:GetPoint(2))
                  end,
                }
              end
              local tests = {}
              for k, v in pairs(t) do
                tests[k] = function()
                  local f = CreateFrame('Frame')
                  return docheck(f, v(f))
                end
              end
              return tests
            end,
          }
        end,
        SetPoint = function()
          return {
            badpoint = function()
              local f = CreateFrame('Frame')
              local msg = 'Frame:SetPoint(): Invalid region point nonsense'
              check2(false, msg, pcall(f.SetPoint, f, 'nonsense'))
            end,
            badrelpoint = function()
              local f = CreateFrame('Frame')
              local msg = 'Frame:SetPoint(): Unknown region point nonsense'
              check2(false, msg, pcall(f.SetPoint, f, 'TOPLEFT', nil, 'nonsense'))
            end,
            noarg = function()
              local f = CreateFrame('Frame')
              local msg = table.concat({
                'Frame:SetPoint(): Usage: (',
                '"point" [, region or nil] [, "relativePoint"] [, offsetX, offsetY]',
              })
              check2(false, msg, pcall(f.SetPoint, f))
            end,
          }
        end,
        rect = function()
          local f = CreateFrame('Frame')
          local scale = _G.UIParent and _G.UIParent:GetEffectiveScale() or 1
          local w, h = GetScreenWidth() * scale, GetScreenHeight() * scale
          local states = {
            init = function()
              check1(false, f:IsRectValid())
              check0(f:GetBottom())
              check0(f:GetCenter())
              check1(0, f:GetHeight())
              check1(0, f:GetHeight(true))
              check0(f:GetLeft())
              check1(0, f:GetNumPoints())
              check0(f:GetRect())
              check0(f:GetRight())
              check2(0, 0, f:GetSize())
              check2(0, 0, f:GetSize(true))
              check0(f:GetTop())
              check1(0, f:GetWidth())
              check1(0, f:GetWidth(true))
              check1(false, f:IsRectValid())
            end,
            fiveten = function()
              check1(false, f:IsRectValid())
              check0(f:GetBottom())
              check0(f:GetCenter())
              check1(10, f:GetHeight())
              check0(f:GetLeft())
              check1(0, f:GetNumPoints())
              check0(f:GetRect())
              check0(f:GetRight())
              check2(5, 10, f:GetSize())
              check0(f:GetTop())
              check1(5, f:GetWidth())
              check1(false, f:IsRectValid())
            end,
            screen0 = function()
              check1(false, f:IsRectValid())
            end,
            screen1 = function()
              check1(true, f:IsRectValid())
              check1(0, f:GetBottom())
              check2(w / 2, h / 2, f:GetCenter())
              check1(h, f:GetHeight())
              check1(0, f:GetHeight(true))
              check1(0, f:GetLeft())
              check1(2, f:GetNumPoints())
              check4(0, 0, w, h, f:GetRect())
              check1(w, f:GetRight())
              check2(w, h, f:GetSize())
              check2(0, 0, f:GetSize(true))
              check1(h, f:GetTop())
              check1(w, f:GetWidth())
              check1(0, f:GetWidth(true))
              check1(true, f:IsRectValid())
            end,
            screenfiveten0 = function()
              check1(false, f:IsRectValid())
            end,
            screenfiveten1 = function()
              check1(true, f:IsRectValid())
              check1(0, f:GetBottom())
              check2(w / 2, h / 2, f:GetCenter())
              check1(h, f:GetHeight())
              check1(10, f:GetHeight(true))
              check1(0, f:GetLeft())
              check1(2, f:GetNumPoints())
              check4(0, 0, w, h, f:GetRect())
              check1(w, f:GetRight())
              check2(w, h, f:GetSize())
              check2(5, 10, f:GetSize(true))
              check1(h, f:GetTop())
              check1(w, f:GetWidth())
              check1(5, f:GetWidth(true))
              check1(true, f:IsRectValid())
            end,
          }
          local transitions = {
            getbottom = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetBottom()
              end,
            },
            getcenter = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetCenter()
              end,
            },
            getheight = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetHeight()
              end,
            },
            getheightignorerect = {
              loop = true,
              func = function()
                f:GetHeight(true)
              end,
            },
            getleft = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetLeft()
              end,
            },
            getnumpoints = {
              loop = true,
              func = function()
                f:GetNumPoints()
              end,
            },
            getrect = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetRect()
              end,
            },
            getright = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetRight()
              end,
            },
            getsize = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetSize()
              end,
            },
            getsizeignorerect = {
              loop = true,
              func = function()
                f:GetSize(true)
              end,
            },
            gettop = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetTop()
              end,
            },
            getwidth = {
              edges = {
                init = 'init',
                fiveten = 'fiveten',
                screen0 = 'screen1',
                screen1 = 'screen1',
                screenfiveten0 = 'screenfiveten1',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:GetWidth()
              end,
            },
            getwidthignorerect = {
              loop = true,
              func = function()
                f:GetWidth(true)
              end,
            },
            setallpoints = {
              edges = {
                init = 'screen0',
                fiveten = 'screenfiveten0',
                screen0 = 'screen0',
                screen1 = 'screen0',
                screenfiveten0 = 'screenfiveten0',
                screenfiveten1 = 'screenfiveten0',
              },
              func = function()
                f:SetAllPoints()
              end,
            },
            setsizezerozero = {
              edges = {
                init = 'init',
                fiveten = 'init',
                screen0 = 'screen0',
                screen1 = 'screen1',
                screenfiveten0 = 'screen0',
                screenfiveten1 = 'screen0',
              },
              func = function()
                f:SetSize(0, 0)
              end,
            },
            setsizefiveten = {
              edges = {
                init = 'fiveten',
                fiveten = 'fiveten',
                screen0 = 'screenfiveten0',
                screen1 = 'screenfiveten0',
                screenfiveten0 = 'screenfiveten0',
                screenfiveten1 = 'screenfiveten1',
              },
              func = function()
                f:SetSize(5, 10)
              end,
            },
            reset = {
              to = 'init',
              func = function()
                f:ClearAllPoints()
                f:SetPoint('CENTER')
                f:ClearPoint('CENTER')
                f:SetSize(0, 0)
              end,
            },
          }
          return G.checkStateMachine(states, transitions, 'init')
        end,
        edgefromcenter = function()
          local p = CreateFrame('Frame')
          p:SetSize(100, 200)
          p:SetPoint('BOTTOMLEFT')
          return {
            centerandbottomright = function()
              local f = CreateFrame('Frame')
              f:SetPoint('CENTER', p)
              f:SetPoint('BOTTOMRIGHT', p)
              check4(0, 0, 100, 200, f:GetRect())
            end,
            centerandtopleft = function()
              local f = CreateFrame('Frame')
              f:SetPoint('CENTER', p)
              f:SetPoint('TOPLEFT', p)
              check4(0, 0, 100, 200, f:GetRect())
            end,
            centerandtopright = function()
              local f = CreateFrame('Frame')
              f:SetPoint('CENTER', p)
              f:SetPoint('TOPRIGHT', p)
              check4(0, 0, 100, 200, f:GetRect())
            end,
            centerandbottomleft = function()
              local f = CreateFrame('Frame')
              f:SetPoint('CENTER', p)
              f:SetPoint('BOTTOMLEFT', p)
              check4(0, 0, 100, 200, f:GetRect())
            end,
          }
        end,
        transitivelydirty = function()
          local f = CreateFrame('Frame')
          local g = CreateFrame('Frame', nil, f)
          local h = CreateFrame('Frame', nil, g)
          f:SetAllPoints()
          g:SetAllPoints()
          h:SetAllPoints()
          check1(false, h:IsRectValid())
          h:GetRect()
          check1(true, h:IsRectValid())
          f:ClearPoint('TOPLEFT')
          check1(true, h:IsRectValid())
          h:GetRect()
          check1(true, h:IsRectValid())
          f:SetPoint('CENTER')
          check1(false, h:IsRectValid())
          h:GetRect()
          check1(true, h:IsRectValid())
        end,
      }
    end,

    Scale = function()
      return {
        origin = function()
          local s = CreateFrame('Frame'):CreateAnimationGroup():CreateAnimation('Scale')
          check3('CENTER', 0, 0, s:GetOrigin())
          assertEquals(false, pcall(s.SetOrigin))
          assertEquals(false, pcall(s.SetOrigin, 'garbage', 20, 30))
          assertEquals(false, pcall(s.SetOrigin, 'LEFT'))
          assertEquals(false, pcall(s.SetOrigin, 'LEFT', 20))
          check0(s:SetOrigin('LEFT', 20, 30))
          check3('LEFT', 20, 30, s:GetOrigin())
        end,
      }
    end,

    ScrollFrame = function()
      return {
        SetScrollChild = function()
          local f = retn(1, CreateFrame('ScrollFrame'))
          check1(nil, f:GetScrollChild())
          local g = retn(1, CreateFrame('Frame', 'WowlessScrollFrameChild'))
          check1(nil, g:GetParent())
          check1(0, g:GetNumPoints())
          check2(0, 0, g:GetSize())
          check0(g:SetPoint('CENTER'))
          check0(f:SetScrollChild(g))
          check1(g, f:GetScrollChild())
          check1(f, g:GetParent())
          check1(1, g:GetNumPoints())
          check5('TOPLEFT', f, 'TOPLEFT', 0, 0, g:GetPoint(1))
          check2(0, 0, g:GetSize())
          assertEquals(false, pcall(f.SetScrollChild, f, nil))
          assertEquals(false, pcall(f.SetScrollChild, f, 'WowlessScrollFrameChild'))
          assertEquals(false, pcall(f.SetScrollChild, f))
        end,
      }
    end,

    Slider = function()
      local s = CreateFrame('Slider')
      assertEquals(nil, s:GetThumbTexture())
      local t = s:CreateTexture()
      s:SetThumbTexture(t)
      assertEquals(t, s:GetThumbTexture())
      s:SetThumbTexture(12345)
      assertEquals(t, s:GetThumbTexture())
      assertEquals(12345, t:GetTexture())
    end,

    Texture = function()
      return {
        AtlasAndTextureState = function()
          if _G.__wowless then
            return
          end
          local t = CreateFrame('Frame'):CreateTexture()
          local states = {
            init = function()
              check1(nil, t:GetAtlas())
              check1(nil, t:GetTexture())
            end,
            atlas = function()
              check1('QuestDaily', t:GetAtlas())
              check1(1121272, t:GetTexture())
            end,
            justtex = function()
              check1(nil, t:GetAtlas())
              check1(1121272, t:GetTexture())
            end,
          }
          local transitions = {
            setatlas = {
              to = 'atlas',
              func = function()
                check1(true, t:SetAtlas('questdaily'))
              end,
            },
            setatlasnil = {
              to = 'init',
              func = function()
                check0(t:SetAtlas(nil))
              end,
            },
            settexture = {
              to = 'justtex',
              func = function()
                check1(true, t:SetTexture('Interface/Minimap/ObjectIconsAtlas'))
              end,
            },
            settexturenil = {
              to = 'init',
              func = function()
                check1(true, t:SetTexture(nil))
              end,
            },
          }
          return G.checkStateMachine(states, transitions, 'init')
        end,
        SetColorTexture = function()
          local colortex = _G.WowlessData.Build.test and 'FileData ID 0' or nil
          local t = CreateFrame('Frame'):CreateTexture()
          assertEquals('BLEND', t:GetBlendMode())
          t:SetColorTexture(0.8, 0.6, 0.4, 0.2)
          assertEquals(colortex, t:GetTexture())
          check4(1, 1, 1, 1, t:GetVertexColor())
          t:SetTexture(136235)
          assertEquals(136235, t:GetTexture())
          t:SetColorTexture(0.8, 0.6, 0.4, 0.2)
          assertEquals(colortex, t:GetTexture())
        end,
        SetDrawLayer = function()
          local t = CreateFrame('Frame'):CreateTexture()
          check2('ARTWORK', 0, t:GetDrawLayer())
          check0(t:SetDrawLayer('ARTWORK', 5))
          check2('ARTWORK', 5, t:GetDrawLayer())
          check0(t:SetDrawLayer('ARTWORK'))
          check2('ARTWORK', 0, t:GetDrawLayer())
        end,
        ['color texture, vertex color, and gradient'] = function()
          local t = CreateFrame('Frame'):CreateTexture()
          local states = {
            init = function()
              check4(1, 1, 1, 1, t:GetVertexColor())
              check1(1, t:GetAlpha())
            end,
            vertex = function()
              check4(0.2, 0.4, 0.6, 0.8, t:GetVertexColor())
              check1(0.8, t:GetAlpha())
            end,
          }
          local transitions = {
            hg = {
              to = 'init',
              func = function()
                local c1 = { r = 1, g = 1, b = 0, a = 1 }
                local c2 = { r = 0, g = 1, b = 1, a = 1 }
                t:SetGradient('HORIZONTAL', c1, c2)
              end,
            },
            vc = {
              to = 'vertex',
              func = function()
                t:SetVertexColor(0.2, 0.4, 0.6, 0.8)
              end,
            },
            vg = {
              to = 'init',
              func = function()
                local c1 = { r = 1, g = 0, b = 0, a = 1 }
                local c2 = { r = 0, g = 1, b = 0, a = 1 }
                t:SetGradient('VERTICAL', c1, c2)
              end,
            },
          }
          return G.checkStateMachine(states, transitions, 'init')
        end,
        masks = function()
          local function check(t, ...)
            local n = select('#', ...)
            check1(n, t:GetNumMaskTextures())
            check1(nil, t:GetMaskTexture(0))
            for i = 1, n do
              check1((select(i, ...)), t:GetMaskTexture(i))
            end
            check1(nil, t:GetMaskTexture(n + 1))
          end
          local f = CreateFrame('Frame')
          local a = f:CreateMaskTexture()
          local b = f:CreateMaskTexture()
          local c = f:CreateMaskTexture()
          local function new(...)
            local t = f:CreateTexture()
            for i = 1, select('#', ...) do
              check0(t:AddMaskTexture((select(i, ...))))
            end
            return t
          end
          local function full(mask)
            local t = new(a, b, c)
            local msg = 'Texture:AddMaskTexture(): Texture already has the maximum number of mask textures (3)'
            check2(false, msg .. '\nLua Taint: ' .. addonName, pcall(t.AddMaskTexture, t, mask))
            check(t, a, b, c)
          end
          return {
            ['add again'] = function()
              check(new(a, b, a), a, b)
            end,
            ['add another frame\'s'] = function()
              local mask = CreateFrame('Frame'):CreateMaskTexture()
              check(new(mask), mask)
            end,
            ['add fourth'] = function()
              full(f:CreateMaskTexture())
            end,
            ['add fourth to named'] = function()
              local t = f:CreateTexture('WowlessFullNamedTexture')
              for _, mask in ipairs({ a, b, c }) do
                t:AddMaskTexture(mask)
              end
              local msg = 'WowlessFullNamedTexture:AddMaskTexture(): '
                .. 'Texture already has the maximum number of mask textures (3)'
              check2(false, msg .. '\nLua Taint: ' .. addonName, pcall(t.AddMaskTexture, t, a))
            end,
            ['add hidden'] = function()
              local mask = f:CreateMaskTexture()
              mask:Hide()
              check(new(mask), mask)
            end,
            ['add in order'] = function()
              check(new(b, a), b, a)
            end,
            ['add present to full'] = function()
              full(a)
            end,
            ['add to two textures'] = function()
              local t = new(a)
              local u = new(a)
              check(t, a)
              check(u, a)
            end,
            ['bad arguments'] = function()
              if _G.__wowless then -- issue #974
                return
              end
              local t = new(a)
              local usage = 'bad argument #2 to \'?\' (%sUsage: %s)'
              local get = 'local mask = self:GetMaskTexture(index)'
              local range = 'outside of expected range 0 to 4294967295 - '
              local wrong = _G.WowlessData.Config.runtime.wrongobjecttypedetail and 'Wrong object type for function - '
                or ''
              local function bad(detail, call, method, arg)
                return function()
                  check2(false, usage:format(detail, call), pcall(t[method], t, arg))
                end
              end
              return {
                ['add nil'] = bad('', 'self:AddMaskTexture(mask)', 'AddMaskTexture', nil),
                ['add texture'] = bad(wrong, 'self:AddMaskTexture(mask)', 'AddMaskTexture', f:CreateTexture()),
                ['get negative'] = bad(range, get, 'GetMaskTexture', -1),
                ['get nil'] = bad('', get, 'GetMaskTexture', nil),
                ['remove nil'] = bad('', 'self:RemoveMaskTexture(mask)', 'RemoveMaskTexture', nil),
                ['remove texture'] = bad(wrong, 'self:RemoveMaskTexture(mask)', 'RemoveMaskTexture', f:CreateTexture()),
              }
            end,
            fresh = function()
              check(new())
            end,
            ['index conversion'] = function()
              local t = new(a, b)
              check1(a, t:GetMaskTexture('1'))
              check1(a, t:GetMaskTexture(0.5))
              check1(a, t:GetMaskTexture(1.5))
            end,
            ['only textures'] = function()
              for _, obj in ipairs({ a, f:CreateLine() }) do
                check4(
                  nil,
                  nil,
                  nil,
                  nil,
                  obj.AddMaskTexture,
                  obj.GetMaskTexture,
                  obj.GetNumMaskTextures,
                  obj.RemoveMaskTexture
                )
              end
            end,
            ['remove absent'] = function()
              local t = new(a)
              check0(t:RemoveMaskTexture(b))
              check(t, a)
            end,
            ['remove and add'] = function()
              local t = new(a, b)
              check0(t:RemoveMaskTexture(a))
              check0(t:AddMaskTexture(a))
              check(t, b, a)
            end,
            ['remove first'] = function()
              local t = new(a, b, c)
              check0(t:RemoveMaskTexture(a))
              check(t, b, c)
            end,
            ['remove middle'] = function()
              local t = new(a, b, c)
              check0(t:RemoveMaskTexture(b))
              check(t, a, c)
            end,
            ['reparent mask'] = function()
              local mask = f:CreateMaskTexture()
              local t = new(mask)
              mask:SetParent(CreateFrame('Frame'))
              check(t, mask)
            end,
            ['set texture'] = function()
              local t = new(a)
              t:SetTexture(nil)
              check(t, a)
            end,
          }
        end,
      }
    end,

    TextureCoordTranslation = function()
      -- The XML name doesn't work from Lua.
      local ag = retn(1, CreateFrame('Frame'):CreateAnimationGroup())
      local tct = retn(1, ag:CreateAnimation('TextureCoordTranslation'))
      return {
        metatable = function()
          local a = retn(1, ag:CreateAnimation('Animation'))
          assertEquals(getmetatable(a), getmetatable(tct))
        end,
        objecttype = function()
          return match(1, 'Animation', tct:GetObjectType())
        end,
      }
    end,
  }
end
