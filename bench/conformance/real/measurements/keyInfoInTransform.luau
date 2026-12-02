-- What the time away of A20 rests on (design 29.5): the key info a transform is given belongs to the
-- value it is given, on its first run and on the run made again after a stale read, so the stamp a
-- transform folds into a record is the stamp of the write that produced that value. And the key's
-- `CreatedTime` survives a write whose transform returns no user ids and no metadata.
--
-- Three rounds as `staleCacheCommit`, on the key the runner writes from outside the server, a rising
-- count `n`: wait out the cache, read the key (the cache now holds that count and its key info),
-- wait two and a half seconds while the service moves on, then `UpdateAsync` with a transform that
-- keeps, at every run, the count it was given and the `Version` and `UpdatedTime` of its key info,
-- and last a read without the cache. The versions of the key cannot tell which value a version held
-- (the service keeps one per UTC hour), so each observation is checked against all the others:
-- the runner writes each count once, so a `Version` seen with two counts, or a later count with an
-- earlier `UpdatedTime`, is key info of another value. The writes of the transform itself carry a
-- mark and repeat the count they saw: they are left out of the comparison.
--
-- Then, on a key of its own: a write with metadata, a write whose transform returns the value
-- alone, and a read without the cache: the three `CreatedTime` must be one.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local asTable = require("../../../../src/libraries/asTable")
local awaitOutside = require("../awaitOutside")
local numberField = require("../../../fakes/numberField")

local ROUNDS = 3
-- Longer than the 4 seconds a server may serve a value from its cache.
local EXPIRY_SECONDS = 4.5
local STALE_SECONDS = 2.5
local CREATED_KEY = "keyInfoCreated"

-- One value seen with its key info: where (`read`, `run`, `fresh`), the count, and the stamps.
type Seen = { at: string, n: number, version: string?, updatedMs: number?, ours: boolean }

local function observe(at: string, value: unknown, version: string?, updatedMs: number?): Seen
    local fields = asTable(value)
    return {
        at = at,
        n = numberField(value, "n", -1),
        version = version,
        updatedMs = updatedMs,
        ours = fields ~= nil and fields.keyInfoRound ~= nil,
    }
end

-- What one observation says against every other one of the runner's values.
local function judge(seen: Seen, all: { Seen }): string
    if seen.version == nil or seen.updatedMs == nil then
        return if seen.n == -1 then "absent" else "noInfo"
    elseif seen.ours then
        return "ours"
    end
    for _, other in all do
        local otherMs = other.updatedMs
        if other.ours or other.version == nil or otherMs == nil then
            continue
        end
        if other.version == seen.version and other.n ~= seen.n then
            return "otherValue"
        elseif other.n > seen.n and otherMs < seen.updatedMs then
            return "otherTime"
        elseif other.n < seen.n and otherMs > seen.updatedMs then
            return "otherTime"
        end
    end
    return "matches"
end

local measurement: RealTypes.Measurement = {
    name = "keyInfoInTransform",
    question = "A20",
    fake = "every run of a transform is given the key info of the value it is given, the cached one "
        .. "included; CreatedTime stays when a transform returns no user ids or metadata",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store = context.engine, context.store
        local all: { Seen } = {}
        local errors: { string } = {}
        local key = RealFormat.OUTSIDE_CACHE_KEY
        local outside = awaitOutside(context, key) ~= nil
        for round = 1, if outside then ROUNDS else 0 do
            engine.wait(EXPIRY_SECONDS)
            local primed, primedInfo = store:GetAsync(key)
            table.insert(
                all,
                observe("read", primed, primedInfo and primedInfo.Version, primedInfo and primedInfo.UpdatedTime)
            )
            engine.wait(STALE_SECONDS)
            xpcall(function()
                store:UpdateAsync(key, function(value: unknown, info)
                    table.insert(all, observe("run", value, info and info.Version, info and info.UpdatedTime))
                    return { n = numberField(value, "n", -1), keyInfoRound = round }
                end)
            end, function(raised: unknown)
                table.insert(errors, string.sub(tostring(raised), 1, RealFormat.MESSAGE_LENGTH))
            end)
            local fresh, freshInfo = engine.getUncached(context.storeName, key)
            table.insert(
                all,
                observe("fresh", fresh, freshInfo and freshInfo.Version, freshInfo and freshInfo.UpdatedTime)
            )
        end
        local counts: { [string]: number } =
            { matches = 0, otherValue = 0, otherTime = 0, noInfo = 0, absent = 0, ours = 0 }
        local runs, wrongRuns = 0, 0
        local verdicts: { string } = {}
        for index, seen in all do
            local verdict = judge(seen, all)
            counts[verdict] += 1
            verdicts[index] = `{seen.at}: {verdict}`
            if seen.at == "run" and verdict ~= "ours" and verdict ~= "absent" then
                runs += 1
                wrongRuns += if verdict == "matches" then 0 else 1
            end
        end

        -- `CreatedTime` across a write that returns the value alone.
        local first: number?, second: number?, read: number? = nil, nil, nil
        local createdProblem: string? = nil
        xpcall(function()
            local _, made = store:UpdateAsync(CREATED_KEY, function()
                return { n = 1 }, nil, { probe = "keyInfoInTransform" }
            end)
            first = if made ~= nil then made.CreatedTime else nil
            engine.wait(1)
            local _, bare = store:UpdateAsync(CREATED_KEY, function()
                return { n = 2 }
            end)
            second = if bare ~= nil then bare.CreatedTime else nil
            local _, info = engine.getUncached(context.storeName, CREATED_KEY)
            read = if info ~= nil then info.CreatedTime else nil
        end, function(raised: unknown)
            createdProblem = string.sub(tostring(raised), 1, RealFormat.MESSAGE_LENGTH)
        end)
        local createdKept = first ~= nil and first == second and first == read

        local wrong = counts.otherValue + counts.otherTime + counts.noInfo
        local reading: string
        if wrong > 0 then
            reading = `NOT ITS VALUE'S: {wrong} of {#all} observations, {wrongRuns} of {runs} runs of the transform, `
                .. "had key info of another value; the time away of A20 stays closed until design 6.5 answers it"
        elseif runs == 0 then
            reading = "no run of the transform could be checked: no write came from outside the server"
        else
            reading = `the key info belonged to the value in {runs} of {runs} runs of the transform and in every `
                .. "read around them"
        end
        reading ..= if createdKept
            then "; CreatedTime kept across a write that returned no key info"
            else "; CreatedTime NOT kept across a write that returned no key info"
        return {
            reading = reading,
            fields = {
                observations = all,
                verdicts = verdicts,
                counts = counts,
                errors = errors,
                created = {
                    first = first,
                    afterBareWrite = second,
                    read = read,
                    kept = createdKept,
                    error = createdProblem,
                },
            },
        }
    end,
}

return measurement
