-- Recipes page: perks a player is granted and that can be taken back.
local PlayerData = require("../../../../src")

--- page
type Perks = { owned: { [string]: boolean } }

-- Call it before any player is loaded.
return function(playerData: PlayerData.PlayerData)
    local perks = playerData.slice<<Perks>>({ key = "perks", default = { owned = {} } })
    -- `data` is a private copy an operation may change in place and return.
    local grant = perks.operation({
        name = "Perks.grant",
        category = "Perks",
        run = function(data, perk: string): (Perks?, string?)
            if data.owned[perk] then
                return nil, "AlreadyOwned"
            end
            data.owned[perk] = true
            return data, nil
        end,
    })
    -- Taken back by an admin, a refund or the end of an event: an operation too, so the audit
    -- and `changed` see it.
    local revoke = perks.operation({
        name = "Perks.revoke",
        category = "Perks",
        run = function(data, perk: string): (Perks?, string?)
            if not data.owned[perk] then
                return nil, "NotOwned"
            end
            data.owned[perk] = nil
            return data, nil
        end,
    })
    local function has(userId: number, perk: string): boolean
        local held = playerData.read(userId, perks)
        return held ~= nil and held.owned[perk] == true
    end
    return { grant = grant, revoke = revoke, has = has }
end
