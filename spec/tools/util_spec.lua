describe('tools.util', function()
  local util = require('tools.util')
  local plfile = require('pl.file')
  local plpath = require('pl.path')
  local mkdir = plpath.mkdir

  describe('writetree', function()
    local function test(name, fn)
      it(name, function()
        local root = os.tmpname()
        os.remove(root)
        assert(mkdir(root))
        local success, msg = pcall(fn, root)
        plpath.mkdir = mkdir
        assert(require('pl.dir').rmtree(root))
        assert(success, msg)
      end)
    end

    test('replaces the contents of the directory', function(root)
      local dir = root .. '/a/b'
      util.writetree(dir, { ['old/x.txt'] = 'old' })
      util.writetree(dir, { ['new/y.txt'] = 'new' })
      assert.same(false, plpath.exists(dir .. '/old/x.txt'))
      assert.same('new', plfile.read(dir .. '/new/y.txt'))
    end)

    test('allows for directories created by another process', function(root)
      local results = {}
      plpath.mkdir = function(d)
        assert(mkdir(d))
        local ok, err = mkdir(d)
        table.insert(results, ok or false)
        return ok, err
      end
      util.writetree(root .. '/a/b', { ['c/x.txt'] = 'x' })
      assert.same({ false, false, false }, results)
      assert.same('x', plfile.read(root .. '/a/b/c/x.txt'))
    end)

    test('fails if a directory cannot be created', function(root)
      assert(plfile.write(root .. '/a', ''))
      assert.same(false, (pcall(util.writetree, root .. '/a/b', { ['x.txt'] = 'x' })))
    end)
  end)
end)
