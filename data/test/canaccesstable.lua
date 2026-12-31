local T, canaccesstable = ...
return {
  ['own table'] = function()
    return T.match(1, true, canaccesstable({}))
  end,
  ['secure table'] = function()
    return T.match(1, true, canaccesstable(string))
  end,
}
