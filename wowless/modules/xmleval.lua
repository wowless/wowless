local hlist = require('wowless.hlist')
local path = require('path')
local util = require('wowless.util')
local mixin = util.mixin
local readFile = util.readfile

return function(
  bindings,
  cstubs,
  datalua,
  envmodule,
  errorhandler,
  imports,
  intrinsics,
  log,
  loglevel,
  points,
  scripterrorqueue,
  scripts,
  security,
  templates,
  uiobjects,
  uiobjecttypes,
  vfs,
  visibility,
  warningqueue,
  xml
)
  local genv = envmodule.genv
  local secureenv = envmodule.secureenv
  local scripterror = datalua.config.runtime.scripterror
  local QueueLuaError = scripterror and scripterrorqueue.QueueLuaError or warningqueue.QueueWarning
  local QueueRuntimeError = scripterror and scripterrorqueue.QueueRuntimeError or warningqueue.QueueWarning

  -- On the LUA_WARNING model, every operation that evaluates XML (an
  -- on-demand LoadAddOn, startup loading, CreateFrame and the like) collects
  -- the messages it raises and reports them when it finishes, so a nested
  -- operation reports before the one it runs in (client-verified). current
  -- is the innermost running operation's list; each operation's saved outer
  -- list lives in its own RunOperation frame. On the SCRIPT_ERROR model,
  -- messages are reported as they are raised.
  local current

  local function finishOperation(outer, mine, success, ...)
    current = outer
    for _, msg in ipairs(mine) do
      QueueRuntimeError(msg)
    end
    if not success then
      error((...), 0)
    end
    return ...
  end

  -- Runs fn as an operation and returns its results.
  local function RunOperation(fn, ...)
    local outer = current
    local mine = {}
    current = mine
    return finishOperation(outer, mine, pcall(fn, ...))
  end

  -- The client does not raise this kind of error while evaluating XML. It
  -- stays pending, at index 1 here, until an API that checks for one raises
  -- it, even if that API has nothing to do with the XML. UI object methods
  -- check as they return, in wowless_call_method; CreateFrame does not check
  -- (client-verified).
  -- TODO raise it from documented functions other than LoadAddOn
  local pendingErrors = {}

  local function RaisePendingError(prefix)
    local err = pendingErrors[1]
    if err then
      pendingErrors[1] = nil
      error(prefix .. err, 0)
    end
  end

  -- Reports msg as part of the running operation; on the SCRIPT_ERROR
  -- model, queue reports it now with its error type.
  local function reportOperationError(queue, msg)
    assert(current, 'wowless bug: message raised outside an operation')
    if scripterror then
      queue(msg)
    else
      table.insert(current, msg)
    end
  end

  local function QueueOperationError(msg)
    reportOperationError(QueueRuntimeError, msg)
  end

  local function QueueOperationLuaError(msg)
    reportOperationError(QueueLuaError, msg)
  end

  -- The client reports a missing mixin and carries on.
  local function reportBadMixin(obj, key)
    QueueOperationError(('%s: Has bad mixin: %s'):format(uiobjects.GetDebugName(obj), key))
  end

  local brokenScript = scripts.brokenScript
  local parseXml = xml
  local securemixins = {}
  local xmlimpls = datalua.xmlimpls
  local xmlranks = datalua.xmlranks

  local ParentSub = uiobjects.ParentSub
  local DoSetParent = uiobjects.DoSetParent
  local GetDebugName = uiobjects.GetDebugName
  local userdata = uiobjects.userdata
  local InheritsFrom = uiobjecttypes.InheritsFrom
  local IsVisible = visibility.IsVisible
  local RunScript = scripts.RunScript
  local new = cstubs.new
  local frames = hlist()
  local nextid = (function()
    local n = 0
    return function()
      n = n + 1
      return n
    end
  end)()

  -- Assigned below; forward-declared here since CreateUIObject needs it.
  local evalTemplates

  -- Lists template after the templates it inherits.
  local function addTemplates(list, template)
    for _, inh in ipairs(template.inherits or {}) do
      addTemplates(list, templates.GetTemplateOrThrow(inh))
    end
    table.insert(list, template)
  end

  local function flattenTemplates(tmpls)
    local list = {}
    for _, template in ipairs(tmpls) do
      addTemplates(list, template)
    end
    return list
  end

  -- The parent that the last parent= in tmpls names, or else default.
  local function resolveParent(tmpls, default)
    for i = #tmpls, 1, -1 do
      local ctx, value = tmpls[i].ctx, tmpls[i].elem.attr.parent
      if value then
        local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
        local parent = env[value]
        return parent and uiobjects.UserData(parent)
      end
    end
    return default
  end

  local function CreateUIObject(typename, objnamearg, parent, addonEnv, tmplsarg, id, layer, sublevel)
    local objtype = uiobjecttypes.GetOrThrow(typename)
    local tmpls = flattenTemplates(tmplsarg or {})
    local regid = nextid()
    local objp = new(regid, objtype.ctype)
    local obj = setmetatable({ [0] = objp }, objtype.sandboxMT)
    local ud = objtype.constructor()
    ud[1] = objp
    ud.luarep = obj
    ud.forbiddenrep = setmetatable({ [0] = objp }, objtype.sandboxMT)
    ud.type = typename
    userdata[regid] = ud
    setmetatable(ud, objtype.hostMT)
    if InheritsFrom(typename, 'frame') then
      parent = resolveParent(tmpls, parent)
      frames:insert(ud)
    end
    DoSetParent(ud, parent)
    if (layer or sublevel) and ud.SetDrawLayer then
      ud:SetDrawLayer(layer or ud.layer, sublevel or ud.sublevel)
    end
    local objname
    if type(objnamearg) == 'string' then
      objname = ParentSub(objnamearg, parent)
    elseif type(objnamearg) == 'number' then
      objname = tostring(objnamearg)
    end
    log(3, 'creating %s%s', objtype.name, objname and (' named ' .. objname) or '')
    if objname then
      ud.name = objname
      if genv[objname] then
        log(3, 'overwriting global ' .. objname)
      end
      genv[objname] = obj
      secureenv[objname] = obj
      if addonEnv then
        addonEnv[objname] = obj
      end
    end
    evalTemplates(tmpls, ud)
    if id then
      ud:SetID(id)
    end
    if loglevel >= 3 then
      log(3, 'running load scripts on %s named %s', objtype.name, GetDebugName(ud))
    end
    RunScript(ud, 'OnLoad')
    if IsVisible(ud) then
      RunScript(ud, 'OnShow')
    end
    return ud
  end

  local function parseTypedValue(ty, value)
    ty = ty and string.lower(ty) or nil
    if ty == 'number' then
      return tonumber(value) or 0
    end
    if ty == 'global' then
      local t = genv
      for part in value:gmatch('[^.]+') do
        if type(t) ~= 'table' then
          log(1, 'warning: cannot find %q in _G', value)
          return nil
        end
        t = t[part]
      end
      return t
    end
    if ty == 'boolean' then
      if value == 'true' then
        return true
      end
      local n = tonumber(value)
      return n ~= nil and n ~= 0
    end
    if ty and ty ~= 'string' then
      log(1, 'warning: bogus keyvalue/attribute type %q', ty)
    end
    return value
  end

  local function getXY(e)
    if e then
      local dim = e.kids[#e.kids]
      local x = e.attr.x or (dim and dim.attr.x) or nil
      local y = e.attr.y or (dim and dim.attr.y) or nil
      return x, y
    end
  end

  local function getInsets(e)
    local kid = e.kids[#e.kids]
    local function v(k)
      return e.attr[k] or (kid and kid.attr[k])
    end
    return v('left'), v('right'), v('top'), v('bottom')
  end

  -- taint is nil for code from signed addons, else the taint to load it with.
  -- Returns nil and the error message if str does not compile.
  local function loadstr(str, chunkname, taint)
    local _, fn, err = security.CallSandboxAs(taint, loadstring_untainted, str, chunkname)
    return fn, err
  end

  local function getColor(e)
    local name = e.attr.name or e.attr.color
    if not name then
      return e.attr.r or 0, e.attr.g or 0, e.attr.b or 0, e.attr.a or 1
    end
    local color = genv[name]
    if color then
      return color.r, color.g, color.b, color.a
    end
    log(1, 'unknown color %q', name) -- issue #303 for why we warn instead of error
    return 0, 0, 0, 1
  end

  -- Compiles a chunk, to run in the secure environment if useSecureEnv.
  -- Returns nil and the error message if str does not compile.
  local function compile(chunkname, str, useSecureEnv, taint)
    local fn, err = loadstr(str, chunkname, taint)
    if not fn then
      return nil, err
    end
    if useSecureEnv then
      setfenv(fn, secureenv)
    end
    return fn
  end

  local scriptCache = {}

  local function precacheScriptText(script, obj, env, taint)
    if not scripts.HasScript(obj, script.type) then
      return
    end
    if script.attr['function'] or script.attr.method then
      return
    end
    scriptCache[env] = scriptCache[env] or {}
    if scriptCache[env][script] ~= nil then
      if scriptCache[env][script] == brokenScript then
        -- The client warns each later object that uses script text that did
        -- not compile.
        local fmt = '%s %s: Attempt to reuse function 0 with different environment'
        QueueOperationError(fmt:format(uiobjecttypes.GetObjectType(obj), GetDebugName(obj)))
      end
      return
    end
    local fn
    if script.text then
      local args = xmlimpls[string.lower(script.type)].tag.script.args or 'self, ...'
      -- Line numbers count from the script text, without leading whitespace.
      local fnstr = 'return function(' .. args .. ') ' .. script.text:match('^%s*(.*)$') .. ' end'
      -- The client names script handler chunks this way, without the file.
      local chunkname = ('*UnknownFile:%d_%s'):format(script.line, script.name)
      local outfn, err = loadstr(fnstr, chunkname, taint)
      if not outfn then
        -- The client reports script text that does not compile once, when
        -- an object first uses it, to the error handler and as a Lua error.
        errorhandler.ReportError(taint, err)
        QueueOperationLuaError(err)
        scriptCache[env][script] = brokenScript
        return
      end
      local success, ret = security.CallSandbox(outfn)
      assert(success)
      fn = setfenv(ret, env)
    end
    -- false, not nil, distinguishes "precached, no function" from "never precached".
    scriptCache[env][script] = fn or false
  end

  local function bindScript(script, obj, env, intrinsic, taint)
    if not scripts.HasScript(obj, script.type) then
      local prefix = datalua.config.runtime.bareScriptWarning and '' or 'Frame '
      local fmt = prefix .. '%s: Unknown script element %s'
      QueueRuntimeError(fmt:format(uiobjecttypes.GetObjectType(obj), script.name))
      return
    end
    local target = script.attr.targetpartition
    if target == 'FORBIDDEN' and taint then
      local fmt = '%s: Cannot assign script handler for \'%s\' (execution tainted by %s)'
      QueueOperationError(fmt:format(uiobjects.GetDebugName(obj), script.type:lower(), taint))
      return
    end
    assert(target ~= 'FORBIDDEN' or script.attr.method, 'unsupported: forbidden script without method')
    local fn
    if script.attr['function'] then
      local fnattr = script.attr['function']
      fn = env[fnattr]
      if not fn then
        log(2, 'unknown script function %q on %q', fnattr, obj:GetDebugName())
      end
    elseif script.attr.method then
      local mattr = script.attr.method
      if target ~= 'FORBIDDEN' then
        fn = obj.luarep[mattr]
      end
      if not fn and target ~= 'PUBLIC' and obj.forbiddenrep[mattr] then
        local ffn = obj.forbiddenrep[mattr]
        fn = function(_, ...)
          return ffn(obj.forbiddenrep, ...)
        end
        setfenv(fn, env)
      end
      if not fn then
        log(2, 'unknown script method %q on %q', mattr, obj:GetDebugName())
      end
    else
      local cached = scriptCache[env] and scriptCache[env][script]
      assert(cached ~= nil, 'wowless bug: script text not precached')
      fn = cached or nil
    end
    local old = obj.scripts[1][script.type:lower()]
    if old and fn and script.attr.inherit then
      local bfn = fn
      if script.attr.inherit == 'prepend' then
        fn = function(...)
          old(...)
          bfn(...)
        end
      elseif script.attr.inherit == 'append' then
        fn = function(...)
          bfn(...)
          old(...)
        end
      else
        error('invalid inherit tag on script')
      end
      setfenv(fn, env)
    end
    assert(not script.attr.intrinsicorder or intrinsic, 'intrinsicOrder on non-intrinsic')
    local bindingType = 1
    if script.attr.intrinsicorder == 'precall' then
      bindingType = 0
    elseif script.attr.intrinsicorder == 'postcall' then
      bindingType = 2
    elseif script.attr.intrinsicorder then
      error('invalid intrinsicOrder tag on script')
    elseif intrinsic then
      bindingType = 0
    end
    scripts.SetScriptWithBindingType(obj, script.type, bindingType, fn)
  end

  local parentMatch = '^$[pP][aA][rR][eE][nN][tT]'

  -- Returns the last object key reaches, stopping before avoid, if given.
  -- Tainted code can't find keys on the forbidden side.
  local function navigate(ctx, obj, key, avoid)
    for p in key:gmatch('([^.]+)') do
      local step
      if p:match(parentMatch) then
        step = obj.parent
      else
        local v = obj.luarep[p] or not ctx.taint and obj.forbiddenrep[p]
        step = v and uiobjects.UserData(v)
      end
      if not step or step == avoid then
        log(1, 'invalid relativeKey %q', key)
        return obj
      end
      obj = step
    end
    return obj
  end

  -- A real client only prefixes this with a file:line when the
  -- enableSourceLocationLookup cvar is on. The addon forces it off
  -- (init.lua) so both sides can just compare bare messages.
  local function anchorWarning(parent, reason, value)
    QueueOperationError(('%s: %s: %s'):format(parent.name or 'Unknown', reason, value))
  end

  local xmllang = {
    -- TODO wire up AddAccessRestrictions once something depends on it; for
    -- now this just keeps the tag from being flagged as unimplemented.
    accessrestrictions = function() end,
    anchor = function(ctx, anchor, parent)
      local point = anchor.attr.point or 'TOPLEFT'
      local relativeTo
      if anchor.attr.relativeto then
        relativeTo = genv[ParentSub(anchor.attr.relativeto, parent.parent)]
        relativeTo = relativeTo and uiobjects.UserData(relativeTo)
        if not relativeTo then
          return anchorWarning(parent, 'Couldn\'t find relative frame', anchor.attr.relativeto)
        elseif relativeTo == parent then
          return anchorWarning(parent, 'anchored to itself', anchor.attr.relativeto)
        end
      elseif anchor.attr.relativekey then
        if not anchor.attr.relativekey:match(parentMatch) then
          return anchorWarning(parent, 'anchored to itself', anchor.attr.relativekey)
        end
        -- The client anchors to the last object it reached.
        relativeTo = navigate(ctx, parent, anchor.attr.relativekey, parent)
        if relativeTo == parent then
          relativeTo = parent.parent
        end
      else
        relativeTo = parent.parent
      end
      local relativePoint = anchor.attr.relativepoint or point
      local offsetX, offsetY = getXY(anchor.kids[#anchor.kids])
      local x = anchor.attr.x or offsetX or 0
      local y = anchor.attr.y or offsetY or 0
      points.SetPointInternal(parent, point:upper(), relativeTo, relativePoint:upper(), x, y)
    end,
    attribute = function(_, e, parent)
      -- TODO share code with SetAttribute somehow
      local a = e.attr
      parent.attributes[a.name] = { value = parseTypedValue(a.type, a.value) }
    end,
    barcolor = function(_, e, parent)
      parent:SetStatusBarColor(getColor(e))
    end,
    blingtexture = function(_, e, parent)
      parent:SetBlingTexture(e.attr.file or '', getColor(e))
    end,
    color = function(_, e, parent)
      local r, g, b, a = getColor(e)
      if uiobjecttypes.InheritsFrom(parent.type, 'texturebase') then
        parent:SetColorTexture(r, g, b, a)
      elseif uiobjecttypes.InheritsFrom(parent.type, 'fontinstance') then
        parent:SetTextColor(r, g, b, a)
      elseif uiobjecttypes.InheritsFrom(parent.type, 'statusbar') then
        parent:SetStatusBarColor(r, g, b, a)
      else
        error('cannot apply color to ' .. parent.type)
      end
    end,
    edgetexture = function(_, e, parent)
      parent:SetEdgeTexture(e.attr.file or '', getColor(e))
    end,
    fontheight = function(_, e, parent)
      local name, _, flags = parent:GetFont()
      parent:SetFont(name, e.kids[#e.kids].attr.val, flags)
    end,
    -- TODO wire up AddForbiddenAspects once something depends on it; for
    -- now this just keeps the tag from being flagged as unrecognized.
    forbiddenaspects = function() end,
    gradient = function(_, e, parent)
      local minColor, maxColor
      for _, kid in ipairs(e.kids) do
        if kid.type == 'mincolor' then
          minColor = kid
        elseif kid.type == 'maxcolor' then
          maxColor = kid
        end
      end
      if minColor and maxColor then
        local minR, minG, minB, minA = getColor(minColor)
        local maxR, maxG, maxB, maxA = getColor(maxColor)
        local min = { r = minR, g = minG, b = minB, a = minA }
        local max = { r = maxR, g = maxG, b = maxB, a = maxA }
        parent:SetGradient(e.attr.orientation, min, max)
      end
    end,
    highlightcolor = function(_, e, parent)
      parent:SetHighlightColor(getColor(e))
    end,
    hitrectinsets = function(_, e, parent)
      parent:SetHitRectInsets(getInsets(e))
    end,
    keyvalue = function(ctx, e, parent)
      local obj = ctx.useForbiddenObjectTable and parent.forbiddenrep or parent.luarep
      local a = e.attr
      obj[a.key] = parseTypedValue(a.type, a.value)
    end,
    maskedtexture = function(ctx, e, parent)
      local childkey, target = e.attr.childkey, e.attr.target
      if target then
        -- The client ignores childKey, and hasn't found any target we've tried.
        local fmt = 'Texture %s: Can\'t find texture to be masked %s'
        QueueOperationError(fmt:format(GetDebugName(parent), target))
        return
      elseif not childkey then
        return
      end
      -- The client masks the last object it reached.
      local t = navigate(ctx, parent.parent, childkey)
      if t:IsObjectType('texture') then
        if t:GetNumMaskTextures() == 3 then
          local taint = ctx.taint and '\nLua Taint: ' .. ctx.taint or ''
          pendingErrors[1] = 'Texture already has the maximum number of mask textures (3)' .. taint
        else
          t:AddMaskTexture(parent)
        end
      elseif not t:IsObjectType('masktexture') then
        local fmt = 'Texture %s: Can\'t find child texture to be masked %s'
        QueueOperationError(fmt:format(GetDebugName(parent), childkey))
      end
    end,
    maxresize = function(_, e, parent)
      -- TODO fix for dragonflight
      if parent.SetMaxResize then
        parent:SetMaxResize(getXY(e.kids[#e.kids]))
      end
    end,
    minresize = function(_, e, parent)
      -- TODO fix for dragonflight
      if parent.SetMinResize then
        parent:SetMinResize(getXY(e.kids[#e.kids]))
      end
    end,
    mixin = function(ctx, e, parent)
      local a = e.attr
      local target = a.targetpartition or ctx.useForbiddenObjectTable and 'FORBIDDEN' or 'PUBLIC'
      local m
      if not a.source then
        assert(target == 'PUBLIC', target)
        local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
        m = assert(env[a.key], a.key)
      elseif a.source == 'SECURE' then
        -- An unsigned addon can't get any mixin from the secure environment.
        if ctx.taint then
          reportBadMixin(parent, a.key)
          return
        end
        assert(ctx.useForbiddenObjectTable)
        m = assert(secureenv[a.key], a.key)
      elseif a.source == 'LOCAL' then
        assert(ctx.addonEnv, 'unsupported: mixin source local without a local table')
        m = ctx.addonEnv[a.key]
        if m == nil then
          reportBadMixin(parent, a.key)
          return
        end
      else
        error('unexpected mixin source ' .. a.source)
      end
      if a.securedelegates then
        assert(target == 'PUBLIC', target)
        assert(a.inboundpartition == 'FORBIDDEN', a.inboundpartition)
        -- TODO reject access to the forbidden table from tainted delegates
        local f = parent.forbiddenrep
        for k, v in pairs(m) do
          parent.luarep[k] = debug.newsecurefunction(function(_, ...)
            return v(f, ...)
          end)
        end
      elseif target == 'FORBIDDEN' and ctx.taint then
        local fmt = '%s: Lua error occurred while processing mixin \'%s\': attempted to perform indexed assignment on'
          .. ' a table that cannot be accessed while tainted (execution tainted by \'%s\')'
        QueueOperationError(fmt:format(uiobjects.GetDebugName(parent), a.key, ctx.taint))
      else
        mixin(target == 'FORBIDDEN' and parent.forbiddenrep or parent.luarep, m)
      end
    end,
    modifiedclick = function()
      -- TODO support modified clicks
    end,
    origin = function(_, e, parent)
      if e.attr.point then
        local x, y = getXY(e)
        parent:SetOrigin(e.attr.point, x or 0, y or 0)
      end
    end,
    pushedtextoffset = function(_, e, parent)
      parent:SetPushedTextOffset(getXY(e))
    end,
    shadow = function(_, e, parent)
      local color, offset
      for _, kid in ipairs(e.kids) do
        if kid.type == 'color' then
          color = kid
        elseif kid.type == 'offset' then
          offset = kid
        end
      end
      if color then
        parent:SetShadowColor(getColor(color))
      end
      if offset then
        parent:SetShadowOffset(getXY(offset))
      end
    end,
    size = function(_, e, parent)
      local x, y = getXY(e)
      if x then
        parent:SetWidth(x)
      end
      if y then
        parent:SetHeight(y)
      end
    end,
    swipetexture = function(_, e, parent)
      parent:SetSwipeTexture(e.attr.file or '', getColor(e))
    end,
    texcoords = function(_, e, parent)
      local rect = e.kids[#e.kids]
      if rect then
        local x = rect.attr
        parent:SetTexCoord(
          x.ulx or 0,
          x.uly or 0,
          x.llx or 0,
          x.lly or 1,
          x.urx or 1,
          x.ury or 0,
          x.lrx or 1,
          x.lry or 1
        )
      else
        local x = e.attr
        parent:SetTexCoord(x.left or 0, x.right or 1, x.top or 0, x.bottom or 1)
      end
    end,
    textinsets = function(_, e, parent)
      parent:SetTextInsets(getInsets(e))
    end,
    viewinsets = function(_, e, parent)
      parent:SetViewInsets(getInsets(e))
    end,
  }

  local xmlattrlang = {
    hidden = function(_, obj, value)
      obj.shown = not value
    end,
    mixin = function(ctx, obj, value)
      local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
      for _, m in ipairs(value) do
        if env[m] == nil then
          reportBadMixin(obj, m)
        else
          mixin(obj.luarep, env[m])
        end
      end
    end,
    parentarray = function(_, obj, value)
      local p = obj.parent
      if p then
        p = p.luarep
        p[value] = p[value] or {}
        table.insert(p[value], obj.luarep)
      end
    end,
    securemixin = function(ctx, obj, value)
      local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
      for _, m in ipairs(value) do
        local mv = env[m]
        local sm = securemixins[mv]
        if not sm then
          local vv = {}
          for k, v in pairs(mv) do
            vv[k] = v
            mv[k] = nil
          end
          setmetatable(mv, {
            __index = vv,
            __metatable = 0,
          })
          sm = {}
          for k, v in pairs(vv) do
            sm[k] = type(v) == 'function' and debug.newsecurefunction(v) or v
          end
          securemixins[mv] = sm
        end
        mixin(obj.luarep, sm)
      end
    end,
    setallpoints = function(_, obj, value)
      if value and not obj:IsObjectType('texturebase') then
        points.SetAllPointsInternal(obj, obj.parent)
      end
    end,
  }

  -- Not in xmlattrlang because it depends on two attributes.
  local function setParentKey(ctx, e, obj)
    local p = obj.parent
    if p then
      local key = e.attr.parentkey
      local partition = e.attr.parentpartition or ctx.useForbiddenObjectTable and 'FORBIDDEN' or 'PUBLIC'
      local forbidden = partition == 'FORBIDDEN'
      if forbidden and ctx.taint then
        local fmt = '%s: Cannot assign to parent key \'%s\' (parent object table is inaccessible from this context)'
        QueueOperationError(fmt:format(uiobjects.GetDebugName(obj), key))
        return
      end
      local rep = forbidden and p.forbiddenrep or p.luarep
      rep[key] = obj.luarep
    end
  end

  local loadElement
  local LoadFile

  local function processAttr(ctx, attr, obj, v)
    if attr.impl == 'internal' then
      xmlattrlang[attr.name](ctx, obj, v)
    elseif attr.impl == 'loadfile' then
      LoadFile(
        ctx.addonName,
        ctx.addonEnv,
        ctx.addonRoot,
        ctx.useSecureEnv,
        ctx.taint,
        ctx.dir,
        v,
        ctx.addonRoot,
        ctx.scriptsOnly
      )
    elseif attr.impl.scope then
      local scope = attr.impl.scope
      return scope.secureonly and ctx.taint and {} or { [scope.name] = v }
    elseif attr.impl.method then
      local fn = assert(obj[attr.impl.method], attr.impl.method)
      if type(v) == 'table' then -- stringlist
        fn(obj, unpack(v))
      else
        fn(obj, v)
      end
    elseif attr.impl.field then
      obj[attr.impl.field] = v
    else
      error('invalid attribute impl for ' .. attr.name)
    end
  end

  local function implUiobjectType(e)
    local entry = xmlimpls[e.type] and xmlimpls[e.type].tag
    return type(entry) == 'table' and entry.uiobject and string.lower(entry.uiobject) or nil
  end

  local function implUnknownType(e)
    return xmlimpls[e.type] and xmlimpls[e.type].tag == 'unknowntype'
  end

  local function loadElements(ctx, t, parent)
    for _, v in ipairs(t) do
      loadElement(ctx, v, parent)
    end
  end

  local function bindScripts(ctx, e, obj)
    local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
    for _, script in ipairs(e.kids) do
      bindScript(script, obj, env, ctx.intrinsic, ctx.taint)
    end
  end

  -- The steps of evaluating an element against a type of object, by rank and
  -- then in document order: attributes by name and then children as written.
  -- A step is either an attribute's xmlimpls entry or a child element.
  local function getSteps(e, objtype)
    local steps = {}
    local function add(rank, step)
      steps[rank] = steps[rank] or {}
      table.insert(steps[rank], step)
    end
    local attrs = xmlimpls[objtype].attrs
    local names = {}
    for k in pairs(e.attr) do
      if attrs[k] then
        table.insert(names, k)
      end
    end
    table.sort(names)
    for _, k in ipairs(names) do
      add(attrs[k].rank, attrs[k])
    end
    for _, kid in ipairs(e.kids) do
      local kidtype = string.lower(kid.type)
      add(xmlimpls[kidtype].rank, kid)
      if kidtype == 'scripts' then
        add(xmlranks.scripts, kid)
      end
    end
    return steps
  end

  -- Takes the result of flattenTemplates.
  function evalTemplates(tmpls, obj)
    local steps = {}
    for i, template in ipairs(tmpls) do
      steps[i] = getSteps(template.elem, obj.type)
    end
    for rank = 0, xmlranks.last do
      for i, template in ipairs(tmpls) do
        local ctx, e = template.ctx, template.elem
        for _, step in ipairs(steps[i][rank] or {}) do
          if step.name == 'parentkey' then
            setParentKey(ctx, e, obj)
          elseif step.impl then
            processAttr(ctx, step, obj, e.attr[step.name])
          elseif rank == xmlranks.scripts then
            bindScripts(ctx, step, obj)
          else
            local kidctx = ctx.ignoreVirtual and ctx or mixin({}, ctx, { ignoreVirtual = true })
            loadElement(kidctx, step, obj)
          end
        end
      end
    end
    if #tmpls > 0 then
      -- Implicit setpoint hack for fontstrings.
      if obj:IsObjectType('fontstring') and obj:GetNumPoints() == 0 then
        -- Conveniently the JustifyHorizontal names match FramePoint.
        points.SetPointInternal(obj, obj.justifyh, obj.parent, obj.justifyh, 0, 0)
      end
      -- Implicit setallpoints hack for textures.
      if obj:IsObjectType('texture') and obj:GetNumPoints() == 0 then
        points.SetAllPointsInternal(obj, obj.parent)
      end
    end
  end

  function loadElement(ctx, e, parent)
    local ltype = string.lower(e.type)
    local intrinsicEntry = intrinsics.Get(ltype)
    local implBasetype = implUiobjectType(e)
    local unknownType = implUnknownType(e)
    -- e.type dispatches to either a declared uiobject-creating tag (impl.uiobject
    -- in xml.yaml) or a previously-registered intrinsic (same name namespace).
    if implBasetype or intrinsicEntry or unknownType then
      ctx = not e.attr.intrinsic and ctx or mixin({}, ctx, { intrinsic = true })
      local template = {
        ctx = ctx,
        elem = e,
        inherits = e.attr.inherits,
        name = e.attr.name,
        type = e.type,
      }
      local virtual = e.attr.virtual
      if e.attr.intrinsic then
        assert(virtual ~= false, 'intrinsics cannot be explicitly non-virtual: ' .. e.type)
        assert(e.attr.name, 'cannot create anonymous intrinsic')
        local basetype = intrinsicEntry and intrinsicEntry.basetype or implBasetype
        uiobjecttypes.GetOrThrow(basetype) -- validate basetype exists
        intrinsics.Add(e.attr.name, basetype, template, intrinsicEntry ~= nil)
      else
        if (ltype == 'font' and e.attr.name) or (virtual and not ctx.ignoreVirtual) then
          assert(e.attr.name, 'cannot create anonymous template')
          templates.SetTemplate(e.attr.name, template)
        end
        if ltype == 'font' or (not virtual or ctx.ignoreVirtual) then
          -- issue #116: a real client parses a tag for an intrinsic of an
          -- intrinsic fine, but refuses to instantiate it, the same way it
          -- warns on an unknown frame type.
          if intrinsicEntry and intrinsicEntry.nested then
            QueueOperationError('Unknown frame type: ' .. intrinsicEntry.displayName)
            return nil
          end
          -- issue #863: this tag parses (structurally valid per xml.yaml)
          -- but has no genuine backing uiobject on this product; a real
          -- client refuses to instantiate it, the same way it does an
          -- unknown frame type passed to CreateFrame.
          if unknownType then
            QueueOperationError('Unknown frame type: ' .. e.name)
            return nil
          end
          local name = e.attr.name
          if virtual and ctx.ignoreVirtual then
            log(1, 'ignoring virtual on %s', tostring(name))
          end
          local basetype = intrinsicEntry and intrinsicEntry.basetype or implBasetype
          local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
          local tmpls = intrinsicEntry and { intrinsicEntry.template, template } or { template }
          local objParent = uiobjecttypes.InheritsFrom(basetype, 'parentedobjectbase') and parent or nil
          local obj = CreateUIObject(basetype, name, objParent, env, tmpls, nil, ctx.layer, ctx.sublevel)
          if ltype == 'worldframe' then
            -- WORLD is a real frameStrata value, but only WorldFrame has it,
            -- confirmed against a real client; it isn't reachable through
            -- SetFrameStrata.
            obj.frameStrata = 'WORLD'
          end
          return obj
        end
      end
    else
      local impl = xmlimpls[e.type] and xmlimpls[e.type].tag or nil
      local fn = xmllang[e.type]
      if type(impl) == 'table' and impl.script then
        local env = ctx.useAddonEnv and ctx.addonEnv or ctx.useSecureEnv and secureenv or genv
        precacheScriptText(e, parent, env, ctx.taint)
      elseif type(impl) == 'table' and impl.call then
        local elt = impl.call.argument == 'lastkid' and e.kids[#e.kids] or mixin({}, e, { type = impl.call.argument })
        local obj = loadElement(ctx, elt, parent)
        -- TODO find if this if needs to be broader to everything here including kids
        if parent:IsObjectType(impl.call.parenttype) then
          parent[impl.call.parentmethod](parent, obj)
        end
      elseif impl == 'transparent' or impl == 'loadstring' then
        local ctxmix = mixin({}, ctx)
        for k, v in pairs(e.attr) do
          local attr = xmlimpls[e.type].attrs[k]
          if attr then
            mixin(ctxmix, processAttr(ctx, attr, parent, v))
          end
        end
        loadElements(ctxmix, e.kids, parent)
        if impl == 'loadstring' and e.text then
          -- The client names every inline script in a file this way, without
          -- @, with line numbers counting from the text sans leading space.
          local chunkname = ctx.filename .. ':<Scripts>'
          local scriptfn, err = compile(chunkname, e.text:match('^%s*(.*)$'), ctx.useSecureEnv, ctx.taint)
          if scriptfn then
            security.CallSandbox(scriptfn)
          else
            -- The client passes the compile error to the error handler only.
            errorhandler.ReportError(ctx.taint, err)
          end
        end
      elseif e.type == 'binding' then -- TODO do this another way
        -- TODO interpret all binding attributes
        if not e.attr.debug then -- TODO support debug bindings
          local name = e.attr.name
          if bindings.HasBinding(name) then
            QueueOperationError(
              ('Binding %s was attempted to be loaded more than once. Source: %s'):format(name, ctx.filename)
            )
          else
            -- The client names a body's chunk after the binding, with line numbers
            -- counting from the text sans leading space. A compile error goes to
            -- the error handler and is also reported as a load message.
            local bodyfn
            if e.text then
              local chunk, err =
                loadstr('return function(keystate) ' .. e.text:match('^%s*(.*)$') .. ' end', name, ctx.taint)
              if chunk then
                bodyfn = chunk()
              else
                errorhandler.ReportError(ctx.taint, err)
                QueueOperationLuaError(err)
              end
            end
            bindings.AddBinding({
              category = e.attr.category,
              fn = bodyfn,
              header = e.attr.header,
              name = name,
              runonup = e.attr.runonup,
            })
          end
        end
      elseif e.type == 'fontfamily' then -- TODO do this another way
        local font = e.kids[1].kids[1]
        loadElement(ctx, {
          attr = mixin({}, font.attr, { virtual = true, name = e.attr.name }),
          kids = font.kids,
          type = font.type,
        })
      elseif fn then
        fn(ctx, e, parent)
      else
        error('unimplemented xml tag ' .. e.type)
      end
    end
  end

  -- With scriptsOnly, the file has already been loaded normally: evaluate only
  -- its top-level Script and Include elements, and do not repeat its messages.
  local function loadXml(addonName, addonEnv, addonRoot, useSecureEnv, taint, filename, xmlstr, scriptsOnly)
    local dir = filename:match('^(.*)/') or ''
    security.CallSafely(function()
      local ctx = {
        addonEnv = addonEnv,
        addonName = addonName,
        addonRoot = addonRoot,
        dir = dir,
        filename = filename,
        ignoreVirtual = false,
        intrinsic = false,
        scriptsOnly = scriptsOnly,
        taint = taint,
        useAddonEnv = false,
        useSecureEnv = useSecureEnv,
      }
      local root, warnings, messages = parseXml(xmlstr)
      if scriptsOnly then
        for _, kid in ipairs(root.kids) do
          if kid.type == 'script' or kid.type == 'include' then
            loadElement(ctx, kid)
          end
        end
        return
      end
      if loglevel >= 3 then
        for _, warning in ipairs(warnings) do
          log(3, filename .. ': ' .. warning)
        end
      end
      for _, msg in ipairs(messages) do
        QueueOperationError(msg)
      end
      loadElement(ctx, root)
    end)
  end

  -- Loads the file at relpath relative to the vpath base, falling back to
  -- fallbackbase if there is none there.
  function LoadFile(addonName, addonEnv, addonRoot, useSecureEnv, taint, base, relpath, fallbackbase, scriptsOnly)
    security.CallSafely(function()
      local content, vpath = vfs.Read(base, relpath)
      if not content and fallbackbase then
        content, vpath = vfs.Read(fallbackbase, relpath)
      end
      log(2, 'loading file %s', vpath)
      local ext = vpath:sub(-4):lower()
      if ext ~= '.lua' and ext ~= '.xml' then
        error('unknown file type ' .. vpath)
      elseif not content then
        log(1, 'skipping missing file %s', vpath) -- issue #923
      elseif ext == '.xml' then
        loadXml(addonName, addonEnv, addonRoot, useSecureEnv, taint, vpath, content, scriptsOnly)
      else
        local fn, err = compile('@' .. vpath, content, useSecureEnv, taint)
        if not fn then
          -- The client passes the compile error to the error handler, and
          -- also reports it as a Lua error. A file that fails to compile
          -- never starts loading, so it is not module code.
          errorhandler.ReportError(taint, err)
          QueueOperationLuaError(err)
          return
        end
        local modpath = imports.StartFile(addonName, addonRoot, vpath)
        local before = genv.ScrollingMessageFrameMixin
        local ok, value = security.CallSandbox(fn, addonName, addonEnv)
        if ok and modpath then
          imports.FinishFile(addonName, modpath, useSecureEnv, value)
        end
        -- Super hacky hack to hook ScrollingMessageFrameMixin.AddMessage, which
        -- is defined in a Lua file.
        local after = genv.ScrollingMessageFrameMixin
        if after and not before then
          local f = after.AddMessage
          after.AddMessage = function(self, text, ...)
            log(1, '[%s] %s', self:GetDebugName(), tostring(text))
            f(self, text, ...)
          end
        end
      end
    end)
  end

  -- Read from disk, outside the vfs. Loads with the given taint, like any
  -- other file of the addon; functions defined by an untainted (signed)
  -- addon's saved variables are tainted 'SavedVariables', issue #143.
  local function LoadSavedVariables(addonName, addonEnv, useSecureEnv, taint, filename)
    filename = path.normalize(filename)
    security.CallSafely(function()
      log(2, 'loading saved variables %s', filename)
      local success, content = pcall(readFile, filename)
      if not success then
        log(1, 'skipping missing file %s', filename)
        return
      end
      local fn = assert(compile(filename, content, useSecureEnv, taint))
      debug.setnewclosuretaint(not taint and 'SavedVariables' or nil)
      security.CallSandbox(fn, addonName, addonEnv)
      debug.setnewclosuretaint(nil)
    end)
  end

  return {
    -- Creating an object from Lua is an operation of its own.
    CreateUIObject = function(...)
      return RunOperation(CreateUIObject, ...)
    end,
    frames = frames,
    LoadFile = LoadFile,
    LoadSavedVariables = LoadSavedVariables,
    pendingErrors = pendingErrors,
    QueueOperationError = QueueOperationError,
    RaisePendingError = RaisePendingError,
    RunOperation = RunOperation,
  }
end
