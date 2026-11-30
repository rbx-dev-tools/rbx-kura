local SpecTypes = require("../spec/SpecTypes")
local adapterFactories = require("../adapters/adapterFactories")
local asTable = require("../../src/libraries/asTable")
local checkSynthetic = require("../spec/checkSynthetic")
local countViolations = require("../spec/countViolations")
local createTemplate = require("../game/createTemplate")

return function(spec: SpecTypes.Spec)
    local adapter = adapterFactories.naive()

    -- Server B, whose build knows the migration, migrates the record; then `writer` changes it.
    local function writeAfterMigration(writer: string)
        return checkSynthetic(adapter, false, function(world)
            world.history.record({ kind = "build", server = "A", id = "old", amount = 1, detail = "" })
            world.history.record({ kind = "build", server = "B", id = "new", amount = 1, detail = "stamp" })
            local migrated = createTemplate()
            migrated.migrations.stamp = true
            world.addServer("B").getDataStore(adapter.store):SetAsync(adapter.keyOf(1001), migrated)
            migrated.rev = 5
            world.addServer("A")
            local server = world.findServer(writer)
            assert(server, writer)
            server.getDataStore(adapter.store):SetAsync(adapter.keyOf(1001), migrated)
        end)
    end

    spec.test("a server that writes over a record migrated by a build it does not know breaches S3", function(expect)
        expect.equal(countViolations(writeAfterMigration("A"), "S3", "does not know"), 1)
    end)

    spec.test("the server whose build ran the migration may write the record", function(expect)
        expect.equal(countViolations(writeAfterMigration("B"), "S3"), 0)
    end)

    spec.test("a write that keeps an unknown slice breaches nothing, one that drops it breaches S1", function(expect)
        local report = checkSynthetic(adapter, false, function(world)
            local store = world.addServer("A").getDataStore(adapter.store)
            local data: { [unknown]: unknown } = asTable(createTemplate()) or {}
            data.pets = { dragon = 3 }
            store:SetAsync(adapter.keyOf(1001), data)
            data.rev = 1
            store:SetAsync(adapter.keyOf(1001), data)
            data.pets = nil
            store:SetAsync(adapter.keyOf(1001), data)
        end)
        expect.equal(countViolations(report, "S1"), 1)
    end)
end
