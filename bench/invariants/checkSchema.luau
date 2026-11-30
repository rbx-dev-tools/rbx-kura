-- S1, S3 and I4, judged on the writes of the game servers to the profile keys.
--
-- S1: a slice the build does not declare is kept. Once a key holds a slice the test game does not
-- know, every later write of a game server must still hold it.
-- S3: a server never writes over a record on which a migration its build does not know ran.
-- I4: corrupt data neither spreads nor is erased. No session is opened on a record whose data the
-- game cannot read, and no game server replaces such data by data it can read (a reset to the
-- default, or a guess).
--
-- The tools are not game servers: what they write is judged by `checkTools`.
local InvariantTypes = require("./InvariantTypes")
local SimFormat = require("../sim/SimFormat")

local checkSchema: InvariantTypes.Check = function(facts, report)
    local previous: { [string]: InvariantTypes.ProfileCommit } = {}
    -- The unknown slices each key was seen with, by key then name.
    local kept: { [string]: { [string]: boolean } } = {}

    local function violate(id: string, rule: string, t: number, server: string, user: number?, detail: string)
        table.insert(report.violations, { id = id, rule = rule, t = t, server = server, user = user, detail = detail })
    end

    for _, event in facts.events do
        local user, server = event.user, event.server
        if event.kind == "loaded" and user and server then
            local before = previous[facts.adapter.keyOf(user)]
            if before ~= nil and before.stored.corrupt then
                violate(
                    "I4",
                    "a session was opened on a corrupt record",
                    event.t,
                    server,
                    user,
                    "the data in the key does not validate"
                )
            end
        end
        local commit = facts.commitAt[event.seq]
        if commit ~= nil then
            local stored, before = commit.stored, previous[commit.key]
            local slices: { [string]: boolean } = kept[commit.key] or {}
            kept[commit.key] = slices
            local byGame = commit.server ~= SimFormat.TOOLS_OWNER
            if byGame and stored.data ~= nil then
                local present: { [string]: boolean } = {}
                local unknown: { string } = stored.unknown or {}
                for _, name in unknown do
                    present[name] = true
                end
                for name in slices do
                    if not present[name] then
                        slices[name] = nil
                        violate(
                            "S1",
                            "a slice the build does not declare was dropped",
                            commit.t,
                            commit.server,
                            commit.user,
                            name
                        )
                    end
                end
            end
            if stored.data ~= nil then
                local unknown: { string } = stored.unknown or {}
                for _, name in unknown do
                    slices[name] = true
                end
            else
                kept[commit.key] = nil
            end
            if byGame and before ~= nil and before.dataText ~= commit.dataText then
                local build = facts.builds[commit.server]
                local ran: { string } = before.stored.migrations or {}
                for _, name in ran do
                    if build ~= nil and not build.migrations[name] then
                        violate(
                            "S3",
                            "a server wrote over a record migrated by a build it does not know",
                            commit.t,
                            commit.server,
                            commit.user,
                            `migration {name}, build {build.name}`
                        )
                    end
                end
                if before.stored.corrupt and stored.data ~= nil and not stored.corrupt then
                    violate(
                        "I4",
                        "corrupt data was replaced instead of kept",
                        commit.t,
                        commit.server,
                        commit.user,
                        commit.key
                    )
                end
            end
            previous[commit.key] = commit
        end
    end
end

return checkSchema
