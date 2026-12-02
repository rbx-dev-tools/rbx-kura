-- Recipes page: a strict shape for a slice, a validator that refuses a field its type lacks.
local PlayerData = require("../../../../src")

--- page
type Pet = { name: string, nickname: string? }
type Profile = { balance: number, lastDaily: number?, pet: Pet }

-- Luau refines `type(value) == "table"` to `table`, a type it will neither index nor iterate:
-- the cast says what the check just proved.
local function asTable(value: unknown): { [unknown]: unknown }?
    if type(value) == "table" then
        return value :: { [unknown]: unknown }
    end
    return nil
end

-- A pet: a `name`, an optional `nickname`, and no other field.
local function isPet(value: unknown): boolean
    local pet = asTable(value)
    if pet == nil then
        return false
    end
    for key in pet do
        if key ~= "name" and key ~= "nickname" then
            return false
        end
    end
    return type(pet.name) == "string" and (pet.nickname == nil or type(pet.nickname) == "string")
end

-- A profile: a `balance`, an optional `lastDaily`, a `pet`, and no other field. A load whose
-- stored value fails it is refused as `Corrupt` or `MigrationFailed`, and never reset.
local function isProfile(value: unknown): boolean
    local profile = asTable(value)
    if profile == nil then
        return false
    end
    for key in profile do
        if key ~= "balance" and key ~= "lastDaily" and key ~= "pet" then
            return false
        end
    end
    return type(profile.balance) == "number"
        and (profile.lastDaily == nil or type(profile.lastDaily) == "number")
        and isPet(profile.pet)
end

return function(playerData: PlayerData.PlayerData)
    return playerData.slice<<Profile>>({
        key = "profile",
        default = { balance = 0, pet = { name = "" } },
        validate = isProfile,
    })
end
