-- The unique items of the test game: the slice, its `uniques`, and the operations of a hand-over
-- and of a drop. An item on the ground is still in `items`, so it stays among the uniques of the
-- record: dropping moves nothing, picking up is the transfer.
local DropTypes = require("../../src/modules/drops/DropTypes")
local InboxTypes = require("../../src/modules/inbox/InboxTypes")
local StandinTypes = require("../standin/StandinTypes")
local TransferGameTypes = require("./TransferGameTypes")
local shaped = require("./shaped")

type Bag = TransferGameTypes.Bag
type ItemArgs = TransferGameTypes.ItemArgs

export type Declared = { hand: InboxTypes.Transfer, items: DropTypes.Kind }

local DEFAULT: Bag = { items = {}, minted = {}, gave = {}, got = {} }
local ARGS: ItemArgs = { id = "" }

-- The bag with one item set to `state`, or removed when `state` is nil.
local function with(bag: Bag, id: string, state: string?): Bag
    local items = table.clone(bag.items)
    if state ~= nil then
        items[id] = state
    else
        items[id] = nil
    end
    return { items = items, minted = bag.minted, gave = bag.gave, got = bag.got }
end

-- An operation that turns an item from one state into another, and refuses any other item.
local function turn(from: string, to: string?, counted: boolean): (data: unknown, args: unknown) -> (unknown, unknown)
    return function(data: unknown, args: unknown): (unknown, unknown)
        local bag, id = shaped(DEFAULT, data), shaped(ARGS, args).id
        if bag.items[id] ~= from then
            return nil, "NotThere"
        end
        local new = with(bag, id, to)
        if counted then
            new.gave = table.clone(bag.gave)
            new.gave[id] = (bag.gave[id] or 0) + 1
        end
        return new, nil
    end
end

local function receive(data: unknown, args: unknown): (unknown, unknown)
    local bag, id = shaped(DEFAULT, data), shaped(ARGS, args).id
    local new = with(bag, id, "held")
    new.got = table.clone(bag.got)
    new.got[id] = (bag.got[id] or 0) + 1
    return new, nil
end

local function mint(data: unknown, args: unknown): (unknown, unknown)
    local bag, id = shaped(DEFAULT, data), shaped(ARGS, args).id
    local new = with(bag, id, "held")
    new.minted = table.clone(bag.minted)
    new.minted[id] = true
    return new, nil
end

local function declareBag(standin: StandinTypes.Standin, inbox: InboxTypes.Inbox, drops: DropTypes.Drops): Declared
    standin.slice({
        key = "bag",
        default = DEFAULT,
        uniques = function(data: unknown): { [string]: boolean }
            local held: { [string]: boolean } = {}
            for id in shaped(DEFAULT, data).items do
                held[id] = true
            end
            return held
        end,
    })
    standin.operation({ name = "Bag.mint", slice = "bag", run = mint })
    local give = standin.operation({ name = "Bag.give", slice = "bag", run = turn("held", nil, true) })
    local take = standin.operation({ name = "Bag.take", slice = "bag", run = turn("ground", nil, true) })
    local receiveItem = standin.operation({ name = "Bag.receive", slice = "bag", run = receive })
    local markDropped = standin.operation({ name = "Bag.drop", slice = "bag", run = turn("held", "ground", false) })
    local unmark = standin.operation({ name = "Bag.restore", slice = "bag", run = turn("ground", "held", false) })
    return {
        hand = inbox.transfer({ name = "Bag.hand", debit = give, credit = receiveItem }),
        items = drops.kind({
            name = "Bag.item",
            drop = markDropped,
            restore = unmark,
            transfer = inbox.transfer({ name = "Bag.pickUp", debit = take, credit = receiveItem }),
        }),
    }
end

return declareBag
