-- The scan a client runs, on a fake tree of instances: a secret in an attribute, a module of the
-- library, or children in a server-only service fail it; coins that did not arrive fail it too.
local SpecTypes = require("../../spec/SpecTypes")
local scanClientView = require("./scanClientView")

type Fake = {
    Name: string,
    Value: unknown,
    className: string,
    attributes: { [string]: unknown },
    children: { Fake },
    -- Reading its attributes raises, as some instances of a client do.
    locked: boolean?,
}

local function node(name: string, className: string, children: { Fake }?): Fake
    return { Name = name, Value = nil, className = className, attributes = {}, children = children or {} }
end

-- Gives the fake tree the methods of an Instance the scan calls.
local function wrap(fake: Fake): any
    -- `any`: the fake stands for a Roblox Instance, a type the standard platform does not know.
    local instance: any = {}
    local wrapped: { any } = {}
    for _, child in fake.children do
        table.insert(wrapped, wrap(child))
    end
    local function descendants(): { any }
        local all: { any } = {}
        for _, child in wrapped do
            table.insert(all, child)
            for _, below in child:GetDescendants() do
                table.insert(all, below)
            end
        end
        return all
    end
    setmetatable(instance, {
        __index = function(_, key: string): any
            if key == "Name" then
                return fake.Name
            elseif key == "Value" then
                return fake.Value
            elseif key == "UserId" then
                return -1
            elseif key == "LocalPlayer" then
                return instance:FindFirstChild("Player1")
            elseif key == "GetChildren" then
                return function()
                    return wrapped
                end
            elseif key == "GetDescendants" then
                return descendants
            elseif key == "GetAttributes" then
                return function()
                    if fake.locked then
                        error("The current thread cannot read this instance", 0)
                    end
                    return fake.attributes
                end
            elseif key == "GetFullName" then
                return function()
                    return fake.Name
                end
            elseif key == "IsA" then
                return function(_, className: string): boolean
                    return fake.className == className
                end
            elseif key == "FindFirstChild" or key == "GetService" then
                return function(_, name: string): any
                    for _, child in wrapped do
                        if child.Name == name then
                            return child
                        end
                    end
                    return nil
                end
            end
            return nil
        end,
    })
    return instance
end

local function clientTree(coins: number, extra: Fake?): Fake
    local shown = node("Coins", "IntValue")
    shown.Value = coins
    local player = node("Player1", "Player", { node("leaderstats", "Folder", { shown }) })
    local replicated = node("ReplicatedStorage", "ReplicatedStorage", { extra or node("Remotes", "Folder") })
    return node("Game", "DataModel", {
        node("Players", "Players", { player }),
        replicated,
        node("ServerStorage", "ServerStorage"),
    })
end

return function(spec: SpecTypes.Spec)
    spec.test("a clean client view passes, with its coins", function(expect)
        local verdict = scanClientView(wrap(clientTree(10000)), "secret-run1", 10000)
        expect.equal(verdict.ok, true, verdict.detail)
    end)

    spec.test("a secret, a library module or missing coins fail", function(expect)
        local leaked = node("Settings", "Configuration")
        leaked.attributes.note = "secret-run1-2"
        expect.equal(scanClientView(wrap(clientTree(10000, leaked)), "secret-run1", 10000).ok, false, "attribute")
        local module = node("createPlayerData", "ModuleScript")
        expect.equal(scanClientView(wrap(clientTree(10000, module)), "secret-run1", 10000).ok, false, "module")
        expect.equal(scanClientView(wrap(clientTree(0)), "secret-run1", 10000).ok, false, "no coins")
    end)

    spec.test("an instance that cannot be read hides nothing after it", function(expect)
        local locked = node("Locked", "Folder")
        locked.locked = true
        local leaked = node("Settings", "Configuration")
        leaked.attributes.note = "secret-run1-2"
        local both = node("Both", "Folder", { locked, leaked })
        local verdict = scanClientView(wrap(clientTree(10000, both)), "secret-run1", 10000)
        expect.equal(verdict.ok, false, "the leak after the locked instance is found")
    end)
end
