-- Splits the roles of a run into the waves whose tasks are started together: at most `cap` roles in
-- a wave, in the order of `roles`, and a role in the same wave as the partner it waits for before it
-- starts (`partners`), since a role would never meet a partner that has not started. A wave is
-- closed as soon as the next role, with its partner, does not fit: nothing later jumps ahead.
local function planWaves(roles: { string }, partners: { [string]: string }, cap: number): { { string } }
    local waves: { { string } } = {}
    local wave: { string } = {}
    local placed: { [string]: boolean } = {}
    for _, role in roles do
        if placed[role] then
            continue
        end
        local group = { role }
        local partner = partners[role]
        if partner ~= nil and partner ~= role and table.find(roles, partner) ~= nil then
            table.insert(group, partner)
        end
        assert(#group <= cap, `role {role} and its partner do not fit in a wave of {cap}`)
        if #wave + #group > cap then
            table.insert(waves, wave)
            wave = {}
        end
        for _, member in group do
            placed[member] = true
            table.insert(wave, member)
        end
    end
    if #wave > 0 then
        table.insert(waves, wave)
    end
    return waves
end

return planWaves
