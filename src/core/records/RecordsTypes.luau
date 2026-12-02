-- Types of the records of a player (N7, N8, design 29.3): the index of a profile, the members of
-- a world, the kinds a game declares, and what the calls on them answer.
local NamingTypes = require("../naming/NamingTypes")

-- Where the creation or the deletion of a record stands (N8). "creating": written and saved
-- before the record's key is; "ready": the key was written; "deleting": written and saved before
-- the record is fenced and its key removed.
export type IndexState = "creating" | "ready" | "deleting"

-- One record of the index of a profile, by its key in the player's own store ("s2", "wplot").
-- `order` counts the creations of the player, so a list keeps the order they were made in.
export type IndexEntry = { state: IndexState, order: number }

-- The zone `index` of a profile.
export type Index = { [string]: IndexEntry }

-- One player of the zone `members` of a world. "creating": written and saved before the member
-- record exists, at `since` (seconds on the clock of the server that wrote it); "ready": the
-- member record was written.
export type MemberState = "creating" | "ready"
export type MemberEntry = { state: MemberState, since: number }

-- The zone `members` of a world, by user id written as a string (a key of a stored table).
export type Members = { [string]: MemberEntry }

-- What a repair of a load made of an entry an earlier session left under way (N8, `announceRepair`):
-- the record exists and is ready, the entry left with no record behind it, or the deletion finished.
export type RepairOutcome = "Ready" | "Dropped" | "Deleted"

-- The kinds of records a game declares (`Config.kinds`) and their bounds. A kind not declared
-- is refused at every call that names it.
export type SlotRules = { maxSlots: number }
export type MemberRules = { maxRecords: number }
export type Kinds = { slot: SlotRules?, member: MemberRules? }

-- What `kinds` is declared with: each bound has its default.
export type KindsConfig = { slot: { maxSlots: number? }?, member: { maxRecords: number? }? }

-- One record of a player, as `listRecords` answers it.
export type Listed = { id: string, subject: NamingTypes.Subject, state: IndexState }

-- One player of a world, as `listMembers` answers it.
export type Member = { userId: number, state: MemberState }

-- A slot or a member record an id names (`ownedRecord`): its subject, its player, its key in the
-- player's own store, and the world of a member record.
export type Owned = { subject: NamingTypes.Subject, userId: number, key: string, world: string? }

-- What the fence of a deletion found in the key (`fenceRecord`).
export type Fenced = "Fenced" | "Absent" | "Held" | "Busy" | "Failed"

-- What the write of a repair found in the key (`repairCorruptRecord`).
export type RepairSeen = "Repaired" | "Absent" | "NotCorrupt"

return nil
