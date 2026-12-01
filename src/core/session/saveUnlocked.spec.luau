-- Write 2 of the `unlocked` mode, row by row (design 18.2).
local RecordTypes = require("../record/RecordTypes")
local SessionTypes = require("./SessionTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local saveUnlocked = require("./saveUnlocked")
local writeRecord = require("../record/writeRecord")

local MINE = "job-a#1"
local WRITTEN: RecordTypes.Written = { build = "1", server = "job-a", place = 1234567890, at = 1800000000 }

local function input(revision: number, changed: { [string]: boolean }?): SessionTypes.SaveInput
    return {
        sessionId = MINE,
        epoch = 0,
        revision = revision,
        slices = { settings = { volume = revision }, keybinds = { jump = "W" } },
        changed = changed or { settings = true },
        migrations = { "settings/louder" },
        isUnknownMigration = function(listed: string): boolean
            return listed == "settings/quieter"
        end,
        release = false,
        releaseRevisions = {},
        savedRevision = 0,
        written = WRITTEN,
        mergeZones = function(zones: { [string]: unknown }): { [string]: unknown }
            return zones
        end,
    }
end

local function stored(last: RecordTypes.LastSession?, erased: number?, migrations: { string }?): { [string]: unknown }
    return writeRecord({
        format = 1,
        data = { settings = { volume = 0 }, keybinds = { jump = "Space" } },
        meta = {
            owner = { sessionId = nil, epoch = 0, renewCount = 0 },
            lastSession = last,
            migrations = migrations or {},
            written = WRITTEN,
            erased = erased,
        },
        zones = {},
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("a complete state replaces another server's, and keeps the slices it does not declare", function(expect)
        local record, seen = saveUnlocked(input(2), stored({ session = "job-b#4", revision = 9 }, nil))
        expect.equal(seen.outcome, "Saved")
        if record == nil then
            error("nothing written")
        end
        expect.equal(record.data, { settings = { volume = 2 }, keybinds = { jump = "Space" } })
        expect.equal(record.meta.lastSession, { session = MINE, revision = 2 })
        expect.equal(record.meta.owner.sessionId, nil, "no owner, ever")
        expect.equal(record.meta.migrations, { "settings/louder" })
    end)

    spec.test("an absent key is written; a late copy of an older save writes nothing", function(expect)
        local created = saveUnlocked(input(1), nil)
        expect.truthy(created ~= nil, "the first save writes the record")
        local late, seen = saveUnlocked(input(3), stored({ session = MINE, revision = 4 }, nil))
        expect.equal(late, nil)
        expect.equal(seen.outcome, "Saved", "a later save of this session is already there (E2)")
    end)

    spec.test("an erased record or a value that is not a record is never written", function(expect)
        local erased, seen = saveUnlocked(input(1), stored(nil, 1800000000))
        expect.equal(erased, nil)
        expect.equal(seen.outcome, "NotOwned")
        local strange, other = saveUnlocked(input(1), { hello = "world" })
        expect.equal(strange, nil)
        expect.equal(other.outcome, "NotOwned")
    end)

    spec.test("a record a newer build migrated is never written over with an older shape", function(expect)
        local newer, seen = saveUnlocked(input(2), stored(nil, nil, { "settings/quieter" }))
        expect.equal(newer, nil)
        expect.equal(seen.outcome, "NotOwned", "the session ends instead")
        local known = saveUnlocked(input(2), stored(nil, nil, { "settings/louder", "keybinds/other" }))
        expect.truthy(known ~= nil, "known migrations, and those of slices this build does not declare, pass")
    end)
    spec.test("only the slices this session changed are written; the others keep the key's value", function(expect)
        local record = saveUnlocked(input(2, { keybinds = true }), stored(nil, nil, { "settings/old" }))
        if record == nil then
            error("nothing written")
        end
        expect.equal(record.data.settings, { volume = 0 }, "a slice only read is never written over another's change")
        expect.equal(record.data.keybinds, { jump = "W" })
        expect.equal(record.meta.migrations, { "settings/old" }, "a migration is listed with the slice it shaped")
        local first = saveUnlocked(input(1, {}), nil)
        if first == nil then
            error("nothing written")
        end
        expect.equal(first.data, {}, "a first visit with nothing changed writes no template")
        local shaped = saveUnlocked(input(1), nil)
        expect.equal(shaped and shaped.meta.migrations, { "settings/louder" })
    end)

    spec.test("a record of the session mode is never written", function(expect)
        local function sessionRecord(owner: string?, epoch: number, release: boolean): { [string]: unknown }
            return writeRecord({
                format = 1,
                data = { settings = { volume = 0 } },
                meta = {
                    owner = { sessionId = owner, epoch = epoch, renewCount = 0 },
                    release = if release then { target = "job-c#1", targetEpoch = epoch, by = "job-d#1" } else nil,
                    migrations = {},
                    written = WRITTEN,
                },
                zones = {},
            })
        end
        for _, value in
            { sessionRecord("job-c#1", 2, false), sessionRecord(nil, 2, false), sessionRecord(nil, 0, true) }
        do
            local record, seen = saveUnlocked(input(1), value)
            expect.equal(record, nil)
            expect.equal(seen.outcome, "NotOwned")
        end
    end)
end
