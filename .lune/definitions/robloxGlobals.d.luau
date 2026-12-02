-- The Roblox globals `src/core/services/findRobloxEngine.luau` reads, for the analysis of this
-- repository on the standard platform, which knows none of them. Only those five, with the
-- narrowest types that file needs: any other use of them in this repository is an error of the
-- analysis. A game that analyses with the Roblox definitions never loads this file.
declare game: unknown
declare task: unknown
declare Instance: unknown
declare Enum: unknown
declare function warn(message: string): ()
