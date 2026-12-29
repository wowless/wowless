local prettywrite = require('tools.prettywrite')

local function returntable(t)
  return 'return ' .. prettywrite(t) .. '\n'
end

local function writeifchanged(f, c)
  local lib = require('pl.file')
  if lib.read(f) ~= c then
    lib.write(f, c)
  end
end

local abs = require('pl.path').abspath

local function writedeps(f, deps)
  local t = { f, ':' }
  for dep in require('pl.tablex').sort(deps) do
    table.insert(t, ' \\\n ')
    table.insert(t, abs(dep))
  end
  table.insert(t, '\n\n')
  require('pl.file').write(f .. '.d', table.concat(t))
end

-- Creates dir and its missing ancestors. Unlike pl.dir.makepath, this allows for
-- other processes creating the same directories at the same time.
local function makepath(dir)
  local plpath = require('pl.path')
  if not plpath.isdir(dir) then
    makepath(plpath.dirname(dir))
    local ok, err = plpath.mkdir(dir)
    assert(ok or plpath.isdir(dir), err)
  end
end

-- Replaces dir with the given files, a map from relative path to content.
local function writetree(dir, files)
  local plpath = require('pl.path')
  if plpath.isdir(dir) then
    assert(require('pl.dir').rmtree(dir))
  end
  for f, content in pairs(files) do
    local out = abs(dir .. '/' .. f)
    makepath(plpath.dirname(out))
    assert(require('pl.file').write(out, content, true))
  end
end

return {
  returntable = returntable,
  writedeps = writedeps,
  writeifchanged = writeifchanged,
  writetree = writetree,
}
