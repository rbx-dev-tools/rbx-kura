-- The unique items of the test game: the slice, its valuable `items`, and the operations of a
-- hand-over and of a drop. An item on the ground is still in `items`, so it stays among the unique
-- items of the record: dropping moves nothing, picking up is the transfer.
local DropTypes = require("../../modules/drops/DropTypes")
local InboxTypes = require("../../modules/inbox/InboxTypes")
local TransferGameTypes = require("./TransferGameTypes")
local TransferTypes = require("./TransferTypes")
local shaped = require("./shaped")

type Bag = TransferGameTypes.Bag
type ItemArgs = TransferGameTypes.ItemArgs

type Declared = TransferTypes.BagTransfers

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

local function declareBag(core: TransferTypes.Core, inbox: InboxTypes.Inbox, drops: DropTypes.Drops): Declared
    core.slice({
        key = "bag",
        default = DEFAULT,
        valuables = {
            items = function(data: unknown): { [string]: boolean }
                local held: { [string]: boolean } = {}
                for id in shaped(DEFAULT, data).items do
                    held[id] = true
                end
                return held
            end,
        },
    })
    core.operation({ name = "Bag.mint", slice = "bag", run = mint })
    local give = core.operation({ name = "Bag.give", slice = "bag", run = turn("held", nil, true) })
    local take = core.operation({ name = "Bag.take", slice = "bag", run = turn("ground", nil, true) })
    local receiveItem = core.operation({ name = "Bag.receive", slice = "bag", run = receive })
    -- A despawn: the item stays among the unique items of the record, marked as destroyed, so that
    -- a destruction is declared and counted, never a silent loss.
    core.operation({ name = "Bag.despawn", slice = "bag", run = turn("held", "despawned", false) })
    local markDropped = core.operation({ name = "Bag.drop", slice = "bag", run = turn("held", "ground", false) })
    local unmark = core.operation({ name = "Bag.restore", slice = "bag", run = turn("ground", "held", false) })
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
