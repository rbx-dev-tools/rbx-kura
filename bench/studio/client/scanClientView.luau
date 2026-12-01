-- Runs on a client of the playtest: looks through everything the client can see for server-only
-- data. Passes when no instance name, string value or attribute holds `secret`, when no module of
-- the library reached the client, and when the server-only containers are empty here, while the
-- coins the game shows (the leaderstats) did arrive, so the scan is not looking at an empty game.
--
-- `root` is the client's DataModel. It is `any` for the reason `createRobloxServices` gives: this
-- repository is analysed on the standard platform, which knows no Roblox type. The module sits in
-- ReplicatedStorage and requires nothing.

-- Names of modules of the library: any of them on a client means the library replicated.
local LIBRARY_NAMES = { "createPlayerData", "PlayerDataTypes", "createRobloxServices", "bindPlayers", "saveSession" }
local SERVER_ONLY = { "ServerStorage", "ServerScriptService" }

type Verdict = { ok: boolean, detail: string, facts: { [string]: string | number | boolean } }

local function holds(text: unknown, secret: string): boolean
    return type(text) == "string" and string.find(text, secret, 1, true) ~= nil
end

local function scanClientView(root: any, secret: string, coins: number): Verdict
    local seen = 0
    local leaks: { string } = {}
    local function look(instance: any)
        seen += 1
        local name: string = instance.Name
        if holds(name, secret) then
            table.insert(leaks, `name of {instance:GetFullName()}`)
        end
        if table.find(LIBRARY_NAMES, name) ~= nil then
            table.insert(leaks, `library module {instance:GetFullName()}`)
        end
        if instance:IsA("StringValue") and holds(instance.Value, secret) then
            table.insert(leaks, `value of {instance:GetFullName()}`)
        end
        for attribute, value in instance:GetAttributes() do
            if holds(value, secret) then
                table.insert(leaks, `attribute {attribute} of {instance:GetFullName()}`)
            end
        end
    end
    for _, service in root:GetChildren() do
        -- Some services of a client refuse to be read, and so may one instance among readable
        -- ones: what cannot be read cannot leak either, and the rest is still looked at.
        pcall(look, service)
        local ok, descendants = pcall(service.GetDescendants, service)
        for _, instance in if ok then descendants else {} do
            pcall(look, instance)
        end
    end
    for _, name in SERVER_ONLY do
        local ok, service = pcall(root.GetService, root, name)
        if ok and service ~= nil and #service:GetChildren() > 0 then
            table.insert(leaks, `{name} holds {#service:GetChildren()} children on the client`)
        end
    end

    local player = root:GetService("Players").LocalPlayer
    local stats = player:FindFirstChild("leaderstats")
    local shown = if stats ~= nil then stats:FindFirstChild("Coins") else nil
    local shownValue: number = if shown ~= nil then shown.Value else -1
    local user: number = player.UserId
    local facts: { [string]: string | number | boolean } =
        { instances = seen, leaks = #leaks, coinsShown = shownValue, user = user }
    if #leaks > 0 then
        return { ok = false, detail = table.concat(leaks, "; "), facts = facts }
    end
    if shownValue ~= coins then
        return {
            ok = false,
            detail = "the public coins did not reach the client: the scan proves nothing",
            facts = facts,
        }
    end
    return { ok = true, detail = "the client sees its coins and nothing server-only", facts = facts }
end

return scanClientView
