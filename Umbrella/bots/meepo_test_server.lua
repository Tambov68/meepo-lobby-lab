-- Общая проверка локального лобби и определение команд для серверных кнопок.

local function is_bot(hero)
    if hero:IsNull() or not hero:IsRealHero() then return false end
    local owner = hero:GetPlayerOwnerID()
    return owner >= 0 and PlayerResource:IsFakeClient(owner)
end

local function session()
    if not IsServer() or not GameRules or IsDedicatedServer() or not Convars:GetBool("sv_cheats") then return end
    if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then return end

    if GetMapName() ~= "dota" then return end
    local heroes = HeroList:GetAllHeroes()
    local human, team, allied, enemies = nil, nil, 0, 0
    local bots = {}
    for id = 0, (DOTA_MAX_PLAYERS or 64) - 1 do
        if PlayerResource:IsValidPlayerID(id) then
            local t = PlayerResource:GetTeam(id)
            if t ~= DOTA_TEAM_GOODGUYS and t ~= DOTA_TEAM_BADGUYS then return end
            if PlayerResource:IsFakeClient(id) then
                bots[#bots + 1] = t
            else
                if human ~= nil then return end
                local h = PlayerResource:GetSelectedHeroEntity(id)
                if not h or h:GetUnitName() ~= "npc_dota_hero_meepo" then return end
                human, team = id, t
            end
        end
    end
    if human == nil then return end
    local enemy = team == DOTA_TEAM_GOODGUYS and DOTA_TEAM_BADGUYS or DOTA_TEAM_GOODGUYS
    for _,t in ipairs(bots) do
        if t==team then allied=allied+1 else enemies=enemies+1 end
    end
    if allied ~= 4 or enemies ~= 5 then return end
    local expected = team == DOTA_TEAM_GOODGUYS and "npc_dota_hero_dark_willow" or "npc_dota_hero_arc_warden"
    local found = false
    for _, hero in ipairs(heroes) do
        if is_bot(hero) and hero:GetTeamNumber() == enemy and hero:GetUnitName() == expected then found = true end
    end
    if not found then return end
    return heroes, team, enemy, human
end

return {session = session, is_bot = is_bot}
