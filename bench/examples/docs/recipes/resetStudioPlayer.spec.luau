local SpecTypes = require("../../../spec/SpecTypes")
local resetStudioPlayer = require("./resetStudioPlayer")

return function(spec: SpecTypes.Spec)
    spec.test("the key of that player is removed from the Studio store", function(expect)
        local removed: { string } = {}
        local game = {
            GetService = function(_: unknown, _: string)
                return {
                    GetDataStore = function(_: unknown, store: string)
                        return {
                            RemoveAsync = function(_: unknown, key: string)
                                table.insert(removed, `{store}/{key}`)
                            end,
                        }
                    end,
                }
            end,
        }
        resetStudioPlayer(game)
        expect.equal(removed, { "mygame.player.studio.v1/u1234567890" })
    end)
end
