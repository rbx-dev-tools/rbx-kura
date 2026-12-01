-- Transfers page: items a player drops and another picks up.

--- page
local PlayerData = require("../../../../src") -- shown: local PlayerData = require(game:GetService("ServerStorage").PlayerData)

type Bag = { swords: { [string]: { dropped: boolean } } }

return function(playerData: PlayerData.PlayerData, inbox: PlayerData.Inbox)
    local drops = PlayerData.createDrops(playerData, inbox) -- before any player is loaded
    local NO_SWORDS: Bag = { swords = {} }
    local bag = playerData.slice({ key = "bag", default = NO_SWORDS })
    -- A dropped sword stays in the record, so it stays listed here.
    bag.uniques(function(data)
        local held: { [string]: boolean } = {}
        for id in data.swords do
            held[id] = true
        end
        return held
    end)
    -- Marks a sword as dropped, or not. It moves no value: the sword stays in the record.
    local function mark(name: string, dropped: boolean)
        return bag.operation({
            name = name,
            run = function(data, item: { id: string }): (Bag?, string?)
                local sword = data.swords[item.id]
                if sword == nil or sword.dropped == dropped then
                    return nil, "NotThere"
                end
                sword.dropped = dropped
                return data, nil
            end,
        })
    end
    -- The debit of a pick-up takes a dropped sword out of the dropper; the credit gives it.
    local take = bag.operation({
        name = "Bag.take",
        run = function(data, item: { id: string }): (Bag?, string?)
            local sword = data.swords[item.id]
            if sword == nil or not sword.dropped then
                return nil, "NotThere"
            end
            data.swords[item.id] = nil
            return data, nil
        end,
    })
    local add = bag.operation({
        name = "Bag.add",
        run = function(data, item: { id: string })
            data.swords[item.id] = { dropped = false }
            return data, nil
        end,
    })
    local sword = drops.kind({
        name = "Bag.sword",
        drop = mark("Bag.drop", true),
        restore = mark("Bag.restore", false),
        transfer = inbox.transfer({ name = "Bag.pickUp", debit = take, credit = add }),
    })

    return {
        bag = bag,
        add = add,
        -- The item id first, then the arguments the four operations are given.
        drop = function(userId: number, swordId: string): PlayerData.Result<nil>
            return drops.drop(userId, sword, swordId, { id = swordId })
        end,
        pickUp = function(pickerId: number, swordId: string): PlayerData.Pending<nil>
            return drops.pickUp(pickerId, swordId)
        end,
        takeBack = drops.takeBack,
        onGround = drops.onGround,
    }
end
