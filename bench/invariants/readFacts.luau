-- Reads a recorded history once into the facts every check needs: the writes to each profile key
-- as the adapter understands them, the life of each server, and what the stores hold at rest.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameFormat = require("../game/GameFormat")
local GameTypes = require("../game/GameTypes")
local InvariantTypes = require("./InvariantTypes")
local ScenarioTypes = require("../scenarios/ScenarioTypes")
local asTable = require("../../src/libraries/asTable")
local readGameData = require("../game/readGameData")
local stableEncode = require("../fakes/stableEncode")

type HolderChange = { seq: number, server: string? }

local function readFacts(result: ScenarioTypes.RunResult): InvariantTypes.Facts
    local adapter: AdapterTypes.Adapter = result.adapter
    local events = result.world.history.events
    local commits: { [string]: { InvariantTypes.ProfileCommit } } = {}
    local endedAt: { [string]: number } = {}
    local frozen: { [string]: { InvariantTypes.Interval } } = {}
    local serverOfJob: { [string]: string } = {}
    local holders: { [number]: { HolderChange } } = {}
    local finalProfiles: { [number]: GameTypes.GameData } = {}
    local finalChest: GameTypes.ChestData = { deposits = {}, items = {} }
    local restAt = result.seconds

    local function holderChanged(user: number, seq: number, server: string?)
        local changes = holders[user] or {}
        holders[user] = changes
        local last = changes[#changes]
        if last == nil or last.server ~= server then
            table.insert(changes, { seq = seq, server = server })
        end
    end

    for _, event in events do
        local server = event.server
        if event.kind == "serverStart" and server and event.id then
            serverOfJob[event.id] = server
        elseif (event.kind == "crash" or event.kind == "shutdownEnd") and server then
            endedAt[server] = event.t
        elseif event.kind == "freeze" and server then
            local intervals = frozen[server] or {}
            frozen[server] = intervals
            table.insert(intervals, { from = event.t, to = restAt })
        elseif event.kind == "thaw" and server then
            local intervals = frozen[server]
            intervals[#intervals].to = event.t
        elseif event.kind == "loaded" and server and event.user and not adapter.locksInKey then
            holderChanged(event.user, event.seq, server)
        elseif event.kind == "commit" and server and event.key then
            if event.store == adapter.store then
                local stored = adapter.readStored(event.value)
                local user = adapter.userOf(event.key)
                local commit: InvariantTypes.ProfileCommit = {
                    seq = event.seq,
                    t = event.t,
                    server = server,
                    key = event.key,
                    user = user,
                    stored = stored,
                    dataText = if stored.data then stableEncode(stored.data) else "",
                    holder = if stored.holder then serverOfJob[stored.holder] else nil,
                }
                local list = commits[event.key] or {}
                commits[event.key] = list
                table.insert(list, commit)
                if user ~= nil then
                    if stored.data then
                        finalProfiles[user] = stored.data
                    else
                        finalProfiles[user] = nil
                    end
                    if adapter.locksInKey then
                        holderChanged(user, event.seq, commit.holder)
                    end
                end
            elseif event.store == GameFormat.WORLD_STORE then
                -- The chests only ever gain entries, so their union over every write is what they hold.
                local fields = asTable(event.value)
                local read = readGameData({
                    deposits = if fields then fields.deposits else nil,
                    items = if fields then fields.items else nil,
                })
                if read then
                    for id, amount in read.deposits do
                        finalChest.deposits[id] = amount
                    end
                    for id in read.items do
                        finalChest.items[id] = true
                    end
                end
            end
        end
    end

    return {
        adapter = adapter,
        events = events,
        failures = result.world.scheduler.failures,
        restAt = restAt,
        commits = commits,
        endedAt = endedAt,
        frozen = frozen,
        finalProfiles = finalProfiles,
        finalChest = finalChest,
        holderAt = function(user: number, seq: number): string?
            local holder: string? = nil
            local changes: { HolderChange } = holders[user] or {}
            for _, change in changes do
                if change.seq > seq then
                    break
                end
                holder = change.server
            end
            return holder
        end,
    }
end

return readFacts
