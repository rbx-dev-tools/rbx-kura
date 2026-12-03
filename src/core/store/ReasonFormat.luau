-- The reasons each call of the store can answer (requirement A13), the same lists as the types of
-- `ResultTypes.luau`: the analysis checks that every entry belongs to its type, and
-- `reasonsPerCall.spec` that every member of the type is listed. `narrowReason` checks each
-- answer against its list. The first entry of a list is what stands in, outside tests, for a
-- reason a call answered against its type (a bug of the library, reported): a reason that
-- asks the game to try again later.
local ResultTypes = require("../../ResultTypes")
local asStrings = require("../../libraries/asStrings")

local UPDATE: { ResultTypes.UpdateReason } = {
    "Refused",
    "NotLoaded",
    "Releasing",
    "WrongKind",
    "Busy",
    "Closed",
    "OnHold",
    "PluginFailed",
    "Limited",
    "Raised",
    "Yielded",
    "Invalid",
    "TooLarge",
}

local APPLY: { ResultTypes.ApplyReason } = {
    "Refused",
    "NotLoaded",
    "Releasing",
    "WrongKind",
    "Busy",
    "Closed",
    "OnHold",
    "PluginFailed",
    "Limited",
    "Raised",
    "Yielded",
    "Invalid",
    "TooLarge",
    "UnknownOperation",
    "NotConfirmed",
    "Closing",
}

local STEPS: { ResultTypes.StepsReason } = {
    "Refused",
    "NotLoaded",
    "Releasing",
    "WrongKind",
    "Busy",
    "Closed",
    "OnHold",
    "PluginFailed",
    "Limited",
    "Raised",
    "Yielded",
    "Invalid",
    "TooLarge",
    "UnknownOperation",
    "NotConfirmed",
    "Closing",
    "SeveralRecords",
}

local LOAD: { ResultTypes.LoadReason } = {
    "Timeout",
    "Closing",
    "Cancelled",
    "ReadFailed",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
    "Held",
    "Unresolved",
    "WrongKind",
    "NotLoaded",
    "NotListed",
}

local WAIT: { ResultTypes.WaitReason } = {
    "Timeout",
    "Closing",
    "Cancelled",
    "ReadFailed",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
    "Held",
    "Unresolved",
    "WrongKind",
    "NotLoaded",
    "NotListed",
    "Left",
}

local VIEW: { ResultTypes.ViewReason } = {
    "ReadFailed",
    "Closing",
    "Limited",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
}

local TELEPORT: { ResultTypes.TeleportRefusal } = {
    "SaveFailed",
    "NotLoaded",
    "Closing",
    "Releasing",
    "Busy",
    "SaveUnknown",
    "NotOwned",
    "SendFailed",
    "ReloadFailed",
}

local CREATE_RECORD: { ResultTypes.CreateRecordReason } = {
    "Timeout",
    "Closing",
    "Cancelled",
    "ReadFailed",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
    "Held",
    "Unresolved",
    "WrongKind",
    "NotLoaded",
    "NotListed",
    "Busy",
    "Duplicate",
    "TooMany",
    "Raised",
    "SaveFailed",
    "SaveUnknown",
}

local DELETE_RECORD: { ResultTypes.DeleteRecordReason } = {
    "Busy",
    "WrongKind",
    "Closing",
    "NotLoaded",
    "NotListed",
    "Raised",
    "SaveFailed",
    "SaveUnknown",
}

local RESET: { ResultTypes.ResetReason } = {
    "Timeout",
    "Closing",
    "Cancelled",
    "ReadFailed",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
    "Held",
    "Unresolved",
    "WrongKind",
    "Releasing",
    "Busy",
    "SaveFailed",
    "SaveUnknown",
}

local ERASE: { ResultTypes.EraseReason } = {
    "Timeout",
    "Closing",
    "Cancelled",
    "ReadFailed",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
    "Held",
    "Unresolved",
    "WrongKind",
    "Busy",
    "SaveFailed",
    "SaveUnknown",
}

local QUARANTINE: { ResultTypes.QuarantineReason } = { "ReadFailed", "Closing" }

local REPAIR: { ResultTypes.RepairReason } = { "SaveFailed", "Closing", "Invalid", "Held", "Busy" }

local EXPORT: { ResultTypes.ExportReason } = { "Closing", "MigrationFailed" }

