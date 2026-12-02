-- The pair of versions a save writes a slice in (requirement S3, design 30.5, 33.2).
--
-- With `rollout = "atOnce"` (or no rollout), the newest pair: the length of its serializer list and of
-- its migration list. With `rollout = "twoStep"`, the newest pair whose switch is on
-- (`pairSwitch`), among the pairs this build can write: a serializer entry of its list (0 included)
-- and a migration version from which every step above declares `down`. Newest is the higher
-- migration version first, then the higher serializer version: the pairs builds write only grow in
-- both. When the newest pair's switch is on, or no writable pair's switch is, the newest pair.
--
-- While the switches cannot be read (`switchOn` answers nil: before the first read, or stale), a
-- save keeps writing what it would have: the pair this server last chose for the slice while
-- they could be read, else `kept` (the pair the record held at the load), when this build can
-- write it, else the newest pair. Pure but for `registry.lastPairs`, which it keeps up to date.
local SliceTypes = require("./SliceTypes")
local pairSwitch = require("./pairSwitch")

type Pair = SliceTypes.Pair

local function writePair(registry: SliceTypes.Registry, entry: SliceTypes.Entry, kept: Pair?): Pair
    local newest: Pair = { serializer = #entry.serializers, version = #entry.migrations }
    local switchOn = registry.switchOn
    if registry.rollout ~= "twoStep" or switchOn == nil then
        return newest
    end
    -- The lowest migration version this build can write: every step above it has a way back.
    local lowest = newest.version
    while lowest > 0 and entry.migrations[lowest].down ~= nil do
        lowest -= 1
    end
    local function writable(pair: Pair?): boolean
        return pair ~= nil
            and pair.serializer >= 0
            and pair.serializer <= newest.serializer
            and pair.version >= lowest
            and pair.version <= newest.version
    end
    local last = registry.lastPairs or {}
    registry.lastPairs = last
    for version = newest.version, lowest, -1 do
        for serializer = newest.serializer, 0, -1 do
            local on = switchOn(pairSwitch(entry.key, serializer, version))
            if on == nil then
                -- The switches cannot be read: write what this server last chose, or what was stored.
                local chosen = last[entry.key]
                if chosen ~= nil and writable(chosen) then
                    return chosen
                elseif kept ~= nil and writable(kept) then
                    return { serializer = kept.serializer, version = kept.version }
                end
                return newest
            elseif on then
                local pair: Pair = { serializer = serializer, version = version }
                last[entry.key] = pair
                return pair
            end
        end
    end
    last[entry.key] = newest
    return newest
end

return writePair
