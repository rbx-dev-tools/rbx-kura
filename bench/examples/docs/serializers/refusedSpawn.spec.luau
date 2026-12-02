local SpecTypes = require("../../../spec/SpecTypes")
local openStore = require("../openStore")
local refusedSpawn = require("./refusedSpawn")

local roblox = require("@lune/roblox") :: any -- its typings declare none of its datatypes

-- The message the page shows, word for word.
local SHOWN = 'a default of slice "spawn" is refused (Invalid): slice "spawn": a Vector3 at position cannot be '
    .. "stored. Keep numbers ({ x = 1, y = 2, z = 3 }), or give the slice serializer = { serialize = "
    .. "function(value) ... end, deserialize = function(stored) ... end }"

return function(spec: SpecTypes.Spec)
    spec.test("a Vector3 in the default is refused with the message the page shows", function(expect)
        local opened = openStore()
        local ok, problem = pcall(refusedSpawn, opened.store, roblox.Vector3)
        expect.equal(ok, false)
        expect.equal(problem, SHOWN)
    end)
end
