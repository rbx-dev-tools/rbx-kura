-- Every union of reasons `src/ResultTypes.luau` declares (requirement A13), by name, each with its
-- literals once the names of other unions in it are replaced by their own literals:
-- `ApplyReason = UpdateReason | "Closing"` gives every literal of `UpdateReason` and "Closing".
-- Only the unions whose members are all literals or such names: a table type is left out.
local fs = require("@lune/fs")

local function readReasonTypes(): { [string]: { string } }
    local source = string.gsub(fs.readFile("src/ResultTypes.luau"), "\r\n", "\n")
    -- name -> the members as written, literals as `"X"` and names as they are.
    local written: { [string]: { string } } = {}
    local name: string? = nil
    local members: { string } = {}
    local function close()
        if name ~= nil then
            written[name] = members
        end
        name, members = nil, {}
    end
    for _, line in string.split(source, "\n") do
        local code = string.match(line, "^(.-)%s*%-%-") or line
        local started, rest = string.match(code, "^export type (%w+) =%s*(.*)$")
        if started ~= nil and rest ~= nil then
            close()
            name = started
            code = rest
        elseif name ~= nil and not string.match(code, "^%s*|") and not string.match(code, '^%s*"') then
            -- The union ended on the line before: a blank line, a comment, another declaration.
            if string.match(code, "%S") ~= nil or string.match(line, "^%s*%-%-") == nil then
                close()
            end
            continue
        end
        if name ~= nil then
            for part in string.gmatch(code, "[^|]+") do
                local member = string.match(part, '^%s*("%a+")%s*$') or string.match(part, "^%s*(%a+)%s*$")
                if member ~= nil then
                    table.insert(members, member)
                elseif string.match(part, "%S") ~= nil then
                    -- A table, a generic or a function: not a union of reasons.
                    written[name] = nil
                    name, members = nil, {}
                    break
                end
            end
        end
    end
    close()

    local resolved: { [string]: { string } } = {}
    local function resolve(union: string, path: { [string]: boolean }): { string }?
        local done = resolved[union]
        if done ~= nil then
            return done
        end
        local parts = written[union]
        if parts == nil or path[union] then
            return nil
        end
        path[union] = true
        local literals: { string } = {}
        local seen: { [string]: boolean } = {}
        for _, part in parts do
            local literal = string.match(part, '^"(%a+)"$')
            local found: { string }? = if literal ~= nil then { literal } else resolve(part, path)
            if found == nil then
                return nil
            end
            for _, reason in found do
                if not seen[reason] then
                    seen[reason] = true
                    table.insert(literals, reason)
                end
            end
        end
        path[union] = nil
        resolved[union] = literals
        return literals
    end
    for union in written do
        resolve(union, {})
    end
    return resolved
end

return readReasonTypes
