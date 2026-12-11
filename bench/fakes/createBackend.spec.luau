local DataStoreFormat = require("./DataStoreFormat")
local DataStoreTypes = require("./DataStoreTypes")
local SimFormat = require("../sim/SimFormat")
local SpecTypes = require("../spec/SpecTypes")
local createBackend = require("./createBackend")
local createPrng = require("../sim/createPrng")
local createScheduler = require("../sim/createScheduler")

return function(spec: SpecTypes.Spec)
    spec.test("Version changes at every write, and a key lists one version per UTC hour", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function() end)
        -- Second 0 of a run is an hour boundary.
        scheduler.run(10)
        local first = backend.write("s", "k", { n = 1 }, nil, "A", "SetAsync")
        scheduler.run(3599)
        local second = backend.write("s", "k", { n = 2 }, nil, "A", "SetAsync")
        expect.truthy(second.Version ~= first.Version, "a new Version at every write")
        expect.equal(#backend.versions("s", "k"), 1, "one listed version for the hour")
        expect.equal(backend.versions("s", "k")[1].version, second.Version, "which is the last write's")

        scheduler.run(3601)
        local third = backend.write("s", "k", { n = 3 }, nil, "A", "SetAsync")
        expect.truthy(third.Version ~= first.Version, "next hour, new version")
        local versions = backend.versions("s", "k")
        expect.equal(#versions, 2)
        expect.equal(versions[1].value, { n = 2 }, "the backup is the previous hour's last value")
        expect.equal(versions[1].createdMs, (SimFormat.EPOCH_SECONDS + 10) * 1000, "dated by its first write")
        expect.equal(versions[2].value, { n = 3 })

        scheduler.run(5 * 3600 + 30)
        backend.write("s", "k", { n = 4 }, nil, "A", "SetAsync")
        expect.equal(#backend.versions("s", "k"), 3, "hours without a write open no version")
    end)

    -- Requirements section 0: the real service answered no version 0.3 to 0.8 s after a key's
    -- writes, and the version before a removal 0.3 s after it.
    spec.test("GetVersionAtTimeAsync sees a version a second after it was made, and nil for a removal", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function() end)
        local function ms(seconds: number): number
            return (SimFormat.EPOCH_SECONDS + seconds) * 1000
        end
        scheduler.run(10)
        backend.write("s", "k", { n = 1 }, nil, "A", "SetAsync")
        scheduler.run(10.5)
        expect.equal(backend.versionAt("s", "k", ms(10.5)), nil, "not seen half a second after its write")
        scheduler.run(11)
        expect.equal(backend.versionAt("s", "k", ms(11)), { n = 1 }, "seen a second after")
        expect.equal(backend.versionAt("s", "k", ms(9)), nil, "nothing before the first write")

        scheduler.run(3700)
        backend.write("s", "k", { n = 2 }, nil, "A", "SetAsync")
        backend.remove("s", "k", "A")
        expect.equal(backend.versionAt("s", "k", ms(3700)), { n = 1 }, "the next hour's versions not seen yet")
        scheduler.run(3702)
        expect.equal(backend.versionAt("s", "k", ms(3702)), nil, "the removal holds no value")
        expect.equal(backend.versionAt("s", "k", ms(3699)), { n = 1 }, "the hour before")
        expect.equal(backend.versionAt("s", "k", ms(3700)), nil, "the removal replaced the version of its time")
    end)

    spec.test("UpdatedTime and CreatedTime come from the service clock", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function() end)
        scheduler.run(42.5)
        local created = backend.write("s", "k", { n = 1 }, nil, "A", "SetAsync")
        scheduler.run(100)
        local updated = backend.write("s", "k", { n = 2 }, nil, "B", "SetAsync")
        expect.equal(created.CreatedTime, (SimFormat.EPOCH_SECONDS + 42.5) * 1000)
        expect.equal(updated.CreatedTime, created.CreatedTime)
        expect.equal(updated.UpdatedTime, (SimFormat.EPOCH_SECONDS + 100) * 1000)
    end)

    spec.test("every write is reported with its writer, and values are private copies", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local commits: { DataStoreTypes.Commit } = {}
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function(commit)
            table.insert(commits, commit)
        end)
        local value = { list = { 1, 2 } }
        backend.write("s", "k", value, nil, "A", "UpdateAsync")
        table.insert(value.list, 3)
        local read = backend.read("s", "k")
        expect.equal(read, { list = { 1, 2 } }, "the store kept its own copy")
        expect.equal(#commits, 1)
        expect.equal(commits[1].writer, "A")
        expect.equal(commits[1].op, "UpdateAsync")
        backend.remove("s", "k", "B")
        expect.equal(commits[2].writer, "B")
        expect.equal(commits[2].value, nil)
        expect.equal(backend.keys("s"), {})
    end)

    spec.test("a write that names no user ids or metadata clears them", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function() end)
        local metadata: { [string]: unknown } = { origin = "spec" }
        local first = backend.write("s", "k", { n = 1 }, { 1234567890 }, "A", "SetAsync", metadata)
        expect.equal(first:GetUserIds(), { 1234567890 })
        expect.equal(first:GetMetadata(), metadata)
        local second = backend.write("s", "k", { n = 2 }, nil, "A", "UpdateAsync")
        expect.equal(second:GetUserIds(), {})
        expect.equal(second:GetMetadata(), {})
    end)

    spec.test("a value takes 4 MB, and the per-key throughput is not enforced", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function() end)
        local megabyte = string.rep("x", 1024 * 1024)
        -- Unconfirmed on the real service, so the fake lets it through: see DataStoreFormat.
        for index = 1, 5 do
            backend.write("s", "k", { index = index, blob = megabyte }, nil, "A", "SetAsync")
        end
        expect.fails(function()
            backend.write("s", "big", { blob = string.rep(megabyte, 4) }, nil, "A", "SetAsync")
        end, "a value over 4 MB")
    end)

    spec.test("a key takes 4 user ids and metadata of 299 bytes as JSON, and stores nothing past them", function(expect)
        local scheduler = createScheduler(createPrng(1))
        local backend = createBackend(scheduler, DataStoreFormat.LIMITS, function() end)
        local ids = { 1234567891, 1234567892, 1234567893, 1234567894 }
        backend.write("s", "four", { n = 1 }, ids, "A", "SetAsync")
        local fiveIds = table.clone(ids)
        table.insert(fiveIds, 1234567895)
        local problem = expect.fails(function()
            backend.write("s", "five", { n = 1 }, fiveIds, "A", "SetAsync")
        end, "5 user ids")
        expect.equal(problem, DataStoreFormat.ERROR_USER_IDS, "the error of the service")
        expect.equal((backend.read("s", "five")), nil, "nothing stored")

        -- Three one character keys and their values: the JSON is the keys and values the probes
        -- counted, plus 19 bytes of braces, quotes, colons and commas. Run gh-48810381598: 280
        -- (299 bytes as JSON) accepted, 281 (300 bytes) refused.
        local function metadataOf(total: number): { [string]: unknown }
            local values = total - 3
            local first = values - 2 * (values // 3)
            return { a = string.rep("x", first), b = string.rep("x", values // 3), c = string.rep("x", values // 3) }
        end
        backend.write("s", "m250", { n = 1 }, nil, "A", "SetAsync", metadataOf(250))
        backend.write("s", "m280", { n = 1 }, nil, "A", "SetAsync", metadataOf(280))
        local refused = expect.fails(function()
            backend.write("s", "m281", { n = 1 }, nil, "A", "SetAsync", metadataOf(281))
        end, "metadata of 300 bytes as JSON")
        expect.equal(refused, DataStoreFormat.ERROR_METADATA_SIZE, "the error of the service")
        expect.equal((backend.read("s", "m281")), nil, "nothing stored")
        -- 150 characters of U+00E9, 297 bytes of keys and values: refused, as measured.
        local twoByte: { [string]: unknown } =
            { a = string.rep("\u{E9}", 49), b = string.rep("\u{E9}", 49), c = string.rep("\u{E9}", 49) }
        expect.fails(function()
            backend.write("s", "twoByte", { n = 1 }, nil, "A", "UpdateAsync", twoByte)
        end, "150 two byte characters")
    end)
end
