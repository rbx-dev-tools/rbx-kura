-- Where the game called the library from, as "source:line": the place it declared a slice or an
-- operation, so a collision names both declarations (requirement A15). The first frame whose
-- source is not a file of the library, whatever the depth of the library's own calls (a helper
-- of `testing/` that wraps `slice` is skipped). "?" when no such frame is found.
local function callerSite(): string
    local own = debug.info(1, "s")
    -- The folder of the library: this file is `<root>/libraries/callerSite`, with `/`, `\` or `.`
    -- between the parts depending on the engine.
    local root = string.match(own, "^(.-)libraries[/\\.]callerSite") or own
    local level = 2
    while true do
        local source, line = debug.info(level, "sl")
        if source == nil then
            return "?"
        elseif string.sub(source, 1, #root) ~= root and line ~= nil and line >= 0 then
            return `{source}:{line}`
        end
        level += 1
    end
end

return callerSite
