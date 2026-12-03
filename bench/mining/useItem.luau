-- One use of an item a record holds already, the same for both libraries: crafting a tool from a
-- block (an operation on the player's record), or a trade that moves the item to another player,
-- into the world's chest, onto its ground, or from the world back to the player. Runs in the
-- server's queue of trades. Yields; says whether it was done.
local KuraTypes = require("../../src/KuraTypes")
local MiningFormat = require("./MiningFormat")
local MiningTypes = require("./MiningTypes")
local exhaustiveMatch = require("../../src/libraries/exhaustiveMatch")

type Items = MiningTypes.Items

-- The item as a slice of items holds it: a block or a tool. Nil when `held` has neither.
local function oneOf(held: Items?, item: string): Items?
    if held == nil then
        return nil
    elseif held.blocks[item] then
        return { blocks = { [item] = true }, tools = {} }
    elseif held.tools[item] then
        return { blocks = {}, tools = { [item] = true } }
    end
    return nil
end

local function useItem(
    kit: MiningTypes.Kit,
    queue: (job: () -> ()) -> (),
    userId: number,
    item: string,
    use: MiningTypes.Use,
    other: number?
): boolean
    local done = false
    queue(function()
        local t = kit.transactions
        local world = MiningFormat.WORLD
        local steps: { KuraTypes.OperationStep } = {}
        if use == "take" then
            local inChest = oneOf(kit.worlds.read(world, kit.chest), item)
            local onGround = oneOf(kit.worlds.read(world, kit.ground), item)
            if inChest ~= nil then
                steps = { t.step(world, kit.unstore, inChest), t.step(userId, kit.gain, inChest) }
            elseif onGround ~= nil then
                steps = { t.step(world, kit.pick, onGround), t.step(userId, kit.gain, onGround) }
            end
        else
            local one = oneOf(kit.players.read(userId, kit.bag), item)
            if one == nil then
                return
            elseif use == "craft" then
                done = next(one.blocks) ~= nil and kit.players.apply(userId, kit.craft, item).ok
                return
            elseif use == "give" then
                if other ~= nil then
                    steps = { t.step(userId, kit.spend, one), t.step(other, kit.gain, one) }
                end
            elseif use == "chest" then
                steps = { t.step(userId, kit.spend, one), t.step(world, kit.store, one) }
            elseif use == "drop" then
                steps = { t.step(userId, kit.spend, one), t.step(world, kit.drop, one) }
            else
                exhaustiveMatch(use)
            end
        end
        if #steps == 0 then
            return
        end
        local result = t.transact(steps).awaitAsync()
        local name = if result.ok then `use.{use}.done` else `use.{use}.{result.reason}`
        kit.counters[name] = (kit.counters[name] or 0) + 1
        done = result.ok
    end)
    return done
end

return useItem
