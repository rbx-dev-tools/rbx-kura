-- Whether a line of the API snapshot is outside the 1.0 promise (requirement A35): `store.host`,
-- `Kura.plugin`, the types only a module needs, and a member of a module's type that holds one of
-- them. Pure.
local ApiFormat = require("./ApiFormat")

local function isInternal(line: string): boolean
    local at = string.find(line, ApiFormat.SEPARATOR, 1, true)
    if at == nil then
        return false
    end
    local name = string.sub(line, 1, at - 1)
    local what = string.sub(line, at + #ApiFormat.SEPARATOR)
    local kind, path = string.match(name, "^(%a+) ([^<]+)")
    if path == nil then
        return false
    elseif path == "Kura.plugin" or string.sub(path, 1, #"Kura.plugin.") == "Kura.plugin." then
        return true
    elseif path == "Kura.Store.host" then
        return true
    end
    for _, internal in ApiFormat.INTERNAL_TYPES do
        local own = `Kura.{internal}`
        if path == own or string.sub(path, 1, #own + 1) == `{own}.` then
            return true
        elseif kind == "member" and (what == own or what == `{own}?`) then
            return true
        end
    end
    return false
end

return isInternal
