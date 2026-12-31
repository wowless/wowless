local addonName, G, extraArg = ...
local numAddonArgs = select('#', ...)
local assertEquals = _G.assertEquals

local check0 = G.check0
local check1 = G.check1
local check2 = G.check2
local check4 = G.check4
local checkStateMachine = G.checkStateMachine

G.testsuite.sync = function()
  return {
    ['button states'] = function()
      local b = CreateFrame('Button')
      local states = {
        disabled = function()
          assertEquals(false, b:IsEnabled())
          assertEquals('DISABLED', b:GetButtonState())
        end,
        normal = function()
          assertEquals(true, b:IsEnabled())
          assertEquals('NORMAL', b:GetButtonState())
        end,
        pushed = function()
          assertEquals(true, b:IsEnabled())
          assertEquals('PUSHED', b:GetButtonState())
        end,
      }
      local transitions = {
        disable = {
          func = function()
            b:Disable()
          end,
          to = 'disabled',
        },
        enable = {
          edges = {
            disabled = 'normal',
            normal = 'normal',
            pushed = 'pushed',
          },
          func = function()
            b:Enable()
          end,
        },
        error = {
          func = function()
            assertEquals(false, pcall(b.SetButtonState, b, 'bad'))
          end,
          loop = true,
        },
        setEnabledFalse = {
          to = 'disabled',
          func = function()
            b:SetEnabled(false)
          end,
        },
        setEnabledTrue = {
          edges = {
            disabled = 'normal',
            normal = 'normal',
            pushed = 'pushed',
          },
          func = function()
            b:SetEnabled(true)
          end,
        },
        setStateDisabled = {
          to = 'disabled',
          func = function()
            b:SetButtonState('DISABLED')
          end,
        },
        setStateNormal = {
          to = 'normal',
          func = function()
            b:SetButtonState('NORMAL')
          end,
        },
        setStatePushed = {
          to = 'pushed',
          func = function()
            b:SetButtonState('PUSHED')
          end,
        },
      }
      return checkStateMachine(states, transitions, 'normal')
    end,

    ['button clicks'] = function()
      -- Returns a button whose PreClick, OnClick and PostClick log their
      -- arguments, and that log.
      local function logged(objtype)
        local b = CreateFrame(objtype or 'Button')
        local log = {}
        for _, script in ipairs({ 'PreClick', 'OnClick', 'PostClick' }) do
          b:SetScript(script, function(_, button, down)
            table.insert(log, script .. ' ' .. tostring(button) .. ' ' .. tostring(down))
          end)
        end
        return b, log
      end
      local function all(button, down)
        local args = ' ' .. button .. ' ' .. tostring(down)
        return 'PreClick' .. args .. ', OnClick' .. args .. ', PostClick' .. args
      end
      return {
        args = function()
          local b, log = logged()
          check0(b:Click('RightButton', true))
          assertEquals(all('RightButton', true), table.concat(log, ', '))
          check1('NORMAL', b:GetButtonState())
        end,
        checkbutton = function()
          local b = CreateFrame('CheckButton')
          local checked = {}
          for _, script in ipairs({ 'PreClick', 'OnClick', 'PostClick' }) do
            b:SetScript(script, function(self)
              table.insert(checked, script .. ' ' .. tostring(self:GetChecked()))
            end)
          end
          b:Click()
          b:Click()
          assertEquals(
            'PreClick true, OnClick true, PostClick true, PreClick false, OnClick false, PostClick false',
            table.concat(checked, ', ')
          )
          check1(false, b:GetChecked())
        end,
        disabled = function()
          local b, log = logged()
          b:Disable()
          check0(b:Click())
          assertEquals('', table.concat(log, ', '))
          check1('DISABLED', b:GetButtonState())
        end,
        disabledcheckbutton = function()
          local b, log = logged('CheckButton')
          b:Disable()
          b:Click()
          check1(true, b:GetChecked())
          assertEquals('', table.concat(log, ', '))
        end,
        error = function()
          local b, log = logged()
          b:SetScript('PreClick', function()
            table.insert(log, 'PreClick')
            error('preclick error', 0)
          end)
          local errors = {}
          local oldHandler = geterrorhandler()
          seterrorhandler(function(e)
            table.insert(errors, e)
          end)
          b:Click()
          b:Click()
          seterrorhandler(oldHandler)
          local click = 'PreClick, OnClick LeftButton false, PostClick LeftButton false'
          assertEquals(click .. ', ' .. click, table.concat(log, ', '))
          assertEquals('preclick error, preclick error', table.concat(errors, ', '))
        end,
        hidden = function()
          local b, log = logged()
          b:Hide()
          check0(b:Click())
          assertEquals(all('LeftButton', false), table.concat(log, ', '))
        end,
        nested = function()
          local b = CreateFrame('Button')
          local log = {}
          b:SetScript('OnClick', function(self, button)
            table.insert(log, button)
            if button == 'LeftButton' then
              self:Click('RightButton')
            end
          end)
          b:Click()
          assertEquals('LeftButton', table.concat(log, ', '))
        end,
        pushed = function()
          local b, log = logged()
          b:SetButtonState('PUSHED')
          check0(b:Click())
          assertEquals(all('LeftButton', false), table.concat(log, ', '))
          check1('PUSHED', b:GetButtonState())
        end,
        unregistered = function()
          local b, log = logged()
          b:RegisterForClicks('RightButtonDown')
          check0(b:Click())
          assertEquals(all('LeftButton', false), table.concat(log, ', '))
        end,
      }
    end,

    ['button text'] = function()
      local f = CreateFrame('Button')
      local g = CreateFrame('Button')
      local garbage = CreateFrame('Frame')
      local function checkEmpty(b)
        check1(0, b:GetNumRegions())
        check1(nil, b:GetFontString())
        check1(nil, b:GetText())
      end
      local function checkNotEmpty(b)
        local fs = assert(b:GetFontString())
        check1(1, b:GetNumRegions())
        assertEquals(fs, (b:GetRegions()))
        assertEquals(b, fs:GetParent())
        check1('Moo', b:GetText())
        check1('Moo', fs:GetText())
      end
      local states = {
        both = function()
          checkNotEmpty(f)
          checkNotEmpty(g)
        end,
        fstr = function()
          check1(1, f:GetNumRegions())
          check1('FontString', f:GetRegions():GetObjectType())
          check1(nil, f:GetFontString())
          check1(nil, f:GetText())
          checkEmpty(g)
        end,
        ftext = function()
          checkNotEmpty(f)
          checkEmpty(g)
        end,
        gtext = function()
          checkEmpty(f)
          checkNotEmpty(g)
        end,
        reset = function()
          checkEmpty(f)
          checkEmpty(g)
        end,
      }
      local transitions = {
        Reset = {
          to = 'reset',
          func = function()
            local function trash(...)
              for i = 1, select('#', ...) do
                select(i, ...):SetParent(garbage)
              end
            end
            trash(f:GetRegions())
            trash(g:GetRegions())
          end,
        },
        SetFontStringFtoG = {
          edges = {
            ftext = 'gtext',
          },
          func = function()
            check0(g:SetFontString(f:GetFontString()))
          end,
        },
        SetParentGtoF = {
          edges = {
            gtext = 'fstr',
          },
          func = function()
            check0(g:GetFontString():SetParent(f))
          end,
        },
        SetTextF = {
          edges = {
            both = 'both',
            ftext = 'ftext',
            gtext = 'both',
            reset = 'ftext',
          },
          func = function()
            check0(f:SetText('Moo'))
          end,
        },
        SetTextG = {
          edges = {
            both = 'both',
            ftext = 'both',
            gtext = 'gtext',
            reset = 'gtext',
          },
          func = function()
            check0(g:SetText('Moo'))
          end,
        },
      }
      return checkStateMachine(states, transitions, 'reset')
    end,

    ['button textures'] = function()
      return {
        ['disabled checked'] = function()
          local tests = {}
          for _, enabled in ipairs({ false, true }) do
            for _, checked in ipairs({ false, true }) do
              local shown = checked and not enabled
              local function init()
                local b = CreateFrame('CheckButton')
                return b, b:CreateTexture()
              end
              local name = (enabled and 'enabled ' or 'disabled ') .. (checked and 'checked ' or 'unchecked ')
              tests[name .. 'before'] = function()
                local b, t = init()
                b:SetEnabled(enabled)
                b:SetChecked(checked)
                b:SetDisabledCheckedTexture(t)
                assertEquals(shown, t:IsShown())
              end
              tests[name .. 'then checked'] = function()
                local b, t = init()
                b:SetDisabledCheckedTexture(t)
                b:SetEnabled(enabled)
                b:SetChecked(checked)
                assertEquals(shown, t:IsShown())
              end
              tests[name .. 'then enabled'] = function()
                local b, t = init()
                b:SetDisabledCheckedTexture(t)
                b:SetChecked(checked)
                b:SetEnabled(enabled)
                assertEquals(shown, t:IsShown())
              end
            end
          end
          return tests
        end,
        ['draw layers'] = function()
          local cases = {
            CheckButton = {
              CheckedTexture = 'OVERLAY',
              DisabledCheckedTexture = 'OVERLAY',
              DisabledTexture = 'ARTWORK',
              HighlightTexture = 'HIGHLIGHT',
              NormalTexture = 'ARTWORK',
              PushedTexture = 'ARTWORK',
            },
            ColorSelect = {
              ColorValueThumbTexture = 'OVERLAY',
              ColorWheelThumbTexture = 'OVERLAY',
            },
            Slider = {
              ThumbTexture = 'OVERLAY',
            },
          }
          local tests = {}
          for ftype, layers in pairs(cases) do
            for field, layer in pairs(layers) do
              tests[field] = function()
                return {
                  ['from asset'] = function()
                    local f = CreateFrame(ftype)
                    f['Set' .. field](f, 136235)
                    assertEquals(layer, (f['Get' .. field](f):GetDrawLayer()))
                  end,
                  ['from texture'] = function()
                    local f = CreateFrame(ftype)
                    local t = f:CreateTexture()
                    f['Set' .. field](f, t)
                    assertEquals(layer, (t:GetDrawLayer()))
                  end,
                }
              end
            end
          end
          return tests
        end,
        ['parent'] = function()
          local function init()
            local b = CreateFrame('Button')
            local t = b:CreateTexture()
            b:SetNormalTexture(t)
            return b, t, CreateFrame('Frame')
          end
          return {
            ['multiple sets have no effect'] = function()
              local b, t = init()
              b:SetNormalTexture(t)
              assertEquals(1, b:GetNumRegions())
              b:SetPushedTexture(t)
              assertEquals(1, b:GetNumRegions())
              assertEquals(t, b:GetNormalTexture())
              assertEquals(t, b:GetPushedTexture())
            end,
            ['reparent clears'] = function()
              local b, t, f = init()
              t:SetParent(f)
              assertEquals(0, b:GetNumRegions())
              assertEquals(nil, b:GetNormalTexture())
            end,
            ['reset sets parent'] = function()
              local b, t, f = init()
              t:SetParent(f)
              b:SetNormalTexture(t)
              assertEquals(b, t:GetParent())
            end,
            ['reuse texture with name'] = function()
              local b, t = init()
              b:SetNormalTexture(136235)
              assertEquals(1, b:GetNumRegions())
              assertEquals(136235, t:GetTexture())
            end,
            ['round trip clears'] = function()
              local b, t, f = init()
              t:SetParent(f)
              t:SetParent(b)
              assertEquals(1, b:GetNumRegions())
              assertEquals(nil, b:GetNormalTexture())
            end,
            ['second texture coexists with first'] = function()
              local b, t = init()
              local t2 = b:CreateTexture()
              b:SetNormalTexture(t2)
              assertEquals(2, b:GetNumRegions())
              assertEquals(t2, b:GetNormalTexture())
              assertEquals(b, t:GetParent())
            end,
          }
        end,
        ['replaced'] = function()
          local function init(field)
            local b = CreateFrame('Button')
            local t1, t2 = b:CreateTexture(), b:CreateTexture()
            b['Set' .. field](b, t1)
            b['Set' .. field](b, t2)
            return t1, t2
          end
          return {
            HighlightTexture = function()
              local t1, t2 = init('HighlightTexture')
              return {
                ['new layer'] = function()
                  assertEquals('HIGHLIGHT', (t2:GetDrawLayer()))
                end,
                ['new shown'] = function()
                  assertEquals(true, t2:IsShown())
                end,
                ['old layer'] = function()
                  assertEquals('ARTWORK', (t1:GetDrawLayer()))
                end,
                ['old shown'] = function()
                  assertEquals(false, t1:IsShown())
                end,
              }
            end,
            NormalTexture = function()
              local t1, t2 = init('NormalTexture')
              return {
                ['new shown'] = function()
                  assertEquals(true, t2:IsShown())
                end,
                ['old shown'] = function()
                  assertEquals(false, t1:IsShown())
                end,
              }
            end,
          }
        end,
        ['states'] = function()
          local b = CreateFrame('Button')
          assertEquals(nil, b:GetDisabledTexture())
          assertEquals(nil, b:GetHighlightTexture())
          assertEquals(nil, b:GetNormalTexture())
          assertEquals(nil, b:GetPushedTexture())
          local dt = b:CreateTexture()
          assertEquals(0, dt:GetNumPoints())
          dt:Show()
          b:SetDisabledTexture(dt)
          assertEquals(dt, b:GetDisabledTexture())
          assertEquals(false, dt:IsShown())
          assertEquals(2, dt:GetNumPoints())
          local nt = b:CreateTexture()
          assertEquals(0, nt:GetNumPoints())
          nt:Hide()
          b:SetNormalTexture(nt)
          assertEquals(nt, b:GetNormalTexture())
          assertEquals(true, nt:IsShown())
          assertEquals(2, nt:GetNumPoints())
          local pt = b:CreateTexture()
          assertEquals(0, pt:GetNumPoints())
          pt:Show()
          b:SetPushedTexture(pt)
          assertEquals(pt, b:GetPushedTexture())
          assertEquals(false, pt:IsShown())
          assertEquals(2, pt:GetNumPoints())
          local ht = b:CreateTexture()
          assertEquals(0, ht:GetNumPoints())
          ht:Hide()
          assertEquals('ARTWORK', ht:GetDrawLayer())
          b:SetHighlightTexture(ht)
          assertEquals(ht, b:GetHighlightTexture())
          assertEquals(true, ht:IsShown())
          assertEquals('HIGHLIGHT', ht:GetDrawLayer())
          assertEquals(2, ht:GetNumPoints())
          assertEquals(4, b:GetNumRegions())
          local r1, r2, r3, r4 = b:GetRegions()
          assertEquals(dt, r1)
          assertEquals(nt, r2)
          assertEquals(pt, r3)
          assertEquals(ht, r4)
          b:Disable()
          assertEquals(true, dt:IsShown())
          assertEquals(false, nt:IsShown())
          assertEquals(false, pt:IsShown())
          assertEquals(true, ht:IsShown())
          b:SetButtonState('PUSHED')
          assertEquals(false, dt:IsShown())
          assertEquals(false, nt:IsShown())
          assertEquals(true, pt:IsShown())
          assertEquals(true, ht:IsShown())
        end,
      }
    end,
    ['coroutine'] = function()
      local log = {}
      local co = coroutine.create(function()
        table.insert(log, 'b')
        coroutine.yield()
        table.insert(log, 'e')
      end)
      table.insert(log, 'a')
      assert(coroutine.resume(co))
      table.insert(log, 'c')
      assertEquals('suspended', coroutine.status(co))
      table.insert(log, 'd')
      assert(coroutine.resume(co))
      table.insert(log, 'f')
      assertEquals('dead', coroutine.status(co))
      assertEquals('a,b,c,d,e,f', table.concat(log, ','))
    end,

    ['event registration'] = function()
      local f = CreateFrame('Frame')
      local states = {
        both = function()
          check2(true, nil, f:IsEventRegistered('PLAYER_LOGIN'))
          check2(true, nil, f:IsEventRegistered('PLAYER_ENTERING_WORLD'))
          check2(false, nil, f:IsEventRegistered('PLAYER_LOGOUT'))
        end,
        justlogin = function()
          check2(true, nil, f:IsEventRegistered('PLAYER_LOGIN'))
          check2(false, nil, f:IsEventRegistered('PLAYER_ENTERING_WORLD'))
          check2(false, nil, f:IsEventRegistered('PLAYER_LOGOUT'))
        end,
        justpew = function()
          check2(false, nil, f:IsEventRegistered('PLAYER_LOGIN'))
          check2(true, nil, f:IsEventRegistered('PLAYER_ENTERING_WORLD'))
          check2(false, nil, f:IsEventRegistered('PLAYER_LOGOUT'))
        end,
        none = function()
          check2(false, nil, f:IsEventRegistered('PLAYER_LOGIN'))
          check2(false, nil, f:IsEventRegistered('PLAYER_ENTERING_WORLD'))
          check2(false, nil, f:IsEventRegistered('PLAYER_LOGOUT'))
        end,
      }
      local transitions = {
        registerall = {
          func = function()
            check0(f:RegisterAllEvents())
          end,
          loop = true,
        },
        registergarbage = {
          func = function()
            assert(not pcall(function()
              f:RegisterEvent('WOWLESS_NOPE')
            end))
          end,
          loop = true,
        },
        registerloginfailure = {
          edges = {
            both = 'both',
            justlogin = 'justlogin',
          },
          func = function()
            check1(false, f:RegisterEvent('PLAYER_LOGIN'))
          end,
        },
        registerloginsuccess = {
          edges = {
            justpew = 'both',
            none = 'justlogin',
          },
          func = function()
            check1(true, f:RegisterEvent('PLAYER_LOGIN'))
          end,
        },
        registerpewfailure = {
          edges = {
            both = 'both',
            justpew = 'justpew',
          },
          func = function()
            check1(false, f:RegisterEvent('PLAYER_ENTERING_WORLD'))
          end,
        },
        registerpewsuccess = {
          edges = {
            justlogin = 'both',
            none = 'justpew',
          },
          func = function()
            check1(true, f:RegisterEvent('PLAYER_ENTERING_WORLD'))
          end,
        },
        unregisterall = {
          func = function()
            check0(f:UnregisterAllEvents())
          end,
          to = 'none',
        },
        unregistergarbage = {
          func = function()
            assert(not pcall(function()
              f:UnregisterEvent('WOWLESS_NOPE')
            end))
          end,
          loop = true,
        },
        unregisterloginfailure = {
          edges = {
            justpew = 'justpew',
            none = 'none',
          },
          func = function()
            check1(false, f:UnregisterEvent('PLAYER_LOGIN'))
          end,
        },
        unregisterloginsuccess = {
          edges = {
            both = 'justpew',
            justlogin = 'none',
          },
          func = function()
            check1(true, f:UnregisterEvent('PLAYER_LOGIN'))
          end,
        },
        unregisterpewfailure = {
          edges = {
            justlogin = 'justlogin',
            none = 'none',
          },
          func = function()
            check1(false, f:UnregisterEvent('PLAYER_ENTERING_WORLD'))
          end,
        },
        unregisterpewsuccess = {
          edges = {
            both = 'justlogin',
            justpew = 'none',
          },
          func = function()
            check1(true, f:UnregisterEvent('PLAYER_ENTERING_WORLD'))
          end,
        },
      }
      return checkStateMachine(states, transitions, 'none')
    end,

    loading = function()
      return {
        addonName = function()
          assertEquals('Wowless', addonName)
        end,
        addonTable = function()
          assertEquals('table', type(G))
          assertEquals(nil, getmetatable(G))
        end,
        extraArg = function()
          assertEquals(nil, extraArg)
        end,
        numAddonArgs = function()
          assertEquals(2, numAddonArgs)
        end,
      }
    end,

    StatusBar = function()
      local sb = CreateFrame('StatusBar')
      local nilparent = CreateFrame('Frame')
      local function checkSetStatusBarTexture()
        check1(true, sb:SetStatusBarTexture('interface/icons/temp'))
      end
      local states = {
        colorTexture = function()
          local t = assert(sb:GetStatusBarTexture())
          check4(0.8, 0.6, 0.4, 0.2, t:GetVertexColor())
          check4(0.8, 0.6, 0.4, 0.2, sb:GetStatusBarColor())
        end,
        empty = function()
          check1(nil, sb:GetStatusBarTexture())
          check4(1, 1, 1, 1, sb:GetStatusBarColor())
        end,
        resetTexture = function()
          local t = assert(sb:GetStatusBarTexture())
          check4(1, 1, 1, 1, t:GetVertexColor())
          check4(1, 1, 1, 1, sb:GetStatusBarColor())
        end,
      }
      local transitions = {
        SetStatusBarColor = {
          edges = {
            colorTexture = 'colorTexture',
            empty = 'empty',
            resetTexture = 'colorTexture',
          },
          func = function()
            check0(sb:SetStatusBarColor(0.8, 0.6, 0.4, 0.2))
          end,
        },
        SetStatusBarTexture = {
          edges = {
            colorTexture = 'colorTexture',
            empty = 'resetTexture',
            resetTexture = 'resetTexture',
          },
          func = function()
            checkSetStatusBarTexture()
          end,
        },
        SetStatusBarTextureNil = {
          to = 'empty',
          func = function()
            local t = sb:GetStatusBarTexture()
            if t then
              t:SetParent(nilparent)
            end
          end,
        },
      }
      return checkStateMachine(states, transitions, 'empty')
    end,

    ['visible updated on kids before calling any OnShow'] = function()
      local p = CreateFrame('Frame')
      local k1 = CreateFrame('Frame', nil, p)
      local k2 = CreateFrame('Frame', nil, p)
      local log = {}
      local function h(name)
        return function()
          table.insert(
            log,
            table.concat({
              name,
              tostring(p:IsShown()),
              tostring(p:IsVisible()),
              tostring(k1:IsShown()),
              tostring(k1:IsVisible()),
              tostring(k2:IsShown()),
              tostring(k2:IsVisible()),
            }, ',')
          )
        end
      end
      p:SetScript('OnShow', h('parent'))
      k1:SetScript('OnShow', h('kid 1'))
      k2:SetScript('OnShow', h('kid 2'))
      p:Hide()
      p:Show()
      local expected = table.concat({
        'kid 1' .. (',true'):rep(6),
        'kid 2' .. (',true'):rep(6),
        'parent' .. (',true'):rep(6),
      }, '\n')
      assertEquals(expected, table.concat(log, '\n'))
    end,
    ['visible updated on kids before OnShow across three parent-kids'] = function()
      local p = CreateFrame('Frame')
      local m = CreateFrame('Frame', nil, p)
      local k = CreateFrame('Frame', nil, m)
      local log = {}
      local function h(name)
        return function()
          table.insert(
            log,
            table.concat({
              name,
              tostring(p:IsShown()),
              tostring(p:IsVisible()),
              tostring(m:IsShown()),
              tostring(m:IsVisible()),
              tostring(k:IsShown()),
              tostring(k:IsVisible()),
            }, ',')
          )
        end
      end
      p:SetScript('OnShow', h('parent'))
      m:SetScript('OnShow', h('middle'))
      k:SetScript('OnShow', h('kid'))
      p:Hide()
      p:Show()
      local expected = table.concat({
        'kid' .. (',true'):rep(6),
        'middle' .. (',true'):rep(6),
        'parent' .. (',true'):rep(6),
      }, '\n')
      assertEquals(expected, table.concat(log, '\n'))
    end,
    ['OnShow order between frame children and regions, recursively'] = function()
      -- Distinguishes three hypotheses for the OnShow firing order:
      -- creation order (r1, k, m, r2, p); "each node's own regions fire
      -- before its own children, recursively" (r1, k, r2, m, p); and "all
      -- regions anywhere in the subtree fire before any frame descendant"
      -- (r1, r2, k, m, p). k has no region of its own, so its position
      -- relative to m's region r2 is what separates the per-node-recursive
      -- rule from the whole-subtree-grouped one.
      local p = CreateFrame('Frame')
      local r1 = p:CreateTexture()
      local k = CreateFrame('Frame', nil, p)
      local m = CreateFrame('Frame', nil, p)
      local r2 = m:CreateTexture()
      local log = {}
      local function h(name)
        return function()
          table.insert(log, name)
        end
      end
      p:SetScript('OnShow', h('p'))
      r1:SetScript('OnShow', h('r1'))
      k:SetScript('OnShow', h('k'))
      m:SetScript('OnShow', h('m'))
      r2:SetScript('OnShow', h('r2'))
      p:Hide()
      p:Show()
      assertEquals('r1,k,r2,m,p', table.concat(log, ','))
    end,

    ScrollingMessageFrame = function()
      if _G.__wowless and _G.__wowless.lite then
        return
      end
      return {
        mixin = function()
          local m = _G.ScrollingMessageFrameSecureMixin or _G.ScrollingMessageFrameMixin
          return {
            empty = function()
              check1(nil, next(m))
            end,
            fn = function()
              -- The function is uninteresting when invoked this way.
              local fn = m.SetOnTextCopiedCallback
              assertEquals('function', type(fn))
              return {
                isluafunc = function()
                  assertEquals(true, (pcall(coroutine.create, fn)))
                end,
                nowrapping = function()
                  local f = CreateFrame('ScrollingMessageFrame')
                  local arg = function() end
                  fn(f, arg)
                  assertEquals(arg, f.onTextCopiedCallback)
                end,
              }
            end,
            metatable = function()
              return {
                call = function()
                  assertEquals(false, (pcall(m)))
                end,
                index = function()
                  assertEquals(nil, m.wowless)
                  m.wowless = 'moo'
                  assertEquals('moo', m.wowless)
                  check2('wowless', 'moo', next(m))
                  assertEquals(nil, CreateFrame('ScrollingMessageFrame').wowless)
                  m.wowless = nil
                  assertEquals(nil, m.wowless)
                  check1(nil, next(m))
                end,
                overwrite = function()
                  local called
                  local function cb()
                    called = true
                  end
                  m.SetOnTextCopiedCallback = cb
                  assertEquals(cb, m.SetOnTextCopiedCallback)
                  check2('SetOnTextCopiedCallback', cb, next(m))
                  CreateFrame('ScrollingMessageFrame'):SetOnTextCopiedCallback(function() end)
                  assertEquals(nil, called)
                  m.SetOnTextCopiedCallback = nil
                  check1(nil, next(m))
                end,
                type = function()
                  assertEquals('number', type(getmetatable(m)))
                end,
              }
            end,
            type = function()
              assertEquals('table', type(m))
            end,
          }
        end,
        fn = function()
          local f = CreateFrame('ScrollingMessageFrame')
          local fn = f.SetOnTextCopiedCallback
          assertEquals('function', type(fn))
          return {
            notluafunc = function()
              assertEquals(false, (pcall(coroutine.create, fn)))
            end,
            wrapsarg = function()
              local called
              local arg = function()
                called = true
              end
              fn(f, arg)
              local cb = f.onTextCopiedCallback
              assertEquals('function', type(cb))
              return {
                notluafunc = function()
                  assertEquals(false, (pcall(coroutine.create, cb)))
                end,
                notsame = function()
                  assertEquals(false, cb == arg)
                end,
                set = function()
                  assertEquals(false, cb == nil)
                end,
                wrapped = function()
                  called = false
                  cb()
                  assertEquals(true, called)
                end,
              }
            end,
          }
        end,
      }
    end,

    SimpleCheckout = function()
      if _G.__wowless then -- scope to lite, issue #405
        return
      end
      local forbidden = _G.SimpleCheckout
      assertEquals(true, forbidden:IsForbidden())
      local normal = CreateFrame('Checkout')
      return {
        metatable = function()
          assertEquals('Forbidden', getmetatable(forbidden))
        end,
        methods = function()
          local t = {}
          for k, v in pairs(getmetatable(normal).__index) do
            t[k] = function()
              assertEquals(false, forbidden[k] == nil)
              assertEquals(false, forbidden[k] == v)
            end
          end
          return t
        end,
        userdata = function()
          assertEquals('userdata', type(forbidden[0]))
          assertEquals(false, forbidden[0] == normal[0])
        end,
      }
    end,

    WorldFrame = function()
      if not _G.WorldFrame then
        return
      end
      return {
        ['is a normal frame'] = function()
          assertEquals('Frame', _G.WorldFrame:GetObjectType())
          assertEquals(getmetatable(CreateFrame('Frame')), getmetatable(_G.WorldFrame))
        end,
        ['has strata WORLD'] = function()
          assertEquals('WORLD', _G.WorldFrame:GetFrameStrata())
        end,
      }
    end,
  }
