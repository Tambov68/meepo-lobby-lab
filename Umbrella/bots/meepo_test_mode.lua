if GetGameMode() ~= 11 then return false end
local human
for _, team in ipairs({TEAM_RADIANT, TEAM_DIRE}) do
    local slots = GetTeamPlayers(team)
    if not slots or #slots ~= 5 then return false end
    for _, id in ipairs(slots) do
        if id < 0 then return false end
        if not IsPlayerBot(id) then
            if human then return false end
            human = team
        end
    end
end
return human == TEAM_RADIANT
