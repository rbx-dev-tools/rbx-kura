-- The rule of the negative user ids, one for key names and for the ids a call is given: a local
-- playtest of Studio with several players gives them -1, -2... (requirements, section 0). Answers
-- the number to judge as a user id: in Studio a negative id stands for its opposite, anywhere
-- else it stays negative and is refused.
local function judgedUserId(userId: number, isStudio: boolean?): number
    return if isStudio and userId < 0 then -userId else userId
end

return judgedUserId
