-- The graph a game loads (requirement A8): every file the main entry `init.luau` requires,
-- directly or not, read from the sources. The memory world and the rest of `testing/` stay out of
-- it; they are the entry `testing/init.luau` of their own, for the game's specs.
local SpecTypes = require("../bench/spec/SpecTypes")
local requireGraph = require("../bench/libraries/requireGraph")
local testing = require("./testing")

local function graphOf(entry: string): { [string]: boolean }
    return requireGraph({ entry }).files
end

return function(spec: SpecTypes.Spec)
    spec.test("the main entry loads the core and none of testing/", function(expect)
        local graph = graphOf("src/init.luau")
        expect.truthy(graph["src/core/store/createPlayerData.luau"], "the core is read")
        for file in graph do
            expect.equal(string.find(file, "^src/testing/"), nil, `{file} is in a game's graph`)
        end
    end)

    spec.test("the entry testing/ gives checkDeclarations", function(expect)
        expect.truthy(graphOf("src/testing/init.luau")["src/testing/createMemoryWorld.luau"], "its memory world")
        expect.equal(type(testing.checkDeclarations), "function")
    end)
end
