local SpecTypes = require("../../../spec/SpecTypes")
local fs = require("@lune/fs")

return function(spec: SpecTypes.Spec)
    spec.test("the snapshots of the page are written, then the replay passes", function(expect)
        -- A clean folder, so the files of an earlier run of an older example never count.
        if fs.isDir(".scratch/docs-snapshots") then
            fs.removeDir(".scratch/docs-snapshots")
        end
        local passed = require("./snapshots")
        expect.equal(passed, true)
        expect.equal(fs.readDir(".scratch/docs-snapshots/coins"), { "v0.json" })
    end)
end
