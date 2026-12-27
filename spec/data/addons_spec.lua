describe('addons', function()
  it('describes exactly the directories in addon', function()
    local expected = {}
    for k in pairs(require('build.data.addons')) do
      expected[k] = true
    end
    local actual = {}
    for _, d in ipairs(require('pl.dir').getdirectories('addon')) do
      actual[require('path').basename(d)] = true
    end
    assert.same(expected, actual)
  end)
end)
