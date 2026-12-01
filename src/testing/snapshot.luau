-- The snapshot test (requirements S8, S9, design 30.8), for a Lune spec of a game: it keeps, in the
-- game's repository, the stored form of the samples of every slice under each codec entry
-- (`<folder>/<slice>/codec<n>.json`) and at each migration version (`v<m>.json`), and fails on
-- what an append-only list forbids:
--
--   * every kept `codec<i>.json` needs entry i, which must decode each stored form and encode it
--     back into the same form: an entry edited, removed or swapped fails, naming the slice, the
--     entry, the sample and the first difference;
--   * the newest entry must also encode today's samples (the default, the studio value, then
--     `samples`) into what its file keeps;
--   * a kept `v<m>.json` above the migration list is a step removed.
--
-- The file of the newest entry and the file of the newest version are written when missing, with
-- `writeMissing`; in CI (`writeMissing` false) a missing file fails. A kept file is never written
-- again (decision 30.11): a deliberate change before release deletes it in the same commit. The
-- `v<m>.json` files are the history `checkMigrations` replays; this test does not compare them.
-- A retired slice writes nothing (it has no samples) but its kept files are checked. Raises once,
-- with every failure.
local NamingTypes = require("../core/naming/NamingTypes")
local SliceTypes = require("../core/slices/SliceTypes")
local TestingTypes = require("./TestingTypes")
local checkCodecFile = require("./checkCodecFile")
local declaredRegistry = require("./declaredRegistry")
local describeDifference = require("./describeDifference")
local listsOf = require("../core/slices/listsOf")
local othersOf = require("./othersOf")
local readSnapshotFile = require("./readSnapshotFile")
local sliceFiles = require("./sliceFiles")
local sliceKeys = require("./sliceKeys")
local storedSamples = require("./storedSamples")

local function snapshot(options: TestingTypes.SnapshotOptions)
    local registry = declaredRegistry(options.declare)
    local files, json = options.files, options.json
    local problems: { string } = {}

    local function writeMissing(path: string, contents: { [string]: unknown })
        if options.writeMissing then
            files.write(path, json.encode(contents))
        else
            table.insert(
                problems,
                `{path} is missing, and writeMissing is false (CI): run the specs locally to write it, and commit it`
            )
        end
    end

    -- The newest entry against its kept file: the same samples, encoded the same.
    local function compareSamples(key: string, number: number, file: TestingTypes.SnapshotFile, stored: { unknown })
        if #file.stored ~= #stored then
            table.insert(
                problems,
                `{key}: codec{number}.json keeps {#file.stored} samples and the slice gives {#stored}: the samples, the default or the studio value changed`
            )
            return
        end
        for position, kept in file.stored do
            local difference = describeDifference(kept, stored[position])
            if difference ~= nil then
                table.insert(
                    problems,
                    `{key} entry {number} encodes sample {position} otherwise than codec{number}.json keeps it, {difference}: an entry was edited, or the sample changed`
                )
            end
        end
    end

    for _, key in sliceKeys(registry) do
        -- Every key of `sliceKeys` is declared in the registry.
        local lists = listsOf(registry, key) :: SliceTypes.Lists
        local entry = registry.slices[key]
        local kind: NamingTypes.RecordKind = lists.kind or "player"
        local folder = `{options.folder}/{key}`
        local found = sliceFiles(files, folder)
        local newest, version = #lists.codecs, #lists.migrations
        local stored = if entry ~= nil
            then storedSamples(entry, if options.samples ~= nil then options.samples[key] else nil, json, problems)
            else nil
        for _, number in found.codecs do
            local path = `{folder}/codec{number}.json`
            if number < 1 or number > newest then
                table.insert(
                    problems,
                    `{key}: codec{number}.json exists but the list has {newest} entries: an entry was removed`
                )
                continue
            end
            local file, problem = readSnapshotFile(files, json, path, key)
            if file == nil or file.codec ~= number then
                table.insert(
                    problems,
                    problem or `{path} says it is the file of entry {if file then file.codec else "?"}`
                )
                continue
            end
            checkCodecFile(key, number, lists.codecs[number], file, json, problems)
            if number == newest and stored ~= nil then
                compareSamples(key, number, file, stored)
            end
        end
        for _, number in found.versions do
            if number > version then
                table.insert(
                    problems,
                    `{key}: v{number}.json exists but the list has {version} steps: a step was removed`
                )
            end
        end
        if stored == nil then
            continue
        end
        if newest > 0 and table.find(found.codecs, newest) == nil then
            writeMissing(`{folder}/codec{newest}.json`, { slice = key, codec = newest, stored = stored })
        end
        if table.find(found.versions, version) == nil then
            writeMissing(`{folder}/v{version}.json`, {
                slice = key,
                version = version,
                codec = newest,
                others = othersOf(registry, key, kind),
                stored = stored,
            })
        end
    end
    if #problems > 0 then
        error(`the snapshot test failed (S8, S9):\n{table.concat(problems, "\n")}`, 0)
    end
end

return snapshot