end

G.testsuite.errorhandler = function()
  _G.securecallfunction(error, 'WowlessErrorHandler message')
  G.ExpectHandlerError('WowlessErrorHandler message')
end

G.testsuite.loadorder = function()
  local expected = { 'WowlessLoadOrderA', 'WowlessLoadOrderb', 'WowlessLoadOrderC' }
  return G.assertRecursivelyEqual(expected, _G.WowlessLoadOrder)
end

G.testsuite.chunknames = function()
  -- The WowlessChunkNames addon records debugstack(1, 1, 0) from code reached
  -- through TOC entries and XML written in various forms; see its files and
  -- its TOC in CMakeLists.txt.
  -- Each chunk is the bottom of the stack at addon load time, so nothing
  -- follows it (no "..." elision marker).
  local function file(f)
    return ('[Interface/AddOns/WowlessChunkNames/%s]:2: in main chunk\n'):format(f)
  end
  local inline = '[Interface/AddOns/WowlessChunkNames/Xml.xml:<Scripts>]'
  local inlinestr = '[string "Interface/AddOns/WowlessChunkNames/Xml.xml:..."]'
  local expected = {
    toc_backslash = file('Sub/Back.lua'),
    toc_case = file('CASE.LUA'),
    toc_dots = file('Sub/Dots.lua'),
    toc_forwardslash = file('Sub/Fwd.lua'),
    toc_plain = file('WowlessChunkNames.lua'),
    -- One file, loaded by Xml.xml under these two spellings in this order.
    xml_case = {
      '[Interface/AddOns/WowlessChunkNames/XMLCASE.lua]:4: in main chunk\n',
      '[Interface/AddOns/WowlessChunkNames/XmlCase.lua]:4: in main chunk\n',
    },
    xml_dots = file('XmlDots.lua'),
    xml_inline = inline .. ':2: in main chunk\n',
    xml_inline2 = inline .. ':1: in main chunk\n',
    xml_inline_fn = inline .. ':4: in function <' .. inlinestr .. ':3>\n' .. inline .. ':6: in main chunk\n',
    xml_onload = '[*UnknownFile:16_OnLoad]:2: in function <[string "*UnknownFile:16_OnLoad"]:1>\n',
    xml_rootfallback = file('RootOnly.lua'),
    xml_scriptfile = file('XmlScript.lua'),
    xml_sub_inline = '[Interface/AddOns/WowlessChunkNames/Sub/Inc.xml:<Scripts>]:1: in main chunk\n',
    xml_sub_onload = '[*UnknownFile:9_OnLoad]:1: in function <[string "*UnknownFile:9_OnLoad"]:1>\n',
  }
  if _G.__wowless then -- TODO wowless's loader frames sit below each chunk, issue #925
    -- More than one frame sits below each chunk, so debugstack elides
    -- everything after the first frame.
    local function elided(s)
      return s:match('^[^\n]*\n') .. '...'
    end
    for k, v in pairs(expected) do
      if type(v) == 'table' then
        for i, s in ipairs(v) do
          v[i] = elided(s)
        end
      else
        expected[k] = elided(v)
      end
    end
  end
  return G.assertRecursivelyEqual(expected, _G.WowlessChunkNames)
