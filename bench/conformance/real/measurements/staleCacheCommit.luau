-- The question that decides whether UpdateAsync can be trusted from a server with a stale cache:
-- when the transform is first given a cached value that another writer has since replaced, is it
-- run again on the current value before anything commits, or is what it computed from the stale
-- value written over the newer one?
--
-- The runner writes a rising count to the key from outside the server, a little more than once a
-- second. Each round:
--   1. waits out the cache, then reads the key with GetAsync: the cache now holds that count;
--   2. waits two and a half seconds, inside the cache window, while the service moves on;
--   3. reads what the service holds through the key's versions, which is not GetAsync's cache;
--   4. calls UpdateAsync with a transform that returns a new value built from what it was given
--      (the count it saw as `base`, and a mark of its own), never nil;
--   5. reads the key without the cache.
-- It keeps every count the transform saw, how many times it ran, what the call returned and what
-- the key held afterwards.
local RealFormat = require("../RealFormat")
local RealTypes = require("../RealTypes")
local asTable = require("../../../../src/libraries/asTable")
local awaitOutside = require("../awaitOutside")
local numberField = require("../../../fakes/numberField")

local ROUNDS = 3
-- Longer than the 4 seconds a server may serve a value from its cache.
local EXPIRY_SECONDS = 4.5
local STALE_SECONDS = 2.5

local function markOf(value: unknown): unknown
    local fields = asTable(value)
    return if fields then fields.mark else nil
end

-- The count the service holds now, read from the newest version of the key.
local function serviceCount(context: RealTypes.MeasureContext, key: string): number
    local newest: RealTypes.ListedVersion? = nil
    for _, listed in context.engine.listVersions(context.storeName, key) do
        if not listed.deleted then
            newest = listed
        end
    end
    if newest == nil then
        return -1
    end
    return numberField(context.engine.getVersion(context.storeName, key, newest.version), "n", -1)
end

-- What one round shows:
--   atomic   the transform saw the stale value, was run again on a newer one, and that committed
--   stale    the transform ran once, on the stale value, and the call returned that result as
--            committed while the service held a newer value: an update was lost
--   refused  the transform ran once on the stale value and the call raised instead of committing
--   fresh    the transform was given a value newer than the cached one: the cache was not used
--   unmoved  the service still held the cached value: nothing to learn
local function judge(primed: number, before: number, saw: { number }, ok: boolean, returnedBase: number): string
    if #saw == 0 then
        return "unmoved"
    elseif saw[1] > primed then
        return "fresh"
    elseif before <= primed then
        return "unmoved"
    elseif #saw >= 2 then
        return if saw[#saw] > primed then "atomic" else "unmoved"
    elseif not ok then
        return "refused"
    end
    return if returnedBase == primed then "stale" else "unmoved"
end

local measurement: RealTypes.Measurement = {
    name = "staleCacheCommit",
    question = "Q8",
    fake = "the first run of the transform sees the cached value; the write is refused because the key "
        .. "changed, and the transform is run again on the current value (an assumption)",
    run = function(context: RealTypes.MeasureContext): RealTypes.Measured
        local engine, store, key = context.engine, context.store, RealFormat.OUTSIDE_CACHE_KEY
        if awaitOutside(context, key) == nil then
            return { skipped = true, reading = "no write from outside the server was seen", fields = {} }
        end

        local rounds: { unknown } = {}
        local counts: { [string]: number } = { atomic = 0, stale = 0, refused = 0, fresh = 0, unmoved = 0 }
        for round = 1, ROUNDS do
            engine.wait(EXPIRY_SECONDS)
            local primed = numberField((store:GetAsync(key)), "n", -1)
            engine.wait(STALE_SECONDS)
            local before = serviceCount(context, key)

            local mark = `round{round}`
            local saw: { number } = {}
            local returned: unknown = nil
            local problem: string? = nil
            local ok = xpcall(function()
                returned = store:UpdateAsync(key, function(value: unknown)
                    local seen = numberField(value, "n", -1)
                    table.insert(saw, seen)
                    -- `n` keeps the count readable for the next round; `base` and `mark` say what
                    -- this call computed its value from.
                    return { n = seen, base = seen, mark = mark }
                end)
            end, function(raised: unknown)
                problem = string.sub(tostring(raised), 1, RealFormat.MESSAGE_LENGTH)
            end)
            local stored = engine.getUncached(context.storeName, key)

            local verdict = judge(primed, before, saw, ok, numberField(returned, "base", -1))
            counts[verdict] += 1
            table.insert(rounds, {
                cachedCount = primed,
                serviceCountBeforeUpdate = before,
                transformSaw = saw,
                runs = #saw,
                error = problem,
                returnedBase = numberField(returned, "base", -1),
                storedCount = numberField(stored, "n", -1),
                storedBase = numberField(stored, "base", -1),
                storedMark = markOf(stored),
                verdict = verdict,
            })
        end

        local reading: string
        if counts.stale > 0 then
            reading = `NOT ATOMIC in {counts.stale} of {ROUNDS} rounds: the transform ran once on the cached value `
                .. "and its result was committed over a newer value"
        elseif counts.atomic > 0 then
            reading = `atomic in {counts.atomic} of {ROUNDS} rounds: the transform first saw the cached value, was run `
                .. "again on the current one, and that result was committed"
        elseif counts.refused > 0 then
            reading = `the call raised in {counts.refused} of {ROUNDS} rounds after one run on the cached value: `
                .. "nothing stale was committed, and nothing was retried"
        elseif counts.fresh > 0 then
            reading = "the transform was given the current value every time: the cache was not used, inconclusive"
        else
            reading = "the service never moved between the cached read and the update: inconclusive"
        end
        return { reading = reading, fields = { rounds = rounds, verdicts = counts } }
    end,
}

return measurement
