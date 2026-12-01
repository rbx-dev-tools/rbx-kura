-- Declares a slice in the registry of an instance (requirement A2): `key` and `default` are
-- enough, every other part has a default. Raises on a declaration that cannot work: a key used
-- twice, a default its own validator refuses or a data store would not take, a slice a record
-- migration declared before it removes. Its totals and its uniques are declared afterwards, on
-- its handle (`declareTotal`, `declareUniques`).
local LibraryFormat = require("../../libraries/LibraryFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local checkSlice = require("./checkSlice")
local failureVerb = require("../../libraries/failureVerb")
local inferValidator = require("./inferValidator")

local function declareSlice(registry: SliceTypes.Registry, definition: SliceTypes.Definition): SliceTypes.Entry
    local key = definition.key
    if type(key) ~= "string" or key == "" then
        error("a slice needs a key: a string that is not empty", 0)
    elseif registry.slices[key] ~= nil then
        error(
            `the slice "{key}" is declared twice: at {registry.slices[key].site or "?"} and at {definition.site or "?"}`,
            0
        )
    elseif definition.default == nil then
        error(`the slice "{key}" needs a default`, 0)
    end
    local names: { [string]: boolean } = {}
    local migrations: { PlayerDataTypes.Migration } = definition.migrations or {}
    for _, migration in migrations do
        local prefix = SliceFormat.RECORD_MIGRATION_PREFIX
        if names[migration.name] or string.find(migration.name, SliceFormat.MIGRATION_SEPARATOR, 1, true) then
            error(`the migration "{migration.name}" of slice "{key}" is named twice or holds a slash`, 0)
        elseif string.sub(migration.name, 1, #prefix) == prefix then
            error(
                `the migration "{migration.name}" of slice "{key}" starts with "{prefix}", kept for record migrations`,
                0
            )
        end
        names[migration.name] = true
    end
    -- A record migration removes the slices it reads and does not write: declaring one of them
    -- after it is the same mistake as declaring it before, which `declareRecordMigration` refuses.
    local moves: { PlayerDataTypes.RecordMigration } = registry.recordMigrations or {}
    for _, moved in moves do
        if table.find(moved.reads, key) ~= nil and table.find(moved.writes, key) == nil then
            error(`the slice "{key}" is declared, and the record migration "{moved.name}" removes it`, 0)
        end
    end
    local codec = definition.codec
    local inferred, explain = inferValidator(definition.default)
    local validate: (value: unknown) -> boolean = definition.validate or inferred
    local entry: SliceTypes.Entry = {
        key = key,
        kind = definition.kind,
        site = definition.site,
        default = definition.default,
        studio = definition.studio,
        validate = validate,
        explain = if definition.validate == nil then explain else nil,
        totals = {},
        migrations = migrations,
        encode = if codec then codec.encode else nil,
        decode = if codec then codec.decode else nil,
        maxBytes = definition.maxBytes or SliceFormat.SLICE_MAX_BYTES,
        refuseBuffers = definition.refuseBuffers == true,
        encodeJson = registry.encodeJson,
        freezeValues = definition.freezeValues ~= false,
        writes = definition.writes or "copy",
        doubleRun = definition.doubleRun == true,
        replayCheck = definition.replayCheck == true,
        validateEveryWrite = definition.validateEveryWrite == true,
        -- Weak keys: a table no value of the slice holds any more is forgotten (design 19.4).
        checked = {},
        heights = {},
        sizes = {},
    }
    setmetatable(entry.sizes, LibraryFormat.WEAK_KEYS)
    setmetatable(entry.checked, LibraryFormat.WEAK_KEYS)
    setmetatable(entry.heights, LibraryFormat.WEAK_KEYS)
    -- A default is checked whole, stored form included, whatever the option says (I6). The check
    -- runs the game's validator and codec: through the yield check, as everywhere else (A12).
    for _, value in { entry.default, entry.studio } do
        -- Kept through annotated upvalues: the old solver widens a literal union a generic returns.
        local reason: SliceTypes.CheckRefusal? = nil
        local detail: string? = nil
        local failure = callGame(true, function()
            reason, detail = checkSlice(entry, value, true)
        end)
        if failure ~= nil then
            error(
                `a default of slice "{key}" could not be checked: its code {failureVerb(failure.kind)}: {failure.traceback}`,
                0
            )
        elseif reason ~= nil then
            error(`a default of slice "{key}" is refused ({reason}): {detail or ""}`, 0)
        end
    end
    registry.slices[key] = entry
    table.insert(registry.order, key)
    return entry
end

return declareSlice
