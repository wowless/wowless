describe('xmlcode', function()
  local xmlcode = require('tools.xmlcode')

  local function generate(xml)
    return assert(loadstring(xmlcode.generate(xml)))()()
  end

  describe('tags', function()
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
        local tags = {}
        for k, v in pairs(generate(case.xml).tags) do
          assert.same({}, { v() })
          tags[k] = true
        end
        assert.same(case.tags, tags)
      end)
    end
  end)

  describe('attrs', function()
    local alpha = { impl = { method = 'SetAlpha' }, type = 'number' }
    local cases = {
      ['applies a method attribute'] = {
        xml = { Frame = { attributes = { alpha = alpha } } },
        attrs = { alpha = 0.5 },
        expected = { calls = { { 'SetAlpha', 0.5 } }, fields = {}, phases = { middle = true } },
      },
      ['unpacks a stringlist into method arguments'] = {
        xml = {
          Frame = { attributes = { clicks = { impl = { method = 'RegisterForClicks' }, type = 'stringlist' } } },
        },
        attrs = { clicks = { 'LeftButtonUp', 'RightButtonUp' } },
        expected = {
          calls = { { 'RegisterForClicks', 'LeftButtonUp', 'RightButtonUp' } },
          fields = {},
          phases = { middle = true },
        },
      },
      ['sets a field attribute'] = {
        xml = { Frame = { attributes = { movable = { impl = { field = 'isMovable' }, type = 'boolean' } } } },
        attrs = { movable = false },
        expected = { calls = {}, fields = { isMovable = false }, phases = { middle = true } },
      },
      ['skips absent attributes'] = {
        xml = { Frame = { attributes = { alpha = alpha } } },
        attrs = {},
        expected = { calls = {}, fields = {}, phases = { middle = true } },
      },
      ['applies attributes in name order'] = {
        xml = {
          Frame = {
            attributes = {
              alpha = alpha,
              scale = { impl = { method = 'SetScale' }, type = 'number' },
            },
          },
        },
        attrs = { scale = 2, alpha = 0.5 },
        expected = { calls = { { 'SetAlpha', 0.5 }, { 'SetScale', 2 } }, fields = {}, phases = { middle = true } },
      },
      ['inherits attributes through extends'] = {
        xml = {
          Base = { attributes = { alpha = alpha } },
          Frame = { extends = 'Base' },
        },
        attrs = { alpha = 0.5 },
        expected = { calls = { { 'SetAlpha', 0.5 } }, fields = {}, phases = { middle = true } },
      },
      ['applies only the requested phase'] = {
        xml = {
          Frame = {
            attributes = {
              alpha = alpha,
              text = { impl = { method = 'SetText' }, phase = 'late', type = 'string' },
            },
          },
        },
        attrs = { alpha = 0.5, text = 'hi' },
        expected = { calls = { { 'SetAlpha', 0.5 } }, fields = {}, phases = { late = true, middle = true } },
      },
      ['generates nothing for other impls'] = {
        xml = { Frame = { attributes = { hidden = { impl = 'internal', type = 'boolean' } } } },
        attrs = { hidden = true },
        expected = { calls = {}, fields = {}, phases = {} },
      },
    }
    for name, case in pairs(cases) do
      it(name, function()
        local calls = {}
        local obj = setmetatable({}, {
          __index = function(_, k)
            return function(_, ...)
              table.insert(calls, { k, ... })
            end
          end,
        })
        local appliers = generate(case.xml).attrs.frame or {}
        if appliers.middle then
          appliers.middle(obj, case.attrs)
        end
        local fields = {}
        for k, v in pairs(obj) do
          fields[k] = v
        end
        local phases = {}
        for k in pairs(appliers) do
          phases[k] = true
        end
        assert.same(case.expected, { calls = calls, fields = fields, phases = phases })
      end)
    end

    it('rejects a transparent tag with attributes outside the middle phase', function()
      local xml = {
        Wrapper = {
          attributes = { text = { impl = { method = 'SetText' }, phase = 'late', type = 'string' } },
          impl = 'transparent',
        },
      }
      assert.has_error(function()
        xmlcode.generate(xml)
      end)
    end)
  end)
end)
