-- S3 in a two-step deployment (design 30.5): a build writes the pair of versions a tool switched on,
-- so a server of the build before it never meets a record it cannot read while that pair is the
-- newest one switched on. Judged from the tools `rollOut` and `rollBack` (capability `twoStep`),
-- whose detail is the pair `serializer<c>.v<m>` they switched, and from the pair each write of a game
-- server stored the game's data in (`StoredProfile.pair`).
--
-- - No load is refused with `NewerData` once a pair is switched on and until a newer pair is: the
--   first pair switched on is the one of the build already live (the first step of the page
--   "Deploying a format change"), and the new build writes it until its own is on.
-- - No game server writes a pair above the newest one switched on: one whose serializer version or
--   migration version is higher, which the build of that pair cannot read. A rollback that takes
--   the newest pair off leaves the servers one poll of the rollout key to see it: writes within
--   `ROLLOUT_BOUND_SECONDS` of it are not judged. After that bound, a record a server of the newer
--   build writes again is readable by the older build.
-- - A write that leaves the record's pair and data as the write before it left them stores no pair:
--   the lock write of a load never changes the data (design 6.1), so a record left in the newer pair
--   across a rollback is written back as it was until the first save encodes it again
--   (`twoStepRollout` seed 2 on kura-renew20, a player away from before the rollback to after it).
--
-- That a record the older build refused stays as it was is judged for every refusal by
-- `checkRefusedLoads` (no write of that server changes it) and `checkSchema` (no server writes over
-- a record migrated by a build it does not know).
local AdapterTypes = require("../adapters/AdapterTypes")
local InvariantFormat = require("./InvariantFormat")
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")

type Pair = AdapterTypes.StoredPair

local function parsePair(text: string): Pair?
    local serializer, version = string.match(text, "^serializer(%d+)%.v(%d+)$")
    local c, v = tonumber(serializer), tonumber(version)
    if c == nil or v == nil then
        return nil
    end
    return { serializer = c, version = v }
end

-- Whether a build that writes `newest` cannot read `pair`.
local function above(pair: Pair, newest: Pair): boolean
    return pair.serializer > newest.serializer or pair.version > newest.version
end

local checkTwoStep: InvariantTypes.Check = function(facts, report)
    -- Every pair a tool named, and whether its switch is on now.
    local named: { [string]: Pair } = {}
    local on: { [string]: boolean } = {}
    -- The newest pair switched on: the higher migration version, then the higher serializer version.
    local newest: Pair? = nil
    -- Whether a pair newer than the first one was ever switched on, and when the newest pair last
    -- went down (a rollback).
    local rose = false
    local loweredAt: number? = nil
    -- The pair and the data each key held after its last write.
    local held: { [string]: { pair: Pair?, dataText: string } } = {}

    local function violate(rule: string, t: number, server: string?, user: number?, detail: string)
        table.insert(
            report.violations,
            { id = "S3", rule = rule, t = t, server = server, user = user, detail = detail }
        )
    end

    for _, event in facts.events do
        local tool = event.kind == "tool" and event.result == "done"
        local pair = if tool and event.detail then parsePair(event.detail) else nil
        if pair ~= nil and event.detail and (event.id == "rollOut" or event.id == "rollBack") then
            local before = newest
            named[event.detail] = pair
            on[event.detail] = event.id == "rollOut"
            newest = nil
            for name, candidate in named do
                local current = newest
                if not on[name] then
                    continue
                elseif
                    current == nil
                    or candidate.version > current.version
                    or (candidate.version == current.version and candidate.serializer > current.serializer)
                then
                    newest = candidate
                end
            end
            local now = newest
            if before ~= nil and now ~= nil and above(now, before) then
                rose = true
            end
            if before ~= nil and (now == nil or above(before, now)) then
                loweredAt = event.t
            end
        elseif event.kind == "loadFailed" and event.result == "NewerData" and newest ~= nil and not rose then
            violate(
                "a load was refused with NewerData before a newer pair was switched on",
                event.t,
                event.server,
                event.user,
                "the newer build wrote a pair the older one cannot read"
            )
        end
        local commit = facts.commitAt[event.seq]
        local limit = newest
        local stored = if commit ~= nil then commit.stored.pair else nil
        local before = if commit ~= nil then held[commit.key] else nil
        if commit ~= nil and limit ~= nil and stored ~= nil and commit.server ~= SimFormat.TOOLS_OWNER then
            local settled = loweredAt == nil or commit.t >= loweredAt + InvariantFormat.ROLLOUT_BOUND_SECONDS
            local kept = before ~= nil
                and before.dataText == commit.dataText
                and before.pair ~= nil
                and before.pair.serializer == stored.serializer
                and before.pair.version == stored.version
            if settled and not kept and above(stored, limit) then
                violate(
                    "a save wrote a pair above the newest one switched on",
                    commit.t,
                    commit.server,
                    commit.user,
                    `stored serializer{stored.serializer}.v{stored.version}, newest on serializer{limit.serializer}.v{limit.version}`
                )
            end
        end
        if commit ~= nil then
            held[commit.key] = { pair = stored, dataText = commit.dataText }
        end
    end
end

return checkTwoStep
