-- Declares a slice in the registry of an instance (requirement A2): `key` and `default` are
-- enough, every other part has a default. Raises on a declaration that cannot work: a key used
-- twice, a default its own validator refuses or a data store would not take, a slice a record
-- migration declared before it removes.
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local checkSlice = require("./checkSlice")
local inferValidator = require("./inferValidator")

local WEAK_KEYS = table.freeze({ __mode = "k" })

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
    local entry: SliceTypes.Entry = {
        key = key,
        site = definition.site,
        default = definition.default,
        studio = definition.studio,
        validate = definition.validate or inferValidator(definition.default),
        totals = definition.totals or {},
        uniques = definition.uniques,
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
    setmetatable(entry.sizes, WEAK_KEYS)
    setmetatable(entry.checked, WEAK_KEYS)
    setmetatable(entry.heights, WEAK_KEYS)
    -- A default is checked whole, stored form included, whatever the option says (I6).
    local reason, detail = checkSlice(entry, entry.default, true)
    if reason == nil and entry.studio ~= nil then
        reason, detail = checkSlice(entry, entry.studio, true)
    end
    if reason ~= nil then
        error(`a default of slice "{key}" is refused ({reason}): {detail or ""}`, 0)
    end
    registry.slices[key] = entry
    table.insert(registry.order, key)
    return entry
end

return declareSlice