local VERSIONS: { ResultTypes.VersionsReason } = { "ReadFailed", "Closing" }

local RESTORE: { ResultTypes.RestoreReason } = {
    "Timeout",
    "Closing",
    "Cancelled",
    "ReadFailed",
    "Corrupt",
    "MissingField",
    "NewerData",
    "MigrationFailed",
    "Yielded",
    "UnknownKeys",
    "Erased",
    "OtherMode",
    "Held",
    "Unresolved",
    "WrongKind",
    "Invalid",
    "Busy",
    "SaveFailed",
    "SaveUnknown",
}

local ALLOW: { ResultTypes.AllowReason } = { "Refused", "Limited", "Closed" }

local BLOCK: { ResultTypes.BlockReason } = { "Busy", "Closed", "OnHold", "Limited" }

return {
    UPDATE = UPDATE,
    APPLY = APPLY,
    STEPS = STEPS,
    LOAD = LOAD,
    WAIT = WAIT,
    VIEW = VIEW,
    TELEPORT = TELEPORT,
    CREATE_RECORD = CREATE_RECORD,
    DELETE_RECORD = DELETE_RECORD,
    RESET = RESET,
    ERASE = ERASE,
    QUARANTINE = QUARANTINE,
    REPAIR = REPAIR,
    EXPORT = EXPORT,
    VERSIONS = VERSIONS,
    RESTORE = RESTORE,
    ALLOW = ALLOW,
    BLOCK = BLOCK,
    -- Which type each list is, for `reasonsPerCall.spec` and the reasons page: the list, its
    -- reasons as plain strings, the name of its type in `ResultTypes.luau`, and the calls that
    -- answer it.
    CALLS = {
        { list = "UPDATE", reasons = asStrings(UPDATE), type = "UpdateReason", calls = { "slice.update" } },
        { list = "APPLY", reasons = asStrings(APPLY), type = "ApplyReason", calls = { "apply", "forPlayer().apply" } },
        {
            list = "STEPS",
            reasons = asStrings(STEPS),
            type = "StepsReason",
            calls = { "applyAll", "forPlayer().applyAll" },
        },
        { list = "LOAD", reasons = asStrings(LOAD), type = "LoadReason", calls = { "loadAsync" } },
        {
            list = "WAIT",
            reasons = asStrings(WAIT),
            type = "WaitReason",
            calls = { "waitForLoadAsync", "forPlayer().waitForLoadAsync" },
        },
        { list = "VIEW", reasons = asStrings(VIEW), type = "ViewReason", calls = { "viewAsync" } },
        { list = "TELEPORT", reasons = asStrings(TELEPORT), type = "TeleportRefusal", calls = { "teleportAsync" } },
        {
            list = "CREATE_RECORD",
            reasons = asStrings(CREATE_RECORD),
            type = "CreateRecordReason",
            calls = { "createRecordAsync" },
        },
        {
            list = "DELETE_RECORD",
            reasons = asStrings(DELETE_RECORD),
            type = "DeleteRecordReason",
            calls = { "deleteRecordAsync" },
        },
        { list = "RESET", reasons = asStrings(RESET), type = "ResetReason", calls = { "resetAsync" } },
        { list = "ERASE", reasons = asStrings(ERASE), type = "EraseReason", calls = { "eraseAsync" } },
        {
            list = "QUARANTINE",
            reasons = asStrings(QUARANTINE),
            type = "QuarantineReason",
            calls = { "readQuarantineAsync" },
        },
        { list = "REPAIR", reasons = asStrings(REPAIR), type = "RepairReason", calls = { "repairCorruptAsync" } },
        { list = "EXPORT", reasons = asStrings(EXPORT), type = "ExportReason", calls = { "exportAsync" } },
        { list = "VERSIONS", reasons = asStrings(VERSIONS), type = "VersionsReason", calls = { "listVersionsAsync" } },
        { list = "RESTORE", reasons = asStrings(RESTORE), type = "RestoreReason", calls = { "restoreAsync" } },
        { list = "ALLOW", reasons = asStrings(ALLOW), type = "AllowReason", calls = { "an allow hook" } },
        {
            list = "BLOCK",
            reasons = asStrings(BLOCK),
            type = "BlockReason",
            calls = { "a plug-in's moveBlocked, changeBlocked or allow" },
        },
    },
}
