local yaml = require('wowapi.yaml')
local products = require('runtime.products')
local path = require('path')
local pfile = require('pl.file')
local sorted = require('pl.tablex').sort
local args = (function()
  local parser = require('argparse')()
  parser:argument('output', 'generated toc file, or stamp file with --toctests')
  parser:argument('files', 'files of a simple addon; omit for the Wowless addon'):args('*')
  parser:option('--toctests', 'directory to write the toc precedence and non-positive gametype test addons into')
  parser:option('--product', 'product for --toctests'):choices(products)
  parser:option('--dependencies', 'Dependencies value of a simple addon')
  parser:flag('--loadondemand', 'make a simple addon LoadOnDemand')
  return parser:parse()
end)()

local interfaces = {}
local gametypes = {}
for _, product in ipairs(products) do
  local build = yaml.parse(pfile.read('data/products/' .. product .. '/build.yaml'))
  local toccfg = yaml.parse(pfile.read('data/products/' .. product .. '/config.yaml')).toc
  interfaces[build.tocversion] = true
  gametypes[toccfg.family:lower()] = true
  gametypes[toccfg.gametype:lower()] = true
  if toccfg.gametypealias then
    gametypes[toccfg.gametypealias] = true
  end
  for k in pairs(toccfg.excludedgametypes) do
    gametypes[k] = true
  end
  if toccfg.tocsuffixalias then
    gametypes[toccfg.tocsuffixalias] = true
  end
end

-- gametype names every product is asserted to treat as unknown; must stay
-- in sync with tools/gentest.lua
for _, k in ipairs({ 'nonsensegametype', 'wowlabs' }) do
  gametypes[k] = true
end

local dir = path.dirname(args.output)

local interfacestrs = {}
for v in sorted(interfaces) do
  table.insert(interfacestrs, tostring(v))
end

if args.toctests then
  -- Every WowlessToc* addon directory in args.toctests belongs to this mode.
  -- Remove them all first, so addons and tocs a config change made obsolete
  -- do not survive in the build output.
  local product = assert(args.product, '--toctests requires --product')
  local toccfg = yaml.parse(pfile.read('data/products/' .. product .. '/config.yaml')).toc
  local pldir = require('pl.dir')
  for _, d in ipairs(pldir.getdirectories(args.toctests)) do
    if path.basename(d):match('^WowlessToc') then
      assert(pldir.rmtree(d))
    end
  end
  do
    -- A bare toc plus a - suffixed toc for every gametype token that is not a
    -- toc suffix for this product. Each toc names its suffix (or Bare) in
    -- X-TocCategory, so GetAddOnMetadata reports which toc the client chose.
    local positives = {
      [toccfg.family:lower()] = true,
      [toccfg.gametype:lower()] = true,
    }
    if toccfg.tocsuffixalias then
      positives[toccfg.tocsuffixalias] = true
    end
    local addon = 'WowlessTocNonPositive'
    local addondir = path.join(args.toctests, addon)
    path.mkdir(addondir)
    local suffixes = { [''] = 'Bare' }
    for token in pairs(gametypes) do
      if not positives[token] then
        suffixes['-' .. token] = '-' .. token
      end
    end
    for suffix, category in pairs(suffixes) do
      local lines = {
        '## Interface: ' .. table.concat(interfacestrs, ', '),
        '## X-TocCategory: ' .. category,
        '',
      }
      pfile.write(path.join(addondir, addon .. suffix .. '.toc'), table.concat(lines, '\n'))
    end
  end
  do
    -- One addon per adjacent pair in the expected precedence of this
    -- product's toc filename categories, each holding only that pair's two
    -- tocs. Each toc names its category in X-TocCategory, so
    -- GetAddOnMetadata reports which toc the client chose.
    local alias = toccfg.tocsuffixalias
    local tocsuffixes = {
      AliasDash = alias and '-' .. alias,
      AliasUnderscore = alias and '_' .. alias,
      Bare = '',
      FamilyDash = '-' .. toccfg.family,
      FamilyUnderscore = '_' .. toccfg.family,
      GameDash = '-' .. toccfg.gametype,
      GameUnderscore = '_' .. toccfg.gametype,
    }
    -- highest precedence first; must stay in sync with addon/Wowless/test.lua
    local precedence = {
      'GameDash',
      'GameUnderscore',
      'AliasDash',
      'AliasUnderscore',
      'FamilyDash',
      'FamilyUnderscore',
      'Bare',
    }
    local present = {}
    for _, category in ipairs(precedence) do
      if tocsuffixes[category] then
        table.insert(present, category)
      end
    end
    for i = 1, #present - 1 do
      local winner, loser = present[i], present[i + 1]
      local addon = 'WowlessToc' .. winner .. loser
      local addondir = path.join(args.toctests, addon)
      path.mkdir(addondir)
      for _, category in ipairs({ winner, loser }) do
        local lines = {
          '## Interface: ' .. table.concat(interfacestrs, ', '),
          '## X-TocCategory: ' .. category,
          '',
        }
        pfile.write(path.join(addondir, addon .. tocsuffixes[category] .. '.toc'), table.concat(lines, '\n'))
      end
    end
  end
  pfile.write(args.output, '')
  return
end

if #args.files > 0 then
  local lines = { '## Interface: ' .. table.concat(interfacestrs, ', ') }
  if args.dependencies then
    table.insert(lines, '## Dependencies: ' .. args.dependencies)
  end
  if args.loadondemand then
    table.insert(lines, '## LoadOnDemand: 1')
  end
  for _, f in ipairs(args.files) do
    table.insert(lines, f)
  end
  table.insert(lines, '')
  pfile.write(args.output, table.concat(lines, '\n'))
  return
end

local lines = {
  '## Dependencies: WowlessData, WowlessImportDep',
  '## OptionalDeps: WowlessImportOptional',
  '## Interface: ' .. table.concat(interfacestrs, ', '),
  '## SavedVariables: WowlessLastTestFailures',
  '## Notes: WoW client unit tests',
  '## Title: Wowless',
  '## X-Family: [Family]',
  '## X-GameType: [Game]',
  'util.lua',
  'init.lua',
  'errors.lua',
  'framework.lua',
  'statemachine.lua',
  'arraydiff.lua',
  'funtainer.lua',
  'luaobjects.lua',
  'debugapis.lua',
  'test.xml',
  'import.lua',
  'importtests.lua',
  'generated.lua',
  'uiobjects.lua',
  'templates.lua',
  'framexml.lua',
  'asynctests.lua',
  'test.lua',
}
for token in sorted(gametypes) do
  local fname = 'GameTypes_' .. token .. '.lua'
  table.insert(lines, ('%s [AllowLoadGameType %s]'):format(fname, token:lower()))
  pfile.write(path.join(dir, fname), ('local _, G = ...\nG.GameTypes[%q] = true\n'):format(token))
end
table.insert(lines, 'lateimport.lua')
table.insert(lines, '')
pfile.write(args.output, table.concat(lines, '\n'))
