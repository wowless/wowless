describe('util', function()
  local env = {}
  loadfile('addon/Wowless/util.lua')('foo', env)

  describe('assertRecursivelyEqual', function()
    local f = assert(env.assertRecursivelyEqual)

    local equalCases = {
      numbers = { value = 3 },
      strings = { value = 'foo' },
      ['true booleans'] = { value = true },
      ['false booleans'] = { value = false },
      nils = { value = nil },
    }
    for name, case in pairs(equalCases) do
      it('returns nil on equal ' .. name, function()
        assert.Nil(f(case.value, case.value))
      end)
    end

    local unequalCases = {
      numbers = { a = 3, b = 4 },
      strings = { a = 'foo', b = 'bar' },
      booleans = { a = true, b = false },
      ['types (number/boolean)'] = { a = 34, b = false },
      ['types (string/nil)'] = { a = 'foo', b = nil },
      ['types (string/table)'] = { a = 'bar', b = {} },
    }
    for name, case in pairs(unequalCases) do
      it('throws on unequal ' .. name, function()
        assert.errors(function()
          f(case.a, case.b)
        end)
      end)
    end

    it('returns empty table on empty tables', function()
      assert.same({}, f({}, {}))
    end)

    local keys = require('pl.tablex').keys

    it('returns test table on nonempty equal tables', function()
      local t = f({ x = 42 }, { x = 42 })
      assert.same({ 'x' }, keys(t))
      assert.same('function', type(t.x))
      assert.Nil(t.x())
    end)

    it('returns test table on nonempty nonequal tables', function()
      local t = f({ x = 42 }, { x = 99 })
      assert.same({ 'x' }, keys(t))
      assert.same('function', type(t.x))
      assert.errors(t.x)
    end)

    -- Runs every sub-test, recursing into returned sub-test tables, and
    -- reports each leaf as passed (true) or failed (false).
    local function run(t)
      local r = {}
      for k, fn in pairs(t) do
        local ok, sub = pcall(fn)
        r[k] = ok and type(sub) == 'table' and run(sub) or ok
      end
      return r
    end

    local tableCases = {
      ['equal arrays'] = {
        expected = { 'a', 'b' },
        actual = { 'a', 'b' },
        result = { ['1'] = true, ['2'] = true },
      },
      ['arrays with a different value'] = {
        expected = { 'a', 'b' },
        actual = { 'a', 'c' },
        result = { ['1'] = true, ['2'] = false },
      },
      ['actual array longer'] = {
        expected = { 'a' },
        actual = { 'a', 'b' },
        result = { ['1'] = true, ['2'] = false },
      },
      ['actual array shorter'] = {
        expected = { 'a', 'b' },
        actual = { 'a' },
        result = { ['1'] = true, ['2'] = false },
      },
      ['non-integer number keys'] = {
        expected = { [1.5] = 'a' },
        actual = { [1.5] = 'a' },
        result = { ['1.5'] = true },
      },
      ['array nested in string-keyed table'] = {
        expected = { x = { 1, 2 } },
        actual = { x = { 1, 3 } },
        result = { x = { ['1'] = true, ['2'] = false } },
      },
      ['string-keyed table nested in array'] = {
        expected = { { x = 1 }, { x = 2 } },
        actual = { { x = 1 }, { x = 3 } },
        result = { ['1'] = { x = true }, ['2'] = { x = false } },
      },
      ['nested table with mixed keys'] = {
        expected = { x = { 1, y = 2 } },
        actual = { x = { 1, y = 2 } },
        result = { x = false },
      },
    }
    for name, case in pairs(tableCases) do
      it('runs sub-tests on ' .. name, function()
        assert.same(case.result, run(f(case.expected, case.actual)))
      end)
    end

    local rejectCases = {
      ['mixed keys in one table'] = { expected = { 1, x = 2 }, actual = { 1, x = 2 } },
      ['number keys in expected, string keys in actual'] = { expected = { 1 }, actual = { x = 1 } },
      ['boolean keys'] = { expected = { [true] = 1 }, actual = { [true] = 1 } },
      ['table keys'] = { expected = { [{}] = 1 }, actual = {} },
    }
    for name, case in pairs(rejectCases) do
      it('throws on ' .. name, function()
        assert.errors(function()
          f(case.expected, case.actual)
        end)
      end)
    end
  end)
end)
