-- Types of the tools of an instance (requirements X2, X5, design 32.8): what an admin command
-- reads of a player's data. The public ones are named from `PlayerDataTypes`.
local NamingTypes = require("../naming/NamingTypes")
local ResultTypes = require("../../ResultTypes")

-- What one record of an export is: "found", with its slices; "absent", its key holds nothing (a
-- slot listed while it was being created, or a key removed); "refused", it could not be read or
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

-- Every record of a player (a data-access request, X5): the profile first, then the slots and
-- member records its index lists, in the order they were created.
export type PlayerExport = { userId: number, records: { ExportedRecord } }

-- The calls of an instance for an admin command (`createToolsApi`).
export type ToolsApi = {
    exportAsync: (userId: number) -> ResultTypes.Result<PlayerExport>,
}

return nil
