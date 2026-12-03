-- Worlds and the indexes that list them, across the stored records of players and worlds, at rest
-- (`docs/transactions.md`, "A world and its index"). A world is real to the game when its record
-- says it was created (`founded` above 0) and its owner's index lists it as "ready".
--
--   T4  an index lists as "ready" a world that was never created, or created for another player
--       (an index that points to no world)
--   T4  an entry is still "creating" once every player came back (a creation stuck for ever)
--   T4  a world was created and no index lists it, or two indexes list it, or it was created
--       twice (a world created twice)
--   T2  a creation reported done is not in the keys, or one reported failed is
--
-- Returns how many worlds were created, and how many world records hold no world: a load wrote
-- them and no creation filled them, which costs a key and hides nothing.
local TradeTypes = require("./TradeTypes")
local TransferGameTypes = require("../transfers/TransferGameTypes")
local shaped = require("../transfers/shaped")

local SAMPLE: TransferGameTypes.Realm = { worlds = {}, next = 0, owner = 0, founded = 0 }
local PLAYER_PREFIX = "player/u"
local WORLD_PREFIX = "world/w"

type Listed = { owner: number, state: TransferGameTypes.WorldState, times: number }

local function checkRealms(
    stored: { TradeTypes.Stored },
    creations: { TradeTypes.Creation },
    violations: { TradeTypes.Violation }
): (number, number)
    local function breach(id: string, rule: string, detail: string)
        table.insert(violations, { id = id, rule = rule, detail = detail })
    end
    local listed: { [string]: Listed } = {}
    local worlds: { [string]: TransferGameTypes.Realm } = {}
    for _, one in stored do
        local data = one.record.data.realm
        local realm = if data ~= nil then shaped(SAMPLE, data) else SAMPLE
        if string.sub(one.name, 1, #PLAYER_PREFIX) == PLAYER_PREFIX then
            local owner = tonumber(string.sub(one.name, #PLAYER_PREFIX + 1)) or 0
            for world, state in realm.worlds do
                local seen = listed[world]
                local current: TransferGameTypes.WorldState = if state == "creating" then "creating" else "ready"
                local entry: Listed = { owner = owner, state = current, times = 1 }
                if seen ~= nil then
                    entry.times = seen.times + 1
                end
                listed[world] = entry
            end
        elseif string.sub(one.name, 1, #WORLD_PREFIX) == WORLD_PREFIX then
            worlds[string.sub(one.name, #WORLD_PREFIX + 1)] = realm
        end
    end

    local created, shells = 0, 0
    for world, entry in listed do
        local realm = worlds[world]
        if entry.times > 1 then
            breach("T4", "a world was created twice", `{world} is listed by {entry.times} indexes`)
        end
        if entry.state == "creating" then
            breach("T4", "a world creation never finished", `{world} of {entry.owner} is still "creating"`)
        elseif realm == nil or realm.founded == 0 then
            breach("T4", "an index points to no world", `{world} of {entry.owner} is "ready" and was never created`)
        elseif realm.owner ~= entry.owner then
            breach("T4", "an index points to no world", `{world} of {entry.owner} was created for {realm.owner}`)
        end
    end
    for world, realm in worlds do
        if realm.founded == 0 then
            shells += 1
        else
            created += 1
            if realm.founded > 1 then
                breach("T4", "a world was created twice", `{world} was founded {realm.founded} times`)
            end
            if listed[world] == nil then
                breach("T4", "a world was created twice", `{world} of {realm.owner} exists and no index lists it`)
            end
        end
    end

    for _, creation in creations do
        local pending = creation.pending
        local entry = listed[creation.world]
        local applied = entry ~= nil and entry.state == "ready"
        local status = if pending ~= nil then pending.status() else nil
        if status == "done" and not applied then
            breach("T2", "a creation reported done is not in the keys", creation.world)
        elseif status == "failed" and applied then
            -- A second request with the same id fails while the first applies: not a breach.
            local requests = 0
            for _, other in creations do
                requests += if other.world == creation.world then 1 else 0
            end
            if requests == 1 then
                breach("T2", "a creation reported failed is in the keys", creation.world)
            end
        end
    end
    return created, shells
end

return checkRealms
