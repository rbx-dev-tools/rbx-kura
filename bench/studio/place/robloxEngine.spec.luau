-- The engine of the Studio harness hands the library everything a game's script has, `Enum`
-- among them (review m145, point 6): without it `createRobloxServices` builds no budget port,
-- and the budget of the server, with players, never runs on the real engine. The file runs in
-- Studio only, so this spec reads its text: the table given to `createRobloxServices` must name
-- every global `findRobloxEngine` reads.
local SpecTypes = require("../../spec/SpecTypes")
local fs = require("@lune/fs")

local ENGINE = "bench/studio/place/robloxEngine.luau"
local FOUND = "src/core/services/findRobloxEngine.luau"

return function(spec: SpecTypes.Spec)
    spec.test("the Studio engine gives createRobloxServices every global a game's script has", function(expect)
        local text = fs.readFile(ENGINE)
        local options = string.match(text, "createRobloxServices%(%s*(%b{})%s*%)")
        local given = if options ~= nil then string.match(options, "engine = (%b{})") else nil
        expect.truthy(given ~= nil, "the call is found")
        local wanted = string.match(fs.readFile(FOUND), "return (%b{})")
        expect.truthy(wanted ~= nil, "the globals findRobloxEngine reads are found")
        for name in string.gmatch(wanted or "", "(%w+) = %w+") do
            expect.truthy(
                string.find(given or "", `{name} = {name}`, 1, true) ~= nil,
                `{name} is handed to createRobloxServices`
            )
        end
    end)
end
