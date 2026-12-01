-- The entry of the player text module (requirement E11): text a player wrote, shown to others
-- only through the filter of the moment. A game requires this folder, never a file inside it.
local PlayerTextTypes = require("@self/PlayerTextTypes")
local createPlayerText = require("@self/createPlayerText")
local createRobloxTextFilter = require("@self/createRobloxTextFilter")

export type PlayerText = PlayerTextTypes.PlayerText
export type Config = PlayerTextTypes.Config
export type Entry = PlayerTextTypes.Entry
export type TextFilter = PlayerTextTypes.TextFilter
export type Shown = PlayerTextTypes.Shown

return table.freeze({
    createPlayerText = createPlayerText,
    createRobloxTextFilter = createRobloxTextFilter,
})
