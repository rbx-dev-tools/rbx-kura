-- The public types are defined once (requirement A13): `Result` and `Reason` are defined in
-- `ResultTypes.luau`, a module imports them through `PlayerDataTypes`, and no other file declares
-- a result shape of its own.
local SpecTypes = require("../bench/spec/SpecTypes")
local fs = require("@lune/fs")

local function collect(directory: string, into: { string })
    for _, entry in fs.readDir(directory) do
        local path = `{directory}/{entry}`
        if fs.isDir(path) then
            collect(path, into)
        elseif string.sub(entry, -5) == ".luau" and string.sub(entry, -10) ~= ".spec.luau" then
            table.insert(into, path)
        end
    end
end

return function(spec: SpecTypes.Spec)
    spec.test("Result and Reason are defined in ResultTypes only", function(expect)
        local paths: { string } = {}
        collect("src", paths)
        local found: { string } = {}
        for _, path in paths do
            local source = fs.readFile(path)
            if
                string.find(source, "export type Result<R> = {", 1, true)
                or string.find(source, "export type Reason =\n", 1, true)
                or string.find(source, "ok: false, reason: ", 1, true)
            then
                table.insert(found, path)
            end
        end
        table.sort(found)
        expect.equal(found, { "src/ResultTypes.luau" })
    end)
end
