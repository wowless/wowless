local T, canaccesstable = ...
return {
  ['no arguments'] = function()
    return T.match(1, false, canaccesstable())
  end,
  ['not a table'] = function()
    return T.match(1, false, canaccesstable(42))
  end,
  ['own table'] = function()
    return T.match(1, true, canaccesstable({}))
  end,
  ['secure table'] = function()
    return T.match(1, true, canaccesstable(string))
  end,
}
