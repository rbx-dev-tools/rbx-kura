-- Keeps `sent` of a source bounded (design 11.3, "Bounded memory"). Pure: given the numbers by
-- target, the targets the outbox still holds an entry for, and the floor, it answers the numbers
-- kept and the new floor.
--
-- The targets of the outbox are always kept: the next entry of such a pair must follow the one on
-- its way (`after`), and the sweeper delivers a pair in order. Of the others, the most recent are
-- kept up to `keep`, and each one forgotten raises the floor to its number. A pair that starts
-- again starts above the floor (`send`), so above every number the source ever gave that target:
-- the target, which may still remember the old pair, credits it, and a forgotten pair never
-- reuses a number.
local function forgetSent(
    sent: { [string]: number },
    busy: { [string]: boolean },
    floor: number,
    keep: number
): ({ [string]: number }, number)
    local count = 0
    local idle: { string } = {}
    for target in sent do
        count += 1
        if not busy[target] then
            table.insert(idle, target)
        end
    end
    if count <= keep then
        return sent, floor
    end
    -- The oldest first; the name breaks a tie, so every server forgets the same ones.
    table.sort(idle, function(a: string, b: string): boolean
        if sent[a] ~= sent[b] then
            return sent[a] < sent[b]
        end
        return a < b
    end)
    local kept = table.clone(sent)
    local raised = floor
    for _, target in idle do
        if count <= keep then
            break
        end
        raised = math.max(raised, kept[target])
        kept[target] = nil
        count -= 1
    end
    return kept, raised
end

return forgetSent
