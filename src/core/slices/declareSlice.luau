-- Declares a slice in the registry of an instance (requirement A2): `key` and `default` are
-- enough, every other part has a default. Raises on a declaration that cannot work: a key used
-- twice, a default its own validator refuses or a data store would not take, a codec that is
-- neither one codec nor a list of them, a migration step with no `up` or with a label used twice
-- or reserved (design 30.6). Its totals and its uniques are declared afterwards, on
-- its handle (`declareTotal`, `declareUniques`).
local LibraryFormat = require("../../libraries/LibraryFormat")
local PlayerDataTypes = require("../../PlayerDataTypes")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local checkSlice = require("./checkSlice")
local codecList = require("./codecList")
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
    local labels: { [string]: boolean } = {}
    local migrations: { PlayerDataTypes.Migration } = definition.migrations or {}
    for version, step in migrations do
        local label = step.label
        if type(step.up) ~= "function" then
            error(`slice "{key}" step {version} needs an up function`, 0)
        elseif label ~= nil and (type(label) ~= "string" or label == "") then
            error(`slice "{key}" step {version} has a label that is not a string with text in it`, 0)
        elseif label ~= nil and labels[label] then
            error(`slice "{key}" step {version} uses the label "{label}", which an earlier step uses`, 0)
        elseif label == SliceFormat.RETIRED_LABEL then
            error(
                `slice "{key}" step {version} uses the label "{label}", kept for the step of a slice that left the game`,
                0
            )
        end
        if label ~= nil then
            labels[label] = true
        end
    end
    local codecs = codecList(key, definition.codec)
    local last = codecs[#codecs]
    local inferred, explain = inferValidator(definition.default)
    local validate: (value: unknown) -> boolean = definition.validate or inferred
    local entry: SliceTypes.Entry = {
        key = key,
        site = definition.site,
        default = definition.default,
        studio = definition.studio,
        validate = validate,
        explain = if definition.validate == nil then explain else nil,
        totals = {},
        migrations = migrations,
        codecs = codecs,
        encode = if last ~= nil then last.encode else nil,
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
