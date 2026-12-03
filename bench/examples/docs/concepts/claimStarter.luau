-- Slices and operations page: an operation with no argument, declared with `action`.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, player: DocsTypes.Player)
    --- page
    type Rewards = { starterClaimed: boolean, gems: number }
    local rewards = store.slice<<Rewards>>({ key = "rewards", default = { starterClaimed = false, gems = 0 } })

    local claimStarter = rewards.action({
        name = "Rewards.claimStarter",
        run = function(data): (Rewards?, string | number)
            if data.starterClaimed then
                return nil, "AlreadyClaimed"
            end
            data.starterClaimed = true
            data.gems += 100
            return data, data.gems
        end,
    })

    --- end
    store.loadAsync(player.UserId)
    --- page
    local first = store.apply(player.UserId, claimStarter) -- no argument
    -- first = { ok = true, value = 100, data = { starterClaimed = true, gems = 100 } }
    local again = store.apply(player.UserId, claimStarter)
    -- again = { ok = false, reason = "Refused", detail = "AlreadyClaimed" }
    --- end
    return first, again
end
