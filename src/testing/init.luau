-- What a game's own Lune specs use (requirements A8, A15), as an entry of its own: a game requires
-- it from its specs (`require(PlayerData.testing)`), and the graph of the library a game ships
-- (`init.luau` one folder up) never loads the memory world.
--
--   local Testing = require("../vendor/rbx-playerdata/src/testing")
--   local world = Testing.createMemoryWorld()
--   local playerData = PlayerData.createPlayerData(world.server("server-a"), config)
--   world.failNext("UpdateAsync", "u1234567890", "after") -- the write lands, the call fails
--   expect(playerData.saveAsync(1234567890)).toBe("Unknown")
--
-- `docs/getting-started.md` ("Test your operations") shows the whole of it.
local TestingTypes = require("@self/TestingTypes")
local checkDeclarations = require("@self/checkDeclarations")
local createMemoryWorld = require("@self/createMemoryWorld")

export type MemoryWorld = TestingTypes.MemoryWorld
export type FailWhen = TestingTypes.FailWhen
export type FailOp = TestingTypes.FailOp

return table.freeze({
    checkDeclarations = checkDeclarations,
    -- A simulated experience: data stores in memory, servers, one clock the test moves, and
    -- failures injected on demand (`failNext`, `setOutage`, `stop`, `freeze`).
    createMemoryWorld = createMemoryWorld,
})
