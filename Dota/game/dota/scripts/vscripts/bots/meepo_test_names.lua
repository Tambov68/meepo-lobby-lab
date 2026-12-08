-- Fan preset based on historical nicknames. Dota assigns these to bot slots.
local radiant = {"Spirit.Yatoro", "Spirit.TORONTOTOKYO", "Spirit.Collapse", "Spirit.Mira", "Spirit.Miposhka"}
local dire = {"NAVI.XBOCT", "NAVI.Dendi", "NAVI.LightOfHeaveN", "NAVI.ArtStyle", "NAVI.Puppey"}

return function(team)
    local names
    if team == TEAM_RADIANT then
        names = radiant
    elseif team == TEAM_DIRE then
        names = dire
    else
        return {}
    end
    return {names[1], names[2], names[3], names[4], names[5]}
end
