-- The user id of the Player a game gives to `forPlayer` (requirement A24). A Player is an instance,
-- which the old solver never takes for a table type such as `{ UserId: number }` (requirements,
-- section 0): the parameter is `unknown`, and its `UserId` is checked here at run time. A spec
-- or a tool gives a table with the same field. Raises on anything else, naming what it got.
local function userIdOf(player: unknown): number
    local kind = type(player)
    if kind ~= "table" and kind ~= "userdata" then
        error(`forPlayer takes a Player, or a table with a numeric UserId; got a {kind}`, 3)
    end
    -- Checked just above to be a table or an instance; reading a member it lacks raises with its
    -- name, which is the error a game should see.
    local userId = (player :: { UserId: unknown }).UserId
    if type(userId) ~= "number" then
        error(`forPlayer takes a Player, or a table with a numeric UserId; its UserId is a {type(userId)}`, 3)
    end
    return userId
end

return userIdOf
