-- The reason of a refusal, as one of the reasons a call declares (requirement A13): `allowed` is
-- the list of that call, from `ReasonFormat`. A reason outside it is a bug of the library, a path
-- that answers what the type of the call does not say: `unexpected` is told, and raises in tests
-- (`createStore`), so every spec and every sweep checks each answer of the store. Elsewhere the
-- first reason of the list stands in, so a game's match over the type still holds.
local function narrowReason<E>(reason: string, allowed: { E }, call: string, unexpected: (message: string) -> ()): E
    for _, member in allowed do
        if member == reason then
            return member
        end
    end
    unexpected(`{call} answered the reason "{reason}", which its type does not list (A13)`)
    return allowed[1]
end

return narrowReason
