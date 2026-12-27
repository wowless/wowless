-- Builds the test addons described by data/addons.yaml.
local lfs = require('lfs')
local pldir = require('pl.dir')
local plfile = require('pl.file')
local plpath = require('pl.path')
local sorted = require('pl.tablex').sort

local args = (function()
  local parser = require('argparse')()
  parser:argument('output', 'directory to write addons into, replacing its contents')
  parser:argument('stamp', 'stamp file to write a depfile for')
  return parser:parse()
end)()

local deps = {}

local function readfile(f)
  deps[f] = true
  return assert(plfile.read(f, true))
end

local function readyaml(f)
  return require('wowapi.yaml').parse(readfile(f))
end

local interfaces, gametypes = require('tools.tocinfo')(readyaml)

-- Each generator adds files to an addon and returns toc lines for them, which
-- follow the ones in the addon's spec.
local generators = {
  gametypes = function(addfile)
    local lines = {}
    for token in sorted(gametypes) do
      local fname = 'GameTypes_' .. token .. '.lua'
      addfile(fname, ('local _, G = ...\nG.GameTypes[%q] = true\n'):format(token))
      table.insert(lines, ('%s [AllowLoadGameType %s]'):format(fname, token))
    end
    return lines
  end,
  xmltest = function(addfile)
    addfile('generatedxml.xml', require('tools.generatexmltest')(readyaml))
    return {}
  end,
}

-- Calls fn with the path, relative to root, of every file under it. The
-- directories are dependencies too, so that adding a file is noticed.
local function eachfile(root, fn, prefix)
  prefix = prefix or ''
  local dir = root .. '/' .. prefix
  deps[dir] = true
  for f in lfs.dir(dir) do
    if f:sub(1, 1) ~= '.' then
      if lfs.attributes(dir .. f, 'mode') == 'directory' then
        eachfile(root, fn, prefix .. f .. '/')
      else
        fn(prefix .. f)
      end
    end
  end
end

-- The client matches toc entries to files regardless of case and separator.
local function normalize(f)
  return plpath.normpath((f:gsub('\\', '/'))):lower()
end

local function build(name, spec)
  local files = {}
  local function addfile(f, content)
    assert(files[f] == nil, ('%s: multiple sources for %s'):format(name, f))
    files[f] = content
  end

  local copied = {}
  for f, source in pairs(spec.copies or {}) do
    copied[source] = true
    addfile(f, readfile(source))
  end
  local root = 'addon/' .. name
  eachfile(root, function(f)
    local source = root .. '/' .. f
    if not copied[source] then
      addfile(f, readfile(source))
    end
  end)

  local lines = { '## Interface: ' .. interfaces }
  for k, v in sorted(spec.attributes or {}) do
    table.insert(lines, ('## %s: %s'):format(k, v))
  end
  for _, line in ipairs(spec.toc) do
    table.insert(lines, line)
  end
  for generator in sorted(spec.generated or {}) do
    for _, line in ipairs(generators[generator](addfile)) do
      table.insert(lines, line)
    end
  end

  local known = {}
  for f in pairs(files) do
    known[normalize(f)] = true
  end
  for _, line in ipairs(spec.toc) do
    if line ~= '' and line:sub(1, 1) ~= '#' then
      assert(known[normalize(line)], ('%s: toc lists missing file %s'):format(name, line))
    end
  end

  table.insert(lines, '')
  addfile(name .. '.toc', table.concat(lines, '\n'))
  return files
end

if plpath.isdir(args.output) then
  assert(pldir.rmtree(args.output))
end
for name, spec in pairs(readyaml('data/addons.yaml')) do
  -- The loader finds every addon beside the ones it is given, so an isolated
  -- addon needs a parent directory of its own.
  local parent = spec.isolated and 'eluneaddon' or 'addon'
  for f, content in pairs(build(name, spec)) do
    local out = table.concat({ args.output, parent, name, f }, '/')
    assert(pldir.makepath(plpath.dirname(out)))
    assert(plfile.write(out, content, true))
  end
end
require('tools.util').writedeps(args.stamp, deps)
