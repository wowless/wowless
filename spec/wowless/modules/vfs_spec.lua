describe('vfs', function()
  local fixture = 'spec/wowless/modules/vfs/'
  local vfs = require('wowless.modules.vfs')({
    otherAddonDirs = { fixture .. 'other/Baz' },
    rootDir = fixture .. 'root',
    signedAddonDirs = { fixture .. 'signed/Foo', fixture .. 'signed/Bar' },
  })
  local cases = {
    ['backslash separators'] = {
      base = 'Interface/AddOns/Baz',
      relpath = 'Sub\\Baz.lua',
      disk = 'other/Baz/Sub/Baz.lua',
      vpath = 'Interface/AddOns/Baz/Sub/Baz.lua',
    },
    ['case as written'] = {
      base = 'interface/addons/foo',
      relpath = 'FOO.LUA',
      disk = 'root/Interface/AddOns/Foo/Foo.lua',
      vpath = 'interface/addons/foo/FOO.LUA',
    },
    ['dot'] = {
      base = 'Interface/AddOns/Baz',
      relpath = './Sub/./Baz.lua',
      disk = 'other/Baz/Sub/Baz.lua',
      vpath = 'Interface/AddOns/Baz/Sub/Baz.lua',
    },
    ['dotdot'] = {
      base = 'Interface/AddOns/Baz',
      relpath = 'Sub\\..\\Sub\\Baz.lua',
      disk = 'other/Baz/Sub/Baz.lua',
      vpath = 'Interface/AddOns/Baz/Sub/Baz.lua',
    },
    ['dotdot into a sibling addon'] = {
      base = 'Interface/AddOns/Foo',
      relpath = '../Bar/Bar.lua',
      disk = 'signed/Bar/Bar.lua',
      vpath = 'Interface/AddOns/Bar/Bar.lua',
    },
    ['missing file'] = {
      base = 'Interface/AddOns/Baz',
      relpath = 'Missing.lua',
      vpath = 'Interface/AddOns/Baz/Missing.lua',
    },
    ['other addon dirs overlay their parent'] = {
      base = 'Interface/AddOns/Baz',
      relpath = 'Sub/Baz.lua',
      disk = 'other/Baz/Sub/Baz.lua',
      vpath = 'Interface/AddOns/Baz/Sub/Baz.lua',
    },
    ['root dir before signed addon dirs'] = {
      base = 'Interface/AddOns/Foo',
      relpath = 'Foo.lua',
      disk = 'root/Interface/AddOns/Foo/Foo.lua',
      vpath = 'Interface/AddOns/Foo/Foo.lua',
    },
    ['root relative'] = {
      base = '',
      relpath = 'Interface\\ui-toc-list.txt',
      disk = 'root/Interface/ui-toc-list.txt',
      vpath = 'Interface/ui-toc-list.txt',
    },
    ['signed addon dirs before other addon dirs'] = {
      base = 'Interface/AddOns/Bar',
      relpath = 'Bar.lua',
      disk = 'signed/Bar/Bar.lua',
      vpath = 'Interface/AddOns/Bar/Bar.lua',
    },
  }
  -- Each case names the fixture file it should resolve to, if any. The
  -- fixture files have distinct contents, so reading the named file here
  -- tells which one Read found, whatever line endings the checkout has.
  local readfile = require('wowless.util').readfile
  for name, case in pairs(cases) do
    it(name, function()
      local content, vpath = vfs.Read(case.base, case.relpath)
      local expected = case.disk and readfile(fixture .. case.disk)
      assert.same({ content = expected, vpath = case.vpath }, { content = content, vpath = vpath })
    end)
  end
  it('rejects paths above the root', function()
    assert.has_error(function()
      vfs.Read('Interface', '../../Foo.lua')
    end, 'path escapes the virtual root: ../../Foo.lua')
  end)
end)
