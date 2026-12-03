-- The worlds of the test game: one slice for the index of a player and the creation of a world
-- (`TransferGameTypes.Realm`), and the operations of both ways of creating a world
-- (`docs/transactions.md`, "A world and its index"):
--
--   Realm.claim   the player lists a world as ready; refuses one already listed. With
--                 `Realm.found`, one transaction on an instance that holds players and worlds.
--   Realm.intend  the player lists a world as being created; refuses one already listed. The
--                 first write of the pattern of two instances, saved before the world is touched.
--   Realm.found   the world is created for its owner. Idempotent: a world already created for the
--                 same owner is left as it is, so a creation finished twice creates it once; one
--                 created for another owner refuses.
--   Realm.ready   the player's entry goes from "creating" to "ready"; an entry already ready is
--                 left as it is.
local TransferGameTypes = require("./TransferGameTypes")
local TransferTypes = require("./TransferTypes")
local shaped = require("./shaped")

type Realm = TransferGameTypes.Realm
type WorldState = TransferGameTypes.WorldState

local DEFAULT: Realm = { worlds = {}, next = 0, owner = 0, founded = 0 }
local WORLD: TransferGameTypes.WorldArgs = { world = "" }
local FOUND: TransferGameTypes.FoundArgs = { owner = 0 }

local function listed(realm: Realm, world: string, state: WorldState): Realm
    local worlds = table.clone(realm.worlds)
    worlds[world] = state
    return { worlds = worlds, next = realm.next + 1, owner = realm.owner, founded = realm.founded }
end

local function list(state: WorldState): (data: unknown, args: unknown) -> (unknown, unknown)
    return function(data: unknown, args: unknown): (unknown, unknown)
        local realm, world = shaped(DEFAULT, data), shaped(WORLD, args).world
        if realm.worlds[world] ~= nil then
            return nil, "Exists"
        end
        return listed(realm, world, state), nil
    end
end

local function ready(data: unknown, args: unknown): (unknown, unknown)
    local realm, world = shaped(DEFAULT, data), shaped(WORLD, args).world
    local now = realm.worlds[world]
    if now == nil then
        return nil, "NotThere"
    end
    local worlds = table.clone(realm.worlds)
    worlds[world] = "ready"
    return { worlds = worlds, next = realm.next, owner = realm.owner, founded = realm.founded }, nil
end

local function found(data: unknown, args: unknown): (unknown, unknown)
    local realm, owner = shaped(DEFAULT, data), shaped(FOUND, args).owner
    if realm.founded > 0 and realm.owner ~= owner then
        return nil, "Taken"
    end
    local founded = if realm.founded > 0 then realm.founded else 1
    return { worlds = realm.worlds, next = realm.next, owner = owner, founded = founded }, nil
end

local function declareRealm(core: TransferTypes.Core)
    core.slice({ key = "realm", default = DEFAULT })
    core.operation({ name = "Realm.claim", slice = "realm", run = list("ready") })
    core.operation({ name = "Realm.intend", slice = "realm", run = list("creating") })
    core.operation({ name = "Realm.ready", slice = "realm", run = ready })
    core.operation({ name = "Realm.found", slice = "realm", run = found })
end

return declareRealm
