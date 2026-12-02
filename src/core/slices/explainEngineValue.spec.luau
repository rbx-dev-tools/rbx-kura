-- A Roblox value in a slice with no serializer (requirement E7): the refusal names its type with
-- `typeof` and its path, and says what to write instead, at the declaration of a default and at an
-- edit. The datatypes and the Instance are Lune's (`@lune/roblox`), which `typeof` names as Roblox does.
local SpecTypes = require("../../../bench/spec/SpecTypes")
local createMemoryWorld = require("../../testing/createMemoryWorld")
local createStore = require("../store/createStore")
local explainEngineValue = require("./explainEngineValue")
local isStorable = require("../../libraries/isStorable")

-- The typings Lune ships for `@lune/roblox` declare none of its datatypes, so the module is read
-- as `any`.
local roblox = require("@lune/roblox") :: any

local USER_ID = 1234567890
local SERIALIZER =
    "give the slice serializer = { serialize = function(value) ... end, deserialize = function(stored) ... end }"

return function(spec: SpecTypes.Spec)
    spec.test("a Vector3 is named with its path and the two ways to keep it", function(expect)
        local message = explainEngineValue("spawn", { position = roblox.Vector3.new(1, 2, 3) })
        expect.equal(
            message,
            `slice "spawn": a Vector3 at position cannot be stored. Keep numbers (\{ x = 1, y = 2, z = 3 }), or {SERIALIZER}`
        )
        expect.equal(
            explainEngineValue("spawn", roblox.Vector3.new(1, 2, 3)),
            `slice "spawn": a Vector3 cannot be stored. Keep numbers (\{ x = 1, y = 2, z = 3 }), or {SERIALIZER}`,
            "the slice's value itself has no path"
        )
    end)

    spec.test("every datatype is named, an Instance is told to keep a name or an id", function(expect)
        local nested = { rooms = { { wall = roblox.Color3.new(1, 0, 0) } } }
        expect.equal(
            explainEngineValue("home", nested),
            `slice "home": a Color3 at rooms[1].wall cannot be stored. Keep numbers (\{ r = 1, g = 0.5, b = 0 }), or {SERIALIZER}`
        )
        expect.equal(
            explainEngineValue("home", { at = roblox.CFrame.new() }),
            `slice "home": a CFrame at at cannot be stored. Keep numbers and strings, or {SERIALIZER}`
        )
        expect.equal(
            explainEngineValue("home", { floor = roblox.Enum.Material.Plastic }),
            `slice "home": an EnumItem at floor cannot be stored. Keep its Name, a string, or {SERIALIZER}`
        )
        expect.equal(
            explainEngineValue("tools", { held = roblox.Instance.new("Part") }),
            `slice "tools": an Instance at held cannot be stored: save its name or an id, not the Instance`
        )
        expect.equal(explainEngineValue("plain", { n = 1, s = "a", f = print }), nil, "no Roblox value: no message")
    end)

    spec.test("isStorable names the type where it said userdata", function(expect)
        local ok, problem = isStorable({ spawn = roblox.Vector3.new(1, 2, 3) }, { located = true })
        expect.equal(ok, false)
        expect.equal(problem, "spawn: a Vector3")
    end)

    spec.test("a default and an edit that hold a Roblox value are refused with the message", function(expect)
        local world = createMemoryWorld()
        local store = createStore({ services = world.server("job-a"), storeName = "spec" })
        local ok, problem = pcall(function()
            store.slice({ key = "spawn", default = { position = roblox.Vector3.new(0, 5, 0) } })
        end)
        expect.equal(ok, false)
        expect.truthy(
            string.find(
                tostring(problem),
                'slice "spawn": a Vector3 at position cannot be stored. Keep numbers',
                1,
                true
            ),
            tostring(problem)
        )

        -- A slice whose validator takes anything, so the check under test is the one that answers.
        local spawn = store.slice({
            key = "spawn",
            default = { position = { x = 0, y = 5, z = 0 } :: unknown },
            validate = function(_: unknown): boolean
                return true
            end,
        })
        expect.truthy(store.loadAsync(USER_ID).ok)
        local result = spawn.update(USER_ID, function()
            return { position = roblox.Vector3.new(1, 2, 3) }
        end)
        expect.equal(result.ok, false)
        if not result.ok then
            expect.equal(result.reason, "Invalid")
            expect.truthy(
                string.find(tostring(result.detail), "a Vector3 at position cannot be stored", 1, true) ~= nil
            )
        end
    end)
end
