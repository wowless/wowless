local T, sign = ...
-- No infinity case: math.sign(-math.huge) returns -1 on wow but raises "must
-- be a finite number" on wowf (both client-verified 2026-12-13), so a shared
-- case would need to branch on product. The argument's type models this:
-- nominalfinitenumber on wow, finitenumber on wowf, whose generated tests
-- check the rejection. Nothing tests wow's acceptance.
local cases = {
  fraction = { args = { 0.25 }, want = 1 },
  negative = { args = { -5 }, want = -1 },
  positive = { args = { 5 }, want = 1 },
  zero = { args = { 0 }, want = 0 },
}
local tests = {}
for name, case in pairs(cases) do
  tests[name] = function()
    return T.match(1, case.want, sign(unpack(case.args)))
  end
end
return tests
