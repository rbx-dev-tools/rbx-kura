-- Collisions between declarations, found by a game's spec (requirement A15).
local SpecTypes = require("../../bench/spec/SpecTypes")
local checkDeclarations = require("./checkDeclarations")
local declareGames = require("../../bench/fixtures/declareGames")
local fs = require("@lune/fs")

local FIXTURE = "declareGames:"
local FIXTURE_PATH = "bench/fixtures/declareGames.luau"

-- The lines of the fixture that hold `text`, in order.
local function linesOf(text: string): { number }
    local found: { number } = {}
    for index, line in string.split(fs.readFile(FIXTURE_PATH), "\n") do
        if string.find(line, text, 1, true) ~= nil then
            table.insert(found, index)
        end
    end
    return found
end

-- The lines of the fixture an error names, in order.
local function sites(message: string): { number }
    local lines: { number } = {}
    for line in string.gmatch(message, FIXTURE .. "(%d+)") do
        table.insert(lines, tonumber(line) or 0)
    end
    return lines
end

return function(spec: SpecTypes.Spec)
    spec.test("a game that declares well passes", function(expect)
        checkDeclarations(declareGames.fine)
        expect.truthy(true)
    end)

    spec.test("two slices with one key fail, with both declarations named", function(expect)
        local message = expect.fails(function()
            checkDeclarations(declareGames.sliceTwice)
        end)
        expect.truthy(string.find(message, 'the slice "coins" is declared twice', 1, true) ~= nil, message)
        local wallet, shop =
            linesOf('return playerData.slice({ key = "coins"'), linesOf('    playerData.slice({ key = "coins"')
        expect.equal(sites(message), { wallet[1], shop[1] }, message)
    end)

    spec.test("two operations with one name fail, with both declarations named", function(expect)
        local message = expect.fails(function()
            checkDeclarations(declareGames.operationTwice)
        end)
        expect.truthy(string.find(message, 'the operation "Coins.earn" is declared twice', 1, true) ~= nil, message)
        -- The first line is the game that declares well; the next two are the collision.
        local lines = linesOf('coins.operation({ name = "Coins.earn"')
        expect.equal(sites(message), { lines[2], lines[3] }, message)
    end)

    spec.test("a slice named like the zone of a module fails, with the slice and the module named", function(expect)
        local message = expect.fails(function()
            checkDeclarations(declareGames.zoneName)
        end)
        expect.truthy(string.find(message, 'the slice "inbox"', 1, true) ~= nil, message)
        expect.truthy(string.find(message, "the module inbox (src/modules/inbox)", 1, true) ~= nil, message)
        expect.equal(sites(message), linesOf('key = "inbox"'), message)
    end)

    spec.test("a move that reads an unknown label fails, with the step and its place named", function(expect)
        local message = expect.fails(function()
            checkDeclarations(function(playerData)
                playerData.retiredSlice({ key = "pets" })
                playerData.slice({
                    key = "companions",
                    default = {},
                    migrations = {
                        {
                            reads = { pets = "retird" },
                            move = function(_: unknown, sources: { [string]: unknown }): unknown
                                return sources.pets
                            end,
                        },
                    },
                })
            end)
        end)
        expect.truthy(
            string.find(message, 'companions step 1 reads pets after "retird", which is not a label of pets', 1, true)
                ~= nil,
            message
        )
        expect.truthy(string.find(message, "(declared at ", 1, true) ~= nil, message)
    end)
end
