-- Studio and testing page: a game's spec that keeps the snapshots of its slices and replays them.
-- It writes into a folder of the ignored `.scratch/`, where a game writes into `snapshots/` at the
-- root of its repository. Requiring this file runs it; its spec requires it.
-- CI starts with no `.scratch/`, so the files are written there too.
local WRITTEN_IN_CI = true

--- page
local Kura = require("../../../../src") -- shown: local Kura = require("../vendor/rbx-playerdata/src")
local Testing = require("../../../../src/testing") -- shown: local Testing = require("../vendor/rbx-playerdata/src/testing")
local declareCoins = require("../recipes/coins") -- shown: local declareCoins = require("../src/server/declareCoins")
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local SNAPSHOTS = ".scratch/docs-snapshots" -- shown: local SNAPSHOTS = "snapshots"

-- Every slice of the game, as its servers declare them.
local function declareAll(store: Kura.Store)
    declareCoins(store)
end

-- The library touches no file itself: it is handed these.
local files: Testing.SnapshotFiles = {
    read = function(path: string): string?
        return if fs.isFile(path) then fs.readFile(path) else nil
    end,
    write = function(path: string, contents: string)
        local folder = string.match(path, "^(.*)/[^/]*$")
        if folder ~= nil and not fs.isDir(folder) then
            fs.writeDir(folder)
        end
        fs.writeFile(path, contents)
    end,
    list = function(folder: string): { string }
        return if fs.isDir(folder) then fs.readDir(folder) else {}
    end,
}
local json: Testing.Json = {
    encode = function(value: unknown): string
        return serde.encode("json", value, true)
    end,
    decode = function(text: string): unknown
        return serde.decode("json", text)
    end,
}

-- Keeps the stored form of every serializer entry and of the newest migration version of each slice.
-- On a developer's machine a missing file is written, to be committed; in CI it fails.
Testing.snapshot({
    declare = declareAll,
    folder = SNAPSHOTS,
    files = files,
    json = json,
    samples = { coins = { { balance = 250 } } },
    writeMissing = process.env.CI == nil or WRITTEN_IN_CI, -- shown: writeMissing = process.env.CI == nil,
})
--- piece replay
-- Loads every kept sample, of every past version, in this build.
Testing.checkMigrations({ declare = declareAll, folder = SNAPSHOTS, files = files, json = json })
--- end piece
--- end

return true
