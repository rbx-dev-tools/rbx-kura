local PlayerData = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareSigns = require("./playerText")

local OWNER, VIEWER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("the record holds the raw text, and a viewer sees it filtered", function(expect)
        local world = Testing.createMemoryWorld()
        local playerData = PlayerData.createPlayerData({ services = world.server("a"), game = "docs", dataVersion = 1 })
        local down = false
        local game = {
            GetService = function(_: unknown, _: string)
                return {
                    FilterStringAsync = function(_: unknown, text: string, _: number, _: unknown)
                        if down then
                            error("the filter is down")
                        end
                        return {
                            GetNonChatStringForUserAsync = function(_: unknown, _: number): string
                                return string.upper(text)
                            end,
                        }
                    end,
                }
            end,
        }
        local signs = declareSigns(playerData, game, { TextFilterContext = { PublicChat = "PublicChat" } })
        expect.truthy(playerData.loadAsync(OWNER).ok)
        expect.equal(signs.showTo(OWNER, VIEWER), "")
        expect.equal(signs.write(OWNER, string.rep("a", 81)), "TooLarge")
        expect.equal(signs.write(OWNER, "\255"), "Invalid")
        expect.equal(signs.write(OWNER, "hello"), nil)
        expect.equal(playerData.read(OWNER, signs.sign), { text = "hello", author = OWNER })
        expect.equal(signs.showTo(OWNER, VIEWER), "HELLO")
        down = true
        signs.write(OWNER, "another")
        expect.equal(signs.showTo(OWNER, VIEWER), "", "never the raw text")
        expect.equal(world.failures, {})
    end)
end
