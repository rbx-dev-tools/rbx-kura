-- Why a slice with no serializer cannot keep a value that holds a Roblox datatype or an Instance,
-- and what to write instead (requirement E7): `slice "spawn": a Vector3 at position cannot be
-- stored. Keep numbers ({ x = 1, y = 2, z = 3 }), or give the slice serializer = { ... }`. The
-- message is enough on its own, with no link to follow. Nil when the value holds no Roblox value,
-- so the caller keeps its own reason.
local SliceFormat = require("./SliceFormat")
local findEngineValue = require("../../libraries/findEngineValue")

local function explainEngineValue(key: string, value: unknown): string?
    local name, path = findEngineValue(value)
    if name == nil then
        return nil
    end
    local article = if string.find(name, "^[AEIOaeio]") then "an" else "a"
    local where = if path == "" then "" else ` at {path}`
    local what = `slice "{key}": {article} {name}{where} cannot be stored`
    if name == "Instance" then
        return `{what}: {SliceFormat.ENGINE_INSTANCE}`
    end
    local hint = SliceFormat.ENGINE_HINTS[name] or SliceFormat.ENGINE_HINT
    return `{what}. {hint}, or {SliceFormat.ENGINE_SERIALIZER}`
end

return explainEngineValue
