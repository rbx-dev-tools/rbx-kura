-- What a game's own Lune specs use (requirements A8, A15), as an entry of its own: a game requires
-- it from its specs (`require(PlayerData.testing)`), and the graph of the library a game ships
-- (`init.luau` one folder up) never loads the memory world.
--
--   local Testing = require("../vendor/rbx-playerdata/src/testing")
--   local world = Testing.createMemoryWorld()
--   local playerData = PlayerData.createPlayerData({ services = world.server("server-a"), game = "spec", dataVersion = 1 })
--   world.failNext("UpdateAsync", key, "after") -- the next write lands, and its call raises
--
-- `createMemoryWorld` gives several servers over one set of stores and one clock, with failures
-- injected on demand; `checkDeclarations` builds an instance over it and runs the declarations of
-- the game, so a collision is found before any server starts. `snapshot` keeps the stored forms of
-- every codec entry and migration version in the game's repository, and `checkMigrations` replays
-- them through the current build (S8, S9): the game hands in its file and JSON functions, so this
-- entry loads nothing of Lune.
local TestingTypes = require("@self/TestingTypes")
local checkDeclarations = require("@self/checkDeclarations")
local checkGameCode = require("@self/checkGameCode")
local checkMigrations = require("@self/checkMigrations")
local createMemoryWorld = require("@self/createMemoryWorld")
local snapshot = require("@self/snapshot")

export type MemoryWorld = TestingTypes.MemoryWorld
export type PlayersStage = TestingTypes.PlayersStage
export type FailWhen = TestingTypes.FailWhen
export type FailOp = TestingTypes.FailOp
export type SnapshotFiles = TestingTypes.SnapshotFiles
export type Json = TestingTypes.Json
export type SnapshotOptions = TestingTypes.SnapshotOptions
export type CheckMigrationsOptions = TestingTypes.CheckMigrationsOptions

return table.freeze({
    createMemoryWorld = createMemoryWorld,
    checkDeclarations = checkDeclarations,
    checkGameCode = checkGameCode,
    snapshot = snapshot,
    checkMigrations = checkMigrations,
})
