-- Declares a slice in the registry of an instance (requirement A2): `key` and `default` are
-- enough, every other part has a default. Raises on a declaration that cannot work: a key used
-- twice (also as a retired slice), a default its own validator refuses or a data store would not
-- take, a codec that is neither one codec nor a list of them, a migration list that fails the
-- checks of one declaration (`checkSteps`, design 30.6), a slice declared once the declarations
-- are sealed. Its totals and its uniques are declared afterwards, on its handle (`declareTotal`,
-- `declareUniques`).
local LibraryFormat = require("../../libraries/LibraryFormat")
local SliceFormat = require("./SliceFormat")
local SliceTypes = require("./SliceTypes")
local callGame = require("../../libraries/callGame")
local checkNewKey = require("./checkNewKey")
local checkOptional = require("./checkOptional")
local checkSlice = require("./checkSlice")
local checkSteps = require("./checkSteps")
local codecList = require("./codecList")
local failureVerb = require("../../libraries/failureVerb")
local inferValidator = require("./inferValidator")

local function declareSlice(registry: SliceTypes.Registry, definition: SliceTypes.Definition): SliceTypes.Entry
    local key = definition.key
    checkNewKey(registry, key, definition.site)
    if definition.default == nil then
        error(`the slice "{key}" needs a default`, 0)
    end
    local migrations = checkSteps(key, definition.migrations)
    local codecs = codecList(key, definition.codec)
    local last = codecs[#codecs]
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
        unknownFields = if definition.unknownFields == "refuse" then "refuse" else "keep",
        optional = checkOptional(key, definition.default, definition.optional),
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