end

-- WowlessBindings declares bindings whose bodies do not compile, a CLICK one
-- (whose body the client compiles but never runs) and a plain one; each error
-- goes to the error handler and is reported as a load message. It then
-- redeclares a binding, which the client reports without compiling the later
-- body.
do
  local click = '[string "CLICK WowlessBindingsB:LeftButton"]:1: \'=\' expected near \'is\''
  local bad = '[string "WOWLESSBINDINGS_BAD"]:2: \'=\' expected near \'is\''
  local again = 'Binding WOWLESSBINDINGS_BODY was attempted to be loaded more than once. '
    .. 'Source: Interface/AddOns/WowlessBindings/Bindings.xml'
  G.ExpectHandlerError(click)
  G.ExpectHandlerError(bad)
  if _G.WowlessData.Config.runtime.scripterror then
    G.ExpectLuaError(click)
    G.ExpectLuaError(bad)
    G.ExpectRuntimeError(again)
  else
    G.ExpectStartupError(click)
    G.ExpectStartupError(bad)
    G.ExpectStartupError(again)
  end
end

if _G.WowlessData.Config.runtime.duplicatefileload then
  for _, e in ipairs({
    { 'Dup.lua', 6 },
    { 'Dup.lua', 6 },
    { 'Sub/Sep.lua', 11 },
    { 'Dot.lua', 13 },
    { 'Slash.lua', 18 },
    { 'Sub/Mid.lua', 20 },
  }) do
    G.ExpectStartupError(
      ('Duplicate File Load Detected. [Interface/AddOns/WowlessRepeatLoad/%s] first loaded at [UnknownFile:%d]'):format(
        e[1],
        e[2]
      )
    )
  end
