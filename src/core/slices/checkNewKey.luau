-- Raises when a slice, live or retired, cannot be declared under `key` in this registry: a key
-- that is not a string with text in it, a key already declared as either kind (both places named,
-- A15), or declarations already sealed by a load or a check (design 30.6), whose order and checks
-- would no longer hold.
local SliceTypes = require("./SliceTypes")

local function checkNewKey(registry: SliceTypes.Registry, key: unknown, site: string?)
    if type(key) ~= "string" or key == "" then
        error("a slice needs a key: a string that is not empty", 0)
    end
    local live = registry.slices[key]
    local retired = if registry.retired ~= nil then registry.retired[key] else nil
    local earlier = if live ~= nil then live.site elseif retired ~= nil then retired.site else nil
    if live ~= nil or retired ~= nil then
        error(`the slice "{key}" is declared twice: at {earlier or "?"} and at {site or "?"}`, 0)
    elseif registry.seal ~= nil then
        error(
            `the slice "{key}" is declared after the first load or check: declare every slice before it, the moves between slices are checked then`,
            0
        )
    end
end

return checkNewKey
