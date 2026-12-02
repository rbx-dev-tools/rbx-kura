-- Options page: an option set at each of its scopes.

--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

return function(services: PlayerData.Services)
    -- The instance: for every slice that sets nothing itself.
    local playerData = PlayerData.createPlayerData({
        services = services,
        game = "mygame",
        dataVersion = 1,
        maxBytes = 100000,
        debug = false, -- switched live with `playerData.setDebug(true)`
    })
    -- One slice: a big one, with a limit of its own, cloned instead of copied.
    local plots = playerData.slice({
        key = "plots",
        default = { parts = {} :: { [string]: number } },
        maxBytes = 500000,
        writes = "clone",
    })
    -- One operation: it copies, although its slice clones.
    local clear = plots.action({
        name = "Plots.clear",
        writes = "copy",
        run = function(data)
            table.clear(data.parts)
            return data, nil
        end,
    })
    local place = plots.operation({
        name = "Plots.place",
        run = function(data, part: { id: string, kind: number })
            local parts = table.clone(data.parts) -- clone mode: clone along the path you change
            parts[part.id] = part.kind
            return { parts = parts }, nil
        end,
    })
    return { playerData = playerData, plots = plots, place = place, clear = clear }
end