end

G.testsuite.repeatload = function()
  -- See the WowlessRepeatLoad TOC in CMakeLists.txt. Each file counts its
  -- own runs.
  return G.assertRecursivelyEqual({
    again = 2,
    case = 2,
    dot = 2,
    dup = 4,
    late = 2,
    mid = 2,
    sep = 2,
    slash = 2,
  }, _G.WowlessRepeatLoad)
end

G.testsuite.tocprecedence = function()
  -- Highest precedence first; must stay in sync with tools/toctests.lua.
  -- Each per-product WowlessToc<A><B> addon holds only that product's tocs
  -- for adjacent categories A and B; transitivity covers the rest.
  local precedence = {
    'GameDash',
    'GameUnderscore',
    'AliasDash',
    'AliasUnderscore',
    'FamilyDash',
    'FamilyUnderscore',
    'Bare',
  }
  -- A product without a toc suffix alias has no alias tocs to choose from.
  if not _G.WowlessData.Config.toc.tocsuffixalias then
    local filtered = {}
    for _, category in ipairs(precedence) do
      if category:sub(1, 5) ~= 'Alias' then
        table.insert(filtered, category)
      end
    end
    precedence = filtered
  end
  local tests = {}
  for i = 1, #precedence - 1 do
    local winner = precedence[i]
    local addon = 'WowlessToc' .. winner .. precedence[i + 1]
    tests[addon] = function()
      assertEquals(winner, _G.C_AddOns.GetAddOnMetadata(addon, 'X-TocCategory'))
    end
  end
  return tests
