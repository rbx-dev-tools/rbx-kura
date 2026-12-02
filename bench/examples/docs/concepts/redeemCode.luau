-- Slices and operations page, Once per player: a grant a player gets once keeps what was claimed in
-- a field of its own slice, changed in the same write as the coins.
local DocsTypes = require("../DocsTypes")
local Kura = require("../../../../src")

return function(store: Kura.Store, player: DocsTypes.Player)
    --- page
    local CODES = { SUMMER = 50 } -- the game's codes and what each gives

    type Coins = { balance: number, claimed: { [string]: boolean } }
    local coins = store.slice<<Coins>>({ key = "coins", default = { balance = 0, claimed = {} } })

    local redeemCode = coins.operation({
        name = "Coins.redeemCode",
        run = function(data, code: string): (Coins?, string | number)
            local gift = CODES[code]
            if gift == nil then
                return nil, "UnknownCode"
            elseif data.claimed[code] then
                return nil, "AlreadyClaimed"
            end
            data.claimed[code] = true -- `data` is a copy: yours to change
            data.balance += gift
            return data, gift
        end,
    })

    --- end
    store.loadAsync(player.UserId)
    --- page
    local first = store.apply(player.UserId, redeemCode, "SUMMER")
    -- first = { ok = true, value = 50, data = { balance = 50, claimed = { SUMMER = true } } }
    local again = store.apply(player.UserId, redeemCode, "SUMMER")
    -- again = { ok = false, reason = "Refused", detail = "AlreadyClaimed" }
    --- end
    return first, again
end
