-- The fresh case: a game that uses the core only, one player loaded for the first time and saved
-- once. Returns the stored value of the record, held by its server.
local OverheadFormat = require("./OverheadFormat")
local createOverheadGame = require("./createOverheadGame")

local function playFresh(): unknown
    local game = createOverheadGame(true)
    local saved: string? = nil
    game.run(function()
        local loaded = game.playerData.loadAsync(OverheadFormat.PLAYER)
        if loaded.ok then
            saved = game.playerData.saveAsync(OverheadFormat.PLAYER)
        end
    end)
    if saved ~= "Saved" then
        error(`playFresh: the first save answered {saved or "nothing"}`, 0)
    end
    return game.stored(OverheadFormat.PLAYER)
end

return playFresh
