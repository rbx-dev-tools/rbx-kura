-- Testing and resetting page: one store for Studio, a test place and the live game. The Roblox
-- globals are parameters, as in the tutorial (`TutorialTypes.Script`).
local Library = require("../../../../src")
local TutorialTypes = require("../tutorial/TutorialTypes")

return function(game: any, library: TutorialTypes.Library): Library.Store
    --- page
    local RunService = game:GetService("RunService")
    local _storage = game:GetService("ServerStorage") -- shown: local ServerStorage = game:GetService("ServerStorage")
    local Kura = library -- shown: local Kura = require(ServerStorage.Packages.Kura)

    local TEST_PLACE_ID = 1234567890 -- the id of your test place

    local store = Kura.createStore({
        -- Studio keeps its own data, apart from the live game's.
        storeName = if RunService:IsStudio() then "mygame-studio" else "mygame",
        -- On the test place, every player who joins starts from the defaults; teleports between
        -- the game's places keep what they did.
        freshOnJoin = game.PlaceId == TEST_PLACE_ID,
    })
    --- end
    return store
end
