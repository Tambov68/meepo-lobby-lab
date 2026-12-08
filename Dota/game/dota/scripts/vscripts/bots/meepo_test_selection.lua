-- Выбор героев для локального лобби Meepo Bot Tests.

local config = require(GetScriptDirectory() .. "/meepo_test_config")

return function()
    local team = GetTeam()
    local enemy = team == TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT
    local sides = {{team, GetTeamPlayers(team) or {}}, {enemy, GetTeamPlayers(enemy) or {}}}
    local meepo_team, people = nil, 0
    for _, side in ipairs(sides) do
        for _,id in ipairs(side[2]) do
            if not IsPlayerBot(id) then
                people = people + 1
                if GetSelectedHeroName(id) == "npc_dota_hero_meepo" then meepo_team = side[1] end
            end
        end
    end
    if people ~= 1 or not meepo_team then return end
    local heroes = config.heroes
    if meepo_team == team then
        heroes = {
            {name="npc_dota_hero_warlock"}, {name="npc_dota_hero_phantom_assassin"},
            {name="npc_dota_hero_lion"}, {name="npc_dota_hero_juggernaut"},
        }
    end
    local pending, picked = {}, {}
    for _,id in ipairs(GetTeamPlayers(team)) do
        local name = GetSelectedHeroName(id)
        if name and name ~= "" then
            picked[name] = true
        elseif IsPlayerBot(id) and IsPlayerInHeroSelectionControl(id) then
            pending[#pending + 1] = id
        end
    end
    if #pending == 0 then return end
    for _,entry in ipairs(heroes) do
        if entry.id == config.scenario and not picked[entry.name] then
            SelectHero(pending[1], entry.name)
            return
        end
    end
    for _,entry in ipairs(heroes) do
        if not picked[entry.name] then
            SelectHero(pending[1], entry.name)
            return
        end
    end
end
