-- The snapshot of the public API (`lune run api`, CONTRIBUTING.md "The public API"): the code is
-- the file, and the parts that read it handle what the entries hold.
local ApiFormat = require("./ApiFormat")
local SpecTypes = require("../spec/SpecTypes")
local buildApi = require("./buildApi")
local findRemoved = require("./findRemoved")
local fs = require("@lune/fs")
local isInternal = require("./isInternal")
local parseTypes = require("./parseTypes")
local renderApi = require("./renderApi")
local splitFields = require("./splitFields")

return function(spec: SpecTypes.Spec)
    spec.test("the public API is the snapshot: run lune run api -- --write after a change", function(expect)
        local built = renderApi(buildApi())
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
                "value Kura.internal.asTable :: asTable",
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

    spec.test("an internal removal passes, a stable one or a move to internal does not", function(expect)
        local stable = "member Kura.Store.loadAsync :: () -> ()"
        local host = "value Kura.internal.hostOf :: hostOf"
        local zone = "member Kura.Host.zone :: () -> ()"
        local old = renderApi({ stable, host, zone })
        expect.equal(findRemoved(old, renderApi({ stable })), {}, "internal names may go")
        expect.equal(findRemoved(old, renderApi({ host, zone })), { "member Kura.Store.loadAsync" })
        local moved = `{ApiFormat.STABLE_HEADER}\n{ApiFormat.INTERNAL_HEADER}\n{stable}\n`
        expect.equal(findRemoved(old, moved), { "member Kura.Store.loadAsync" }, "moved to internal")
    end)

    spec.test("Kura.internal and the types of a module only are internal", function(expect)
        for _, line in
            {
                "value Kura.internal :: pluginSurface",
                "value Kura.internal.hostOf :: hostOf",
                "type Kura.Host :: table",
                "member Kura.Plugin.zones :: {string}",
                "member drops.State.host :: Kura.Host",
            }
        do
            expect.truthy(isInternal(line), line)
        end
        for _, line in
            {
                "type Kura.LoadMode :: x",
                "type Kura.Origin :: x",
                "member Kura.Store.loadAsync :: () -> ()",
                "member Kura.HostName.x :: string",
            }
        do
            expect.equal(isInternal(line), false, line)
        end
    end)

    spec.test("no member of Store has a type that is internal", function(expect)
        local seen = 0
        for _, line in buildApi() do
            local what = string.match(line, "^member Kura%.Store%.[%w_]+ :: (.*)$")
            if what ~= nil then
                seen += 1
                for _, internal in ApiFormat.INTERNAL_TYPES do
                    expect.equal(string.find(what, `%f[%w_]{internal}%f[^%w_]`), nil, line)
                end
            end
        end
        expect.truthy(seen > 0, "the members of Store are in the snapshot")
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
