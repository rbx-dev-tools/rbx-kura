-- Types the pieces of the test game share inside one server.
local AdapterTypes = require("../adapters/AdapterTypes")
local GameTypes = require("./GameTypes")
local SimTypes = require("../sim/SimTypes")
local WorldTypes = require("../sim/WorldTypes")

-- One visit of one player. State is keyed by the user id, never by the Player object: `instance`
-- only tells two visits of the same player apart.
export type Slot = {
    userId: number,
    instance: string,
    session: AdapterTypes.Session?,
    -- The server saw the player leave.
    left: boolean,
    -- The visit is over: the release finished, the session was lost or the load failed.
    done: boolean,
}

export type Context = {
    world: WorldTypes.World,
    server: WorldTypes.Server,
    adapter: AdapterTypes.Adapter,
    platform: GameTypes.Platform,
    random: SimTypes.Prng,
    -- The build this server runs.
    build: GameTypes.Build,
    -- Nil until the library has started on this server.
    library: AdapterTypes.Library?,
    slots: { [number]: Slot },
    -- Ids of the items lying on the ground of this server, oldest first. The ground is memory only.
    floor: { string },
    -- Records an event of this server about a player. `ghost` is set when the real player is not
    -- on this server any more: the server acts on a profile it should no longer serve.
    record: (userId: number, fields: SimTypes.EventFields) -> (),
}

-- One action of a player with a live session. `args` is what a scenario asked for, if anything.
export type Action = (
    context: Context,
    slot: Slot,
    session: AdapterTypes.Session,
    args: GameTypes.ActionArgs?
) -> ()

return nil
