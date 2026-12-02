-- The Roblox engine this code runs on, read from its globals: the one file of `src/` that names a
-- Roblox global (design 3.1). A game never hands the engine over: `createPlayerData` with no
-- `services` builds the services over what this returns.
--
-- Plain Luau, no trick: on Roblox `game` is the DataModel; in Lune an undefined global reads as
-- nil, and the answer is nil. The repository analyses on the standard platform, which knows none
-- of these globals: `.lune/definitions/robloxGlobals.d.luau` declares the five read here, and
-- nothing else, for its analysis only. Two forms keep a game that analyses with the Roblox
-- definitions clean under the old solver: `if game then`, since it refuses `game ~= nil` (a
-- DataModel and nil have different metatables), and `warn` wrapped, since Roblox declares it
-- generic, `<T...>(T...) -> ()`, which it does not narrow to one string.
local ServiceTypes = require("./ServiceTypes")

local function findRobloxEngine(): ServiceTypes.RobloxEngine?
    if game then
        return {
            game = game,
            task = task,
            Instance = Instance,
            Enum = Enum,
            warn = function(message: string)
                warn(message)
            end,
        }
    end
    return nil
end

return findRobloxEngine
