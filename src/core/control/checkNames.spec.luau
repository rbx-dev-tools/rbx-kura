-- An unknown option name is refused where it is given (requirement C2).
local ControlFormat = require("./ControlFormat")
local ControlTypes = require("./ControlTypes")
local SpecTypes = require("../../../bench/spec/SpecTypes")
local checkNames = require("./checkNames")
local fs = require("@lune/fs")

return function(spec: SpecTypes.Spec)
    spec.test("the fields and options of a scope pass", function(expect)
        checkNames("instance", { storeName = "g", freezeValues = true, maxBytes = 10 }, "instance")
        checkNames("slice", { key = "coins", default = {}, maxBytes = 10, serializer = nil }, "slice")
        checkNames("operation", { name = "Coins.earn", run = print, writes = "clone" }, "operation")
        -- What left the declarations for the slice handle (A16) is refused like any unknown name.
        local slice = expect.fails(function()
            checkNames("operation", { name = "Coins.earn", slice = {}, run = print }, "operation")
        end)
        expect.truthy(string.find(slice, '"slice" is not an option', 1, true) ~= nil, slice)
        local totals = expect.fails(function()
            checkNames("slice", { key = "coins", default = {}, totals = {} }, "slice")
        end)
        expect.truthy(string.find(totals, '"totals" is not an option', 1, true) ~= nil, totals)
        -- A line of the game now (A2): the default picked in Studio, the buffers refused by `validate`.
        for _, name in { "studio", "refuseBuffers" } do
            local removed = expect.fails(function()
                checkNames("slice", { key = "coins", default = {}, [name] = true }, "slice")
            end)
            expect.truthy(string.find(removed, `"{name}" is not an option`, 1, true) ~= nil, removed)
        end
    end)

    spec.test("every field of the public declarations is a name its scope knows", function(expect)
        -- A field added to a declaration type without its entry in ControlFormat would refuse every
        -- declaration that sets it (seen with a slice option once).
        local function checkType(file: string, typeName: string, scope: ControlTypes.Scope)
            local source = fs.readFile(`src/{file}.luau`)
            local body = string.match(source, "\nexport type " .. typeName .. "[^\n]*(\n.-)\n}")
            expect.truthy(body ~= nil, `{typeName} is in {file}`)
            local count = 0
            -- A field of the declaration itself: indented once, so a nested table's are skipped.
            for field in string.gmatch(body or "", "\n    ([%a_][%w_]*)%??:") do
                count += 1
                local known = ControlFormat.FIELDS[scope][field] == true or ControlFormat.OPTIONS[field] ~= nil
                expect.truthy(known, `{typeName}.{field} is known to the {scope} scope`)
            end
            expect.truthy(count >= 3, `the fields of {typeName} are read`)
        end
        checkType("ConfigTypes", "Config", "instance")
        checkType("DeclarationTypes", "SliceDefinition", "slice")
        checkType("KuraTypes", "OperationDefinition", "operation")
    end)

    spec.test("a typo is refused at each scope, with the names that scope knows", function(expect)
        local instance = expect.fails(function()
            checkNames("instance", { storeName = "g", freezeValue = false }, "createStore")
        end)
        expect.truthy(string.find(instance, '"freezeValue" is not an option', 1, true) ~= nil, instance)
        expect.truthy(string.find(instance, "freezeValues", 1, true) ~= nil, instance)
        local slice = expect.fails(function()
            checkNames("slice", { key = "coins", default = {}, maxbytes = 10 }, 'the slice "coins"')
        end)
        expect.truthy(string.find(slice, 'the slice "coins": "maxbytes"', 1, true) ~= nil, slice)
        local operation = expect.fails(function()
            checkNames("operation", { name = "Coins.earn", runs = print }, "the operation")
        end)
        expect.truthy(string.find(operation, '"runs" is not an option', 1, true) ~= nil, operation)
    end)

    spec.test("an option set at a scope that does not take it is refused", function(expect)
        local message = expect.fails(function()
            checkNames("slice", { key = "coins", default = {}, storage = "memory" }, 'the slice "coins"')
        end)
        expect.truthy(string.find(message, '"storage" cannot be set per slice', 1, true) ~= nil, message)
    end)
end
