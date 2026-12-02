-- Types of the examples of the user documentation: the code blocks of the pages are copies of
-- fixtures, which are analysed and run like any file of the repository.
local Kura = require("../../../src")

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

return nil
