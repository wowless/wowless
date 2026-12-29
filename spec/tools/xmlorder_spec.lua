describe('xmlorder', function()
  local parseYaml = require('wowapi.yaml').parseFile
  local ranks = require('tools.xmlorder').ranks

  local function set(k)
    return { [k] = true }
  end

  local cases = {
    ['after a tag'] = {
      expected = { A = 1, B = 2, name = 0, rest = 0, scripts = 0 },
      tree = { A = { after = set('rest') }, B = { after = set('A') } },
    },
    ['after rest'] = {
      expected = { A = 2, B = 0, name = 0, rest = 0, scripts = 1 },
      tree = { A = { after = set('rest') }, B = { before = set('scripts') } },
    },
    ['attributes are per tag'] = {
      expected = { ['A.x'] = 1, name = 0, rest = 0, scripts = 0 },
      tree = {
        A = { attributes = { x = { after = set('rest'), impl = 'internal' } } },
        B = { attributes = { x = { impl = 'internal' } } },
      },
    },
    ['before rest'] = {
      expected = { ['A.x'] = 1, B = 2, name = 0, rest = 2, scripts = 3 },
      tree = {
        A = { attributes = { x = { after = set('name'), before = set('rest'), impl = 'internal' } } },
        B = { before = set('scripts') },
      },
    },
    ['nothing'] = {
      expected = { name = 0, rest = 0, scripts = 0 },
      tree = { A = {} },
    },
  }
  for name, case in pairs(cases) do
    it(name, function()
      assert.same(case.expected, ranks(case.tree))
    end)
  end

  local errors = {
    ['cycle'] = {
      error = 'cycle through',
      tree = { A = { before = set('B') }, B = { before = set('A') } },
    },
    ['cycle through rest'] = {
      error = 'cycle through',
      tree = { A = { after = set('rest'), before = set('rest') } },
    },
    ['no impl'] = {
      error = 'A.x is ordered but has no impl',
      tree = { A = { attributes = { x = { before = set('rest') } } } },
    },
    ['unknown after'] = {
      error = 'A is after unknown step B',
      tree = { A = { after = set('B') } },
    },
    ['unknown before'] = {
      error = 'A is before unknown step B',
      tree = { A = { before = set('B') } },
    },
  }
  for name, case in pairs(errors) do
    it('rejects ' .. name, function()
      local ok, err = pcall(ranks, case.tree)
      assert.False(ok)
      assert.Truthy(err:find(case.error, 1, true))
    end)
  end

  for _, product in ipairs(parseYaml('data/products.yaml')) do
    it('ranks ' .. product, function()
      local tree = parseYaml('data/products/' .. product .. '/xml.yaml')
      assert.same({
        -- $parent in the name is the parent that parent= sets.
        ['Frame.parent'] = 0,
        name = 1,
        -- Whatever else sets a field wins over a mixin.
        ['Actor.mixin'] = 2,
        ['AnimationGroup.mixin'] = 2,
        ['LayoutFrame.mixin'] = 2,
        -- method= handlers are looked up in the object's final fields.
        ['Frame.securemixin'] = 3,
        KeyValues = 3,
        Mixins = tree.Mixins and 3,
        Scripts = 3,
        rest = 3,
        scripts = 4,
        -- Children's scripts can see everything about their parent...
        ButtonText = 5,
        Frames = 5,
        HighlightTexture = 5,
        Layers = 5,
        -- ...except its text.
        ['Button.text'] = 6,
      }, ranks(tree))
    end)
  end
end)
