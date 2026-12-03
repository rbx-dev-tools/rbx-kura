-- Transfers page: items a player drops and another picks up.

--- page
local Drops = require("../../../../modules/drops") -- shown: local Drops = require(game:GetService("ServerStorage").Packages.Drops)
local Inbox = require("../../../../modules/inbox") -- shown: local Inbox = require(game:GetService("ServerStorage").Packages.Inbox)
local Kura = require("../../../../src") -- shown: local Kura = require(game:GetService("ServerStorage").Packages.Kura)

type Bag = { swords: { [string]: { dropped: boolean } } }

return function(store: Kura.Store, inbox: Inbox.Inbox)
    local drops = Drops.create(store, inbox) -- before any player is loaded
    local bag = store.slice<<Bag>>({
        key = "bag",
        default = { swords = {} },
        valuables = {
            -- A dropped sword stays in the record, so it stays listed here.
            swords = function(data)
                local held: { [string]: boolean } = {}
                for id in data.swords do
                    held[id] = true
                end
                return held
            end,
        },
    })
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
        --- piece calls
        -- The item id first, then the arguments the four operations are given.
        drop = function(userId: number, swordId: string): Kura.Result<nil>
            return drops.drop(userId, sword, swordId, { id = swordId })
        end,
        pickUp = function(pickerId: number, swordId: string): Kura.Pending<nil>
            return drops.pickUp(pickerId, swordId)
        end,
        --- end piece
        takeBack = drops.takeBack,
        onGround = drops.onGround,
    }
end
