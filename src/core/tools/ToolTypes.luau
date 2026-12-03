-- Types of the tools of an instance (requirements X2, X5, design 32.8): what an admin command
-- reads of a player's data. The public ones are named from `KuraTypes`.
local NamingTypes = require("../naming/NamingTypes")
local ResultTypes = require("../../ResultTypes")

-- What one record of an export is: "found", with its slices; "absent", its key holds nothing (a
-- new player, or a key removed); "refused", it could not be read or
-- decoded, and `reason` says why, as a load or a view would.
export type ExportStatus = "found" | "absent" | "refused"

-- One record of a player in an export. `data` holds every slice of the record in its stored
-- form, at the versions of this build: plain tables, numbers, strings and booleans, what a data
-- store keeps and JSON holds. Empty unless "found".
export type ExportedRecord = {
    id: number | string,
    kind: NamingTypes.RecordKind,
    status: ExportStatus,
    data: { [string]: unknown },
    reason: ResultTypes.Reason?,
    detail: string?,
}

-- Every record of a player (a data-access request, X5): the profile, the one record of a player.
export type PlayerExport = { userId: number, records: { ExportedRecord } }

-- One version a record's key keeps (X2): its name, when it was made, in milliseconds since the
-- Unix epoch on the service's clock (one per UTC hour, requirements section 0), and whether it is
-- the version a removal left.
export type RecordVersion = { version: string, createdMs: number, deleted: boolean }

-- What `restoreAsync` is told. `notErased`: the operator states that the player was not erased,
-- which alone lets a key that holds nothing now be restored (X2, X5): Roblox's automatic erasure
-- leaves no mark.
export type RestoreOptions = { notErased: boolean? }

-- What the fence of an erasure found in the key (`fenceRecord`).
export type Fenced = "Fenced" | "Absent" | "Held" | "Busy" | "Failed"

-- What the write of a repair found in the key (`repairCorruptRecord`).
export type RepairSeen = "Repaired" | "Absent" | "NotCorrupt"

-- The calls of an instance for an admin command (`createToolsApi`).
export type ToolsApi = {
    exportAsync: (userId: number) -> ResultTypes.Result<PlayerExport>,
    listVersionsAsync: (id: number | string, fromMs: number?, toMs: number?) -> ResultTypes.Result<{ RecordVersion }>,
    restoreAsync: (
        id: number | string,
        atMs: number,
        options: RestoreOptions?
    ) -> ResultTypes.Result<ResultTypes.SaveOutcome>,
}

return nil
