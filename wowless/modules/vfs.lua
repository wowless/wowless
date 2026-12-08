-- The client's virtual filesystem, as seen through chunknames: paths are
-- "/"-separated, rooted above "Interface", with "\" accepted as a separator,
-- ".." resolved, and case kept as the caller wrote it (issue #925).
return function(loadercfg)
  local path = require('path')
  local readfile = require('wowless.util').readfile

  local function split(s)
    local parts = {}
    for part in s:gmatch('[^/\\]+') do
      table.insert(parts, part)
    end
    return parts
  end

  -- Each mount maps a virtual directory (as lowercased components) onto a
  -- disk directory. Earlier mounts take precedence.
  local mounts = {}
  local function mount(vdir, disk)
    local prefix = {}
    for i, part in ipairs(split(vdir)) do
      prefix[i] = part:lower()
    end
    table.insert(mounts, { disk = disk, prefix = prefix })
  end
  if loadercfg.rootDir then
    mount('', loadercfg.rootDir)
  end
  for _, d in ipairs(loadercfg.signedAddonDirs or {}) do
    mount('Interface/AddOns/' .. path.basename(d), d)
  end
  for _, d in ipairs(loadercfg.otherAddonDirs or {}) do
    -- Every addon beside d is loadable too; see loader.lua.
    local parent = path.dirname(d)
    mount('Interface/AddOns', parent == '' and '.' or parent)
  end

  -- Returns the content of the file at relpath relative to the virtual
  -- directory base, or nil if there is none, along with its vpath.
  local function Read(base, relpath)
    local parts = {}
    for _, part in ipairs(split(base .. '/' .. relpath)) do
      if part == '..' then
        assert(#parts > 0, 'path escapes the virtual root: ' .. relpath)
        table.remove(parts)
      elseif part ~= '.' then
        table.insert(parts, part)
      end
    end
    local vpath = table.concat(parts, '/')
    for _, m in ipairs(mounts) do
      local matches = #m.prefix <= #parts
      for i, p in ipairs(m.prefix) do
        matches = matches and parts[i]:lower() == p
      end
      if matches then
        local rest = { unpack(parts, #m.prefix + 1) }
        local success, content = pcall(readfile, path.join(m.disk, unpack(rest)))
        if success then
          return content, vpath
        end
      end
    end
    return nil, vpath
  end

  return {
    Read = Read,
  }
end
