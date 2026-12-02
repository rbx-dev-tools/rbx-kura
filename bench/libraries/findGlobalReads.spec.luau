local SpecTypes = require("../spec/SpecTypes")
local blankLuauText = require("./blankLuauText")
local findGlobalReads = require("./findGlobalReads")

local NAMES = { "game", "Instance", "Enum", "workspace", "script" }

-- The lines on which `source` names a global of NAMES, as "<line>:<name>".
local function reads(source: string): { string }
    local found: { string } = {}
    for _, read in findGlobalReads(source, NAMES) do
        table.insert(found, `{read.line}:{read.name}`)
    end
    return found
end

return function(spec: SpecTypes.Spec)
    spec.test("comments and strings are blanked, lines and interpolated code kept", function(expect)
        local source = table.concat({
            'local a = "game" -- game',
            "--[[ game",
            "Enum ]] local b = 'x\\'game'",
            "local c = [==[ workspace ]==]",
            "local d = `{game.PlaceId} game {`{Enum}`}`",
        }, "\n")
        local blanked = blankLuauText(source)
        expect.equal(#blanked, #source, "the same length")
        expect.equal(select(2, string.gsub(blanked, "\n", "")), 4, "the same lines")
        expect.equal(string.find(blanked, "workspace", 1, true), nil, "a long string")
        expect.equal(reads(source), { "5:Enum", "5:game" }, "only the code of the interpolations")
    end)

    spec.test("a read, a call and a write of a global are found, with their lines", function(expect)
        local source = table.concat({
            'local players = game:GetService("Players")',
            'local part = Instance.new("Part")',
            "if workspace ~= nil then end",
            "script = nil",
            "print(typeof(Enum))",
        }, "\n")
        expect.equal(reads(source), { "1:game", "2:Instance", "3:workspace", "4:script", "5:Enum" })
    end)

    spec.test("fields, keys, type fields and locals are not globals", function(expect)
        local source = table.concat({
            'local config = { game = "mygame", dataVersion = 1 }',
            "type Config = { game: string, Enum: unknown }",
            "local name = config.game .. engine:script()",
            "local x = value :: Instance",
            "local function f(game: any, other: number)",
            '    return game:GetService("Players")',
            "end",
            "for _, Enum in list do end",
            "local workspace = 1",
            "print(workspace, Enum)",
        }, "\n")
        expect.equal(reads(source), { "4:Instance" }, "a cast names a type: found, as any other use")
    end)

    spec.test("a use before the first local of the name is found", function(expect)
        local source = table.concat({
            "local first = game",
            "local game = {}",
            "print(game)",
        }, "\n")
        expect.equal(reads(source), { "1:game" })
    end)
end
