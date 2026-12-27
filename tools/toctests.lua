-- Adds the toc precedence and non-positive gametype test addons for a product
-- with the given config toc record. interfaces and gametypes are as returned by
-- tools/tocinfo.lua.
return function(toccfg, interfaces, gametypes, addfile)
  local function addtoc(addon, suffix, category)
    addfile(
      addon .. '/' .. addon .. suffix .. '.toc',
      table.concat({ '## Interface: ' .. interfaces, '## X-TocCategory: ' .. category, '' }, '\n')
    )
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
    local suffixes = { [''] = 'Bare' }
    for token in pairs(gametypes) do
      if not positives[token] then
        suffixes['-' .. token] = '-' .. token
      end
    end
    for suffix, category in pairs(suffixes) do
      addtoc(addon, suffix, category)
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
      for _, category in ipairs({ winner, loser }) do
        addtoc(addon, tocsuffixes[category], category)
      end
    end
  end
end