end

G.testsuite.tocnonpositive = function()
  -- WowlessTocNonPositive holds a bare toc plus tocs suffixed with every
  -- gametype token that is not a toc suffix for this product; see
  -- tools/toctests.lua.
  assertEquals('Bare', _G.C_AddOns.GetAddOnMetadata('WowlessTocNonPositive', 'X-TocCategory'))
end

-- Saved as is by a reload during the run, so an empty table always means a
-- finished run without failures.
_G.WowlessTestFailures = { unfinished = 'tests did not finish' }
do
  local syncIter, syncState = G.tests(function()
    return G.testsuite
  end)
  local numSyncTests, asyncCurKey, numAsyncTests, asyncPending = 0, nil, 0, false
  local totalTime, numFrames = 0, 0
  local variablesLoaded = false
  do
    local f = CreateFrame('Frame')
    f:SetScript('OnEvent', function()
      variablesLoaded = true
    end)
    f:RegisterEvent('VARIABLES_LOADED')
  end
  -- Records err in WowlessTestFailures at the nested path of keys.
  local function recordFailure(path, err)
    local t = _G.WowlessTestFailures
    for i = 1, #path - 1 do
      local k = path[i]
      t[k] = t[k] or {}
      t = t[k]
    end
    t[path[#path]] = err
  end
  CreateFrame('Frame'):SetScript('OnUpdate', function(frame, elapsed)
    if not variablesLoaded then
      return
    end
    totalTime = totalTime + elapsed
    numFrames = numFrames + 1
    local ts = debugprofilestop()
    local budgetMillis = elapsed * 1000 / 2
    for scope, err in syncIter, syncState do
      numSyncTests = numSyncTests + 1
      if err then
        recordFailure(scope, err)
      end
      -- Wowless runs a fixed number of frames, so it runs every sync test in
      -- the first frame rather than spreading them by real time.
      if not _G.__wowless and numSyncTests % 100 == 0 and debugprofilestop() - ts >= budgetMillis then
        return
      end
    end
    if not asyncPending then
      local asyncName, asyncFn = next(G.asynctests, asyncCurKey)
      if asyncName == nil then
        frame:SetScript('OnUpdate', nil)
        local errorsKey, errorsDiff, handlerErrors = G.ReportErrors()
        _G.WowlessTestFailures[errorsKey] = errorsDiff
        _G.WowlessTestFailures.errorhandler = handlerErrors
        _G.WowlessTestFailures.unfinished = nil
        local print = DevTools_Dump and print or function() end
        print(('Wowless testing completed in %.1fs (%d frames).'):format(totalTime, numFrames))
        print(('Ran %d sync and %d async tests.'):format(numSyncTests, numAsyncTests))
        if not next(_G.WowlessTestFailures) then
          print('No errors.')
        else
          print('There were errors.')
          local dump = _G.__wowless and _G.__wowless.dump or DevTools_Dump
          dump(_G.WowlessTestFailures)
        end
      else
        asyncCurKey = asyncName
        numAsyncTests = numAsyncTests + 1
        asyncPending = true
        asyncFn(function(check)
          asyncPending = false
          -- Like a sync test, a check may return a table of sub-tests.
          for scope, err in G.tests(check) do
            if err then
              recordFailure({ 'async', asyncName, unpack(scope) }, err)
            end
          end
        end)
      end
    end
  end)
end

do
  local saver = CreateFrame('Frame')
  saver:RegisterEvent('ADDON_LOADED')
  saver:SetScript('OnEvent', function(_, _, name)
    if name == addonName then
      _G.WowlessLastTestFailures = _G.WowlessTestFailures
    end
  end)
end
