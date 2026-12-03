-- Types of the examples of the user documentation: the code blocks of the pages are copies of
-- fixtures, which are analysed and run like any file of the repository.
local Kura = require("../../../src")
local Testing = require("../../../src/testing")

-- What `syncPage` found on one page.
export type Synced = {
    -- The page with every marked block replaced by what its fixture shows.
    text: string,
    -- The fixtures the page shows, in order.
    shown: { string },
    -- A block with no example, a marker with no block, a fixture that does not exist.
    problems: { string },
}

-- One build of a game on a server of a memory world, for the specs of the migrations page
-- (`playBuild`): its store, what its declarations returned, and `leave`, which saves and releases
-- the player as when they leave the server.
export type Build<H> = {
    store: Kura.Store,
    handles: H,
    leave: () -> (),
}

-- The part of Roblox's Vector3 the examples of the serializers read, for the analysis, which runs with no
-- Roblox type. A game has the real one; the specs hand in the Vector3 of `@lune/roblox`.
export type Vector3 = { X: number, Y: number, Z: number }
export type Vector3Class = { new: (x: number, y: number, z: number) -> Vector3 }

-- A store on a server of a memory world, for the specs of the concept pages (`openStore`), and what
-- the key of a record holds: `data` (the slices) and `meta`, as the pages show it.
export type Opened = {
    world: Testing.MemoryWorld,
    store: Kura.Store,
    stored: (id: Kura.Id) -> { [unknown]: unknown },
}

-- The core and the receipts module as a game requires them, for the examples that show the require.
export type Library = typeof(require("../../../src"))
export type ReceiptsModule = typeof(require("../../../modules/receipts"))

-- A player as the examples use one: a game hands over its Player.
export type Player = { UserId: number }

return nil
