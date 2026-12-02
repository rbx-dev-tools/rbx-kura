local Kura = require("../../../../src")
local SpecTypes = require("../../../spec/SpecTypes")
local Testing = require("../../../../src/testing")
local declareSigns = require("./playerText")
local withEngineGlobals = require("../withEngineGlobals")

local OWNER, VIEWER = 1234567890, 1234567891

return function(spec: SpecTypes.Spec)
    spec.test("the record holds the raw text, and a viewer sees it filtered", function(expect)
        local world = Testing.createMemoryWorld()
        local down = false
        local textService = {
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
        -- TextService of the engine, as a Roblox server's scripts reach it.
        local engine = {
            GetService = function(_: unknown, _: string)
                return textService
            end,
        }
        local store = Kura.createStore({ services = world.server("a"), storeName = "docs" })
        local made: { signs: typeof(declareSigns(store))? } = { signs = nil }
        withEngineGlobals(engine, { TextFilterContext = { PublicChat = "PublicChat" } }, function()
            made.signs = declareSigns(store)
        end)
        local signs = made.signs
        assert(signs ~= nil, "the module is built over the engine")
        expect.truthy(store.loadAsync(OWNER).ok)
        expect.equal(signs.showTo(OWNER, VIEWER), "")
        expect.equal(signs.write(OWNER, string.rep("a", 81)), "TooLarge")
        expect.equal(signs.write(OWNER, "\255"), "Invalid")
        expect.equal(signs.write(OWNER, "hello"), nil)
        expect.equal(store.read(OWNER, signs.sign), { text = "hello", author = OWNER })
        expect.equal(signs.showTo(OWNER, VIEWER), "HELLO")
        down = true
        signs.write(OWNER, "another")
        expect.equal(signs.showTo(OWNER, VIEWER), "", "never the raw text")
        expect.equal(world.failures, {})
    end)
end
