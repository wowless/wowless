-- Creating an object from XML elements, its own and those of the templates it
-- inherits, takes a number of steps: each attribute with an impl, each child
-- element, and
--
--   name     resolve $parent in the object's name and assign its global
--   scripts  attach the handlers that <Scripts> compiled
--
-- Attributes and tags in xml.yaml say with before and after which steps, on
-- any of the elements, they have to precede or follow. They name name, scripts,
-- a tag, or rest, which is every step not itself declared, directly or through
-- others, to be on the other side of it.
local builtins = { name = true, rest = true, scripts = true }

-- Turns the declarations in a product's xml.yaml into a rank for each step
-- that has or is named in one, and for rest. Attributes are written
-- Tag.attribute. Each step ranks above all those that have to run before it.
-- Any other step has the rank of rest. Steps of equal rank run in document
-- order.
local function ranks(tree)
  local befores, afters = {}, {}
  local function add(step)
    befores[step] = befores[step] or {}
    afters[step] = afters[step] or {}
  end
  for step in pairs(builtins) do
    add(step)
  end
  local function edge(a, b)
    add(a)
    add(b)
    befores[b][a] = true
    afters[a][b] = true
  end
  local function declare(step, decl)
    for other in pairs(decl.after or {}) do
      assert(builtins[other] or tree[other], step .. ' is after unknown step ' .. other)
      edge(other, step)
    end
    for other in pairs(decl.before or {}) do
      assert(builtins[other] or tree[other], step .. ' is before unknown step ' .. other)
      edge(step, other)
    end
  end
  for tag, v in pairs(tree) do
    declare(tag, v)
    for name, attr in pairs(v.attributes or {}) do
      local step = tag .. '.' .. name
      assert(attr.impl or not attr.after and not attr.before, step .. ' is ordered but has no impl')
      declare(step, attr)
    end
  end

  -- Everything reachable from rest.
  local function closure(edges)
    local set = {}
    local function visit(step)
      for other in pairs(edges[step]) do
        if not set[other] then
          set[other] = true
          visit(other)
        end
      end
    end
    visit('rest')
    return set
  end
  local early, late = closure(befores), closure(afters)

  local out, visiting = {}, {}
  local function rank(step)
    if not out[step] then
      assert(not visiting[step], 'cycle through ' .. step)
      visiting[step] = true
      local r = 0
      for other in pairs(befores) do
        local isbefore = befores[step][other]
          or befores[step].rest and not early[other] and not late[other]
          or befores.rest[other] and not early[step]
        if isbefore then
          r = math.max(r, rank(other) + 1)
        end
      end
      out[step] = r
    end
    return out[step]
  end
  for step in pairs(befores) do
    rank(step)
  end
  return out
end

return {
  ranks = ranks,
}
