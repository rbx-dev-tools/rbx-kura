-- The playerText module of Kura, a package of its own (docs/installation.md).
-- Text a player wrote, stored raw and filtered at display (E11).
-- A game installs it only if it wants it, and turns it on with `create`, given the instance of
-- the core, before any player is loaded:
--
--   local PlayerText = require(ServerStorage.Packages.PlayerText)
--   local playerText = PlayerText.create(store)
--
-- Every type of `PlayerTextTypes.luau` is named through this entry. The module reaches the core only
-- through the entry of Kura, as a third-party plug-in would (design 11.1).
local PlayerTextTypes = require("@self/PlayerTextTypes")
local createPlayerText = require("@self/createPlayerText")

export type Entry = PlayerTextTypes.Entry
export type FilterContext = PlayerTextTypes.FilterContext
export type FilteredText = PlayerTextTypes.FilteredText
export type TextFilter = PlayerTextTypes.TextFilter
export type Config = PlayerTextTypes.Config
export type EntryRefusal = PlayerTextTypes.EntryRefusal
export type Filtered = PlayerTextTypes.Filtered
export type Shown = PlayerTextTypes.Shown
export type State = PlayerTextTypes.State
export type Known = PlayerTextTypes.Known
export type PlayerText = PlayerTextTypes.PlayerText

return table.freeze({
    -- Text a player wrote, stored raw and filtered at display (E11).
    create = createPlayerText,
})
