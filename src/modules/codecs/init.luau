-- The entry of the codecs module (requirement S4): the table of `codecs.luau`, under the name of
-- the folder, so a game requires `PlayerData.modules.codecs` and never a file inside it.
local CodecTypes = require("@self/CodecTypes")
local codecs = require("@self/codecs")

export type Codec<T> = CodecTypes.Codec<T>

return codecs
