-- The snapshot of the public API (`lune run api`, CONTRIBUTING.md "The public API"): the code is
-- the file, and the parts that read it handle what the entries hold.
local ApiFormat = require("./ApiFormat")
local SpecTypes = require("../spec/SpecTypes")
local buildApi = require("./buildApi")
local findRemoved = require("./findRemoved")
local fs = require("@lune/fs")
local parseTypes = require("./parseTypes")
local splitFields = require("./splitFields")

return function(spec: SpecTypes.Spec)
    spec.test("the public API is the snapshot: run lune run api -- --write after a change", function(expect)
        local built = table.concat(buildApi(), "\n") .. "\n"
        local written = if fs.isFile(ApiFormat.SNAPSHOT) then fs.readFile(ApiFormat.SNAPSHOT) else ""
        expect.equal(#findRemoved(written, built), 0, "nothing of the snapshot is gone")
        expect.equal(#findRemoved(built, written), 0, "nothing new is missing from the snapshot")
        expect.truthy(built == written, "every line, types included, is the snapshot")
    end)

    spec.test("the snapshot reaches the members of the core and of the modules", function(expect)
        local lines = buildApi()
        for _, wanted in
            {
                "member Kura.Store.loadAsync :: ",
                "member Kura.Slice.update :: ",
                "value Kura.createStore :: createStore",
                "value Kura.plugin.asTable :: asTable",
                "value orders.create :: createOrders",
                "type Kura.Reason :: ",
            }
        do
            local found = false
            for _, line in lines do
                found = found or string.sub(line, 1, #wanted) == wanted
            end
            expect.truthy(found, wanted)
        end
    end)

    spec.test("a removal or a rename is found, a changed type or an addition is not", function(expect)
        local old = "member A.f :: () -> ()\nmember A.g :: number\ntype A.T :: string\n"
        expect.equal(
            findRemoved(old, "member A.f :: (x: number) -> ()\nmember A.g :: number\ntype A.T :: string\n"),
            {}
        )
        expect.equal(findRemoved(old, old .. "member A.h :: boolean\n"), {})
        expect.equal(findRemoved(old, "member A.f :: () -> ()\nmember A.gg :: number\ntype A.T :: string\n"), {
            "member A.g",
        })
    end)

    spec.test("a table type splits into its members; an arrow closes no bracket", function(expect)
        local declared = parseTypes(
            "export type Box<T> = {\n    -- the value\n    get: (key: string) -> T?,\n    set: (key: string, value: { T }) -> (),\n}\nlocal x = 1\n"
        )
        expect.equal(#declared, 1)
        expect.equal(declared[1].name, "Box")
        expect.equal(declared[1].params, "<T>")
        expect.equal(splitFields(declared[1].body), {
            { name = "get", type = "(key: string) -> T?" },
            { name = "set", type = "(key: string, value: {T}) -> ()" },
        })
        expect.equal(splitFields('"a" | "b"'), nil, "a union is one line")
        expect.equal(splitFields("{ a: number } & { b: number }"), nil, "an intersection is one line")
    end)
end
