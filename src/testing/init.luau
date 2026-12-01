-- What a game's own Lune specs use (requirements A8, A15), as an entry of its own: a game requires
-- it from its specs (`require(PlayerData.testing)`), and the graph of the library a game ships
-- (`init.luau` one folder up) never loads the memory world.
local checkDeclarations = require("@self/checkDeclarations")
local checkGameCode = require("@self/checkGameCode")

return table.freeze({
    checkDeclarations = checkDeclarations,
    checkGameCode = checkGameCode,
})
