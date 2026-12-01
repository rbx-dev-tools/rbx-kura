local SpecTypes = require("../spec/SpecTypes")
local removeBranches = require("./removeBranches")

local SOURCE = table.concat({
    "local function name(x: Kind): string",
    '    if x == "A" then',
    '        return "a"',
    '    elseif x == "B" then',
    '        return "b"',
    '    elseif x == "C" then',
    '        return "c"',
    "    end",
    "    return exhaustiveMatch(x)",
    "end",
}, "\n")

return function(spec: SpecTypes.Spec)
    spec.test("one variant per branch, each without its branch", function(expect)
        local variants = removeBranches(SOURCE)
        expect.equal(#variants, 3)
        expect.equal(variants[1].case, "A")
        expect.equal(variants[3].case, "C")
        local first = variants[1].source
        expect.truthy(string.find(first, '"A"', 1, true) == nil, first)
        expect.truthy(string.find(first, '    if x == "B" then', 1, true) ~= nil, "the next branch opens the match")
        local middle = variants[2].source
        expect.truthy(string.find(middle, '"b"', 1, true) == nil, middle)
        expect.truthy(string.find(middle, '    if x == "A" then', 1, true) ~= nil, middle)
        expect.truthy(string.find(middle, '    elseif x == "C" then', 1, true) ~= nil, middle)
    end)
end
