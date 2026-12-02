-- The types of the golden records (requirement A35): full keys a build of a version wrote, which
-- every later build must load with nothing lost.
local KuraTypes = require("../../src/KuraTypes")
local ServiceTypes = require("../../src/core/services/ServiceTypes")

-- One key as the data store held it: its store, its key, and its value (data, format and meta),
-- buffers as `{ "$buffer": "<base64>" }` (`encodeSnapshot`).
export type Key = { store: string, key: string, value: unknown }

-- A value a load of the record must give: every field written must be there with its value; a
-- field a later default adds is allowed (`findLost`).
export type Read = { id: string, slice: string, value: unknown }

-- One golden case: a name, what it holds, the keys, the reads, and the records the profile and the
-- world list after their loads (ids as `store.idOf` writes them).
export type Case = {
    name: string,
    about: string,
    keys: { Key },
    reads: { Read },
    listed: { string },
    members: { number },
}

-- The slices of the golden build (`declareGolden`).
export type Coins = { balance: number }
export type Bag = { owned: { [string]: boolean }, items: { string } }
export type Settings = { music: boolean, volume: number }
export type Level = { level: number }
export type Packed = { stars: number, title: string }
export type Build = { blocks: number }
export type Plot = { score: number }

-- The golden build on one server (`declareGolden`).
export type Golden = {
    services: ServiceTypes.Services,
    store: KuraTypes.Store,
    coins: KuraTypes.Slice<Coins>,
    bag: KuraTypes.Slice<Bag>,
    settings: KuraTypes.Slice<Settings>,
    packed: KuraTypes.Slice<Packed>,
    build: KuraTypes.Slice<Build>,
    plot: KuraTypes.Slice<Plot>,
    -- The level as this build declares it, or as the build before its migration did (`legacy`).
    level: KuraTypes.Slice<Level>?,
    legacyLevel: KuraTypes.Slice<number>?,
}

return nil
