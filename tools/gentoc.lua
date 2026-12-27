-- Writes the toc precedence and non-positive gametype test addons.
local path = require('path')
local pfile = require('pl.file')
local args = (function()
  local parser = require('argparse')()
  parser:argument('product', 'product to write addons for')
  parser:argument('dir', 'directory to write addons into')
  parser:argument('stamp', 'stamp file')
  return parser:parse()
end)()

local function readyaml(f)
  return require('wowapi.yaml').parse(assert(pfile.read(f)))
end

local interfaces, gametypes = require('tools.tocinfo')(readyaml)

-- Every WowlessToc* addon directory in args.dir belongs to this tool.
-- Remove them all first, so addons and tocs a config change made obsolete
-- do not survive in the build output.
local toccfg = readyaml('data/products/' .. args.product .. '/config.yaml').toc
local pldir = require('pl.dir')
for _, d in ipairs(pldir.getdirectories(args.dir)) do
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
  local addondir = path.join(args.dir, addon)
  path.mkdir(addondir)
  local suffixes = { [''] = 'Bare' }
  for token in pairs(gametypes) do
    if not positives[token] then
      suffixes['-' .. token] = '-' .. token
    end
  end
  for suffix, category in pairs(suffixes) do
    local lines = {
      '## Interface: ' .. interfaces,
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
    local addondir = path.join(args.dir, addon)
    path.mkdir(addondir)
    for _, category in ipairs({ winner, loser }) do
      local lines = {
        '## Interface: ' .. interfaces,
        '## X-TocCategory: ' .. category,
        '',
      }
      pfile.write(path.join(addondir, addon .. tocsuffixes[category] .. '.toc'), table.concat(lines, '\n'))
    end
  end
end
pfile.write(args.stamp, '')
