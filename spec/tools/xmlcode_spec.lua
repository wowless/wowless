describe('xmlcode', function()
  local xmlcode = require('tools.xmlcode')

  describe('generate', function()
    local cases = {
      ['generates nothing for an empty schema'] = {
        xml = {},
        tags = {},
      },
      ['generates a handler for an ignore tag'] = {
        xml = { Ignored = { impl = 'ignore' } },
        tags = { ignored = true },
      },
      ['skips tags with other impls'] = {
        xml = {
          Frame = { impl = { uiobject = 'Frame' } },
          Ignored = { impl = 'ignore' },
          Plain = {},
        },
        tags = { ignored = true },
      },
    }
    for name, case in pairs(cases) do
      it(name, function()
        local generated = assert(loadstring(xmlcode.generate(case.xml)))()()
        local tags = {}
        for k, v in pairs(generated.tags) do
          assert.same({}, { v() })
          tags[k] = true
        end
        assert.same(case.tags, tags)
      end)
    end
  end)
end)
