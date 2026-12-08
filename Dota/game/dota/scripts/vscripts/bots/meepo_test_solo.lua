return function()
    if GetGameMode() ~= 1 then return false end
    local people, meepo = 0, false
    for _, team in ipairs({TEAM_RADIANT, TEAM_DIRE}) do
        for _, id in ipairs(GetTeamPlayers(team) or {}) do
            if not IsPlayerBot(id) then
                people = people + 1
                if GetSelectedHeroName(id) == "npc_dota_hero_meepo" then meepo = true end
            end
        end
    end
    return people == 1 and meepo
end
