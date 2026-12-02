-- The public types are defined once (requirement A13): `Result` and `Reason` are defined in
-- `ResultTypes.luau`, a module imports them through `PlayerDataTypes`, and no other file declares
-- a result shape of its own.
local SpecTypes = require("../bench/spec/SpecTypes")
local fs = require("@lune/fs")
local listSources = require("../bench/libraries/listSources")

return function(spec: SpecTypes.Spec)
    spec.test("Result and Reason are defined in ResultTypes only", function(expect)
        local found: { string } = {}
        for _, path in listSources("src") do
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
