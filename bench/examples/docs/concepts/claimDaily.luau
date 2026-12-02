-- Slices and operations page: an operation with no argument, declared with `action`.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, player: DocsTypes.Player)
    --- page
    type Rewards = { claimedToday: boolean, streak: number }
    local rewards = store.slice<<Rewards>>({ key = "rewards", default = { claimedToday = false, streak = 0 } })

    local claimDaily = rewards.action({
        name = "Rewards.claimDaily",
        run = function(data): (Rewards?, string | number)
            if data.claimedToday then
                return nil, "AlreadyClaimed"
            end
            return { claimedToday = true, streak = data.streak + 1 }, data.streak + 1
        end,
    })

    --- end
    store.loadAsync(player.UserId)
    --- page
    local first = store.apply(player.UserId, claimDaily) -- no argument
    -- first = { ok = true, value = 1, data = { claimedToday = true, streak = 1 } }
    local again = store.apply(player.UserId, claimDaily)
    -- again = { ok = false, reason = "Refused", detail = "AlreadyClaimed" }
    --- end
    return first, again
end
