describe('xmlorder', function()
  local parseYaml = require('wowapi.yaml').parseFile
  local ranks = require('tools.xmlorder').ranks

  local cases = {
    ['after a tag'] = {
      expected = { A = 1, B = 2, rest = 0, scripts = 0 },
      tree = { A = { after = 'rest' }, B = { after = { tags = { A = true } } } },
    },
    ['after rest'] = {
      expected = { A = 2, B = 0, rest = 0, scripts = 1 },
      tree = { A = { after = 'rest' }, B = { before = 'scripts' } },
    },
    ['attributes are per tag'] = {
      expected = { ['A.x'] = 1, rest = 0, scripts = 0 },
      tree = {
        A = { attributes = { x = { after = 'rest', impl = 'internal' } } },
        B = { attributes = { x = { impl = 'internal' } } },
      },
    },
    ['before rest'] = {
      expected = { ['A.x'] = 0, B = 1, rest = 1, scripts = 2 },
      tree = {
        A = { attributes = { x = { before = 'rest', impl = 'internal' } } },
        B = { before = 'scripts' },
      },
    },
    ['nothing'] = {
      expected = { rest = 0, scripts = 0 },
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
      tree = { A = { after = { tags = { B = true } } }, B = { after = { tags = { A = true } } } },
    },
    ['cycle through rest'] = {
      error = 'cycle through',
      tree = { A = { after = 'rest', before = 'rest' } },
    },
    ['no impl'] = {
      error = 'A.x is ordered but has no impl',
      tree = { A = { attributes = { x = { before = 'rest' } } } },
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
        -- Whatever else sets a field wins over a mixin.
        ['Actor.mixin'] = 0,
        ['AnimationGroup.mixin'] = 0,
        ['LayoutFrame.mixin'] = 0,
        -- method= handlers are looked up in the object's final fields.
        ['Frame.securemixin'] = 1,
        KeyValues = 1,
        Mixins = tree.Mixins and 1,
        Scripts = 1,
        rest = 1,
        scripts = 2,
        -- Children's scripts can see everything about their parent...
        BarColor = 3,
        BarTexture = 3,
        ButtonText = 3,
        CheckedTexture = 3,
        ColorAlphaTexture = 3,
        ColorAlphaThumbTexture = 3,
        ColorValueTexture = 3,
        ColorValueThumbTexture = 3,
        ColorWheelTexture = 3,
        ColorWheelThumbTexture = 3,
        DisabledCheckedTexture = 3,
        DisabledTexture = 3,
        Frames = 3,
        HighlightTexture = 3,
        Layers = 3,
        NormalTexture = 3,
        PushedTexture = 3,
        ThumbTexture = 3,
        -- ...except its text.
        ['Button.text'] = 4,
      }, ranks(tree))
    end)
  end
end)
