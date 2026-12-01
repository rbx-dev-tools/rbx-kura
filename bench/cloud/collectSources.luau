-- Every source file the given entry files need: the entries and, followed through their relative
-- `require("./x")` and `require("../x")`, every module they reach, as paths from the repository
-- root, sorted. What a place needs to hold for the entries to run on a Roblox server. A require
-- of anything else (`@lune/...`, a non-literal) cannot run there and raises.
local function directoryOf(path: string): string
    return string.match(path, "^(.*)/[^/]*$") or ""
end

local function resolve(from: string, target: string): string
    local parts = string.split(directoryOf(from), "/")
    for _, step in string.split(target, "/") do
        if step == ".." then
            assert(#parts > 0, `{from}: {target} leaves the repository`)
            table.remove(parts)
        elseif step ~= "." and step ~= "" then
            table.insert(parts, step)
        end
    end
    return table.concat(parts, "/") .. ".luau"
end

local function collectSources(entries: { string }, readFile: (path: string) -> string): { string }
    local found: { [string]: boolean } = {}
    local pending = table.clone(entries)
    while #pending > 0 do
        local path = table.remove(pending) :: string -- the loop runs while the list is not empty
        if found[path] then
            continue
        end
        found[path] = true
        local source = string.gsub(readFile(path), "\r", "")
        for _, line in string.split(source, "\n") do
            if string.match(line, "^%s*%-%-") then
                continue -- a comment may name a require it does not make
            end
            for call in string.gmatch(line, "require%s*%b()") do
                local target = string.match(call, '^require%s*%(%s*"([^"]+)"%s*%)$')
                if target == nil or (string.sub(target, 1, 2) ~= "./" and string.sub(target, 1, 3) ~= "../") then
                    error(`{path}: {call} cannot run on a Roblox server`, 0)
                end
                table.insert(pending, resolve(path, target))
            end
        end
    end
    local paths: { string } = {}
    for path in found do
        table.insert(paths, path)
    end
    table.sort(paths)
    return paths
end

return collectSources
