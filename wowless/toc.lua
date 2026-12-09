local function suffixes(toccfg)
  local t = { '-' .. toccfg.gametype, '_' .. toccfg.gametype }
  if toccfg.tocsuffixalias then
    table.insert(t, '-' .. toccfg.tocsuffixalias)
    table.insert(t, '_' .. toccfg.tocsuffixalias)
  end
  table.insert(t, '-' .. toccfg.family)
  table.insert(t, '_' .. toccfg.family)
  table.insert(t, '')
  return t
end

local function countMatches(s, state)
  local positives, negatives = 0, 0
  for gt in s:lower():gmatch('[^, ]+') do
    local st = state[gt]
    if st == true then
      positives = positives + 1
    elseif st == false then
      negatives = negatives + 1
    end
  end
  return positives, negatives
end

local filters = {
  AllowLoad = function(s)
    return s:lower() == 'game'
  end,
  AllowLoadEnvironment = function(s)
    assert(s:lower() == 'global', s)
    return true, s:lower()
  end,
  AllowLoadGameType = function(s, state)
    local positives, negatives = countMatches(s, state)
    return positives > 0 or negatives == 0
  end,
  AllowLoadTextLocale = function()
    -- TODO implement
  end,
  Bootstrap = function()
    return true, true
  end,
  ExcludeLoadGameType = function(s, state)
    local positives = countMatches(s, state)
    return positives == 0
  end,
  LoadIntoEnvironment = function(s)
    assert(s == 'global' or s == 'secure', s)
    return true, s
  end,
}

local function gametypestate(toccfg)
  local state = {}
  for k in pairs(toccfg.excludedgametypes) do
    state[k] = false
  end
  state[toccfg.gametype:lower()] = true
  state[toccfg.family:lower()] = true
  if toccfg.gametypealias then
    state[toccfg.gametypealias] = true
  end
  return state
end

local function substitute(toccfg, s)
  s = s:gsub('%[Game%]', toccfg.gametype)
  return (s:gsub('%[Family%]', toccfg.family))
end

local function parse(toccfg, content)
  local state = gametypestate(toccfg)
  if not toccfg.filenameonlysubstitution then
    content = substitute(toccfg, content)
  end
  -- Fixed stand-in; the real client's value for this token is not yet determined.
  content = content:gsub('%[RegionalTextLocale%]', 'enUS')
  local toc = { attrs = {}, deps = {}, files = {}, optionaldeps = {} }
  local lineno, lastpos = 1, 1
  for pos, line in content:gmatch('()([^\r\n]+)') do
    lineno = lineno + select(2, content:sub(lastpos, pos - 1):gsub('\n', ''))
    lastpos = pos
    local allok = true
    local tags = {}
    line = line:match('^%s*(.-)%s*$')
    local directive = line:sub(1, 3) == '## '
    if toccfg.filenameonlysubstitution and not directive then
      line = substitute(toccfg, line)
    end
    line = line:gsub('%[([^:%]%s]*):?%s*([^%]]-)%]', function(filter, fdata)
      if filter == 'Game' or filter == 'Family' then
        -- Unsubstituted directive; the client's GetAddOnMetadata returns nil for it.
        assert(directive and toccfg.filenameonlysubstitution)
        allok = false
        return ''
      end
      local ok, tag = assert(filters[filter], filter)(fdata, state)
      allok = allok and ok
      tags[filter] = tag
      return ''
    end)
    if allok and line:sub(1, 3) == '## ' then
      local key, value = line:match('([^:]+): (.*)', 4)
      if key then
        if key == 'Interface' then
          local arr = {}
          for v in value:gmatch('[^, ]+') do
            table.insert(arr, tonumber(v))
          end
          toc.interface = arr
        elseif key == 'SavedVariables' or key == 'SavedVariablesPerCharacter' then
          local arr = {}
          for var in value:gmatch('[^, ]+') do
            table.insert(arr, var)
          end
          toc[key:lower()] = arr
        elseif key:match('^OptionalDep') then
          for dep in value:gmatch('[^, ]+') do
            table.insert(toc.optionaldeps, dep)
          end
        elseif key:match('^Dep') or key:match('^RequiredDep') then
          for dep in value:gmatch('[^, ]+') do
            table.insert(toc.deps, dep)
          end
        else
          toc.attrs[key] = value
        end
      end
    elseif allok and line ~= '' and line:sub(1, 1) ~= '#' then
      tags.line = lineno
      tags.name = line:match('^([^%s]+)')
      table.insert(toc.files, tags)
    end
  end
  return toc
end

return {
  gametypestate = gametypestate,
  parse = parse,
  suffixes = suffixes,
}
