-- Closes a match over a tagged union: the branch after every case, handed the tag of the value.
-- The tag is `never` there only when every kind has its branch, so a kind added to the union and
-- not to the match is a type error, under both type solvers:
--
--   if failure.kind == "died" then
--       ...
--   elseif failure.kind == "killed" then
--       ...
--   else
--       return exhaustiveMatch(failure.kind)
--   end
--
-- Pass the tag, not the table: the old solver narrows the tag in the last branch but not the
-- table that holds it. At run time it is reached only by a value from outside the types (a decoded
-- answer not checked), and raises.
local function exhaustiveMatch(tag: never): never
    error(`no case for the kind {tostring(tag)}`, 2)
end

return exhaustiveMatch
