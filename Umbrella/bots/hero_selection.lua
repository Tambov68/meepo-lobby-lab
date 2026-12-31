local drill = {
	[TEAM_RADIANT] = {{"arc_warden", LANE_MID}, {"axe", LANE_MID}, {"lion", LANE_MID}, {"sven", LANE_MID}, {"lich", LANE_MID}},
	[TEAM_DIRE] = {{"tiny", LANE_MID}, {"puck", LANE_MID}, {"lina", LANE_MID}, {"witch_doctor", LANE_MID}}
}
local lab = {
    [TEAM_RADIANT] = {{"warlock", LANE_MID}, {"phantom_assassin", LANE_MID}, {"lion", LANE_MID}, {"juggernaut", LANE_MID}},
    [TEAM_DIRE] = {{"dark_willow", LANE_MID}, {"lina", LANE_MID}, {"earthshaker", LANE_MID}, {"legion_commander", LANE_MID}, {"queenofpain", LANE_MID}}
}
local function training_draft()
    local side
    for _, team in ipairs({TEAM_RADIANT, TEAM_DIRE}) do
        local slots = GetTeamPlayers(team)
        if not slots or #slots ~= 5 then return end
        for _, id in ipairs(slots) do
            if id < 0 then return end
            if not IsPlayerBot(id) then
                if side then return end
                side = team
            end
        end
    end
    if side == TEAM_RADIANT then return lab end
    if side == TEAM_DIRE then return drill end
end
local function assignment()
    if GetGameMode() ~= 11 then return end
    local draft = training_draft()
    if not draft then return end
    local team, roster = GetTeam(), {}
    local slots = GetTeamPlayers(team)
    if not slots or #slots ~= 5 then return end
    local bots = {}
    for index, id in ipairs(slots) do
        if id < 0 then return end
        if IsPlayerBot(id) then
            bots[#bots+1] = id
        elseif team ~= (draft == lab and TEAM_RADIANT or TEAM_DIRE) then
            return
        end
    end
    if #bots ~= #draft[team] then return end
    table.sort(bots)
    for i,id in ipairs(bots) do roster[id] = draft[team][i] end
    return roster, slots
end

local next_pick = {}
function Think()
    if GetGameState() ~= GAME_STATE_HERO_SELECTION then return end
    local roster, slots = assignment()
    if not roster then return end
    local now = GameTime()
    for _,id in ipairs(slots) do
        if roster[id] and GetSelectedHeroName(id) == "" and IsPlayerInHeroSelectionControl(id)
            and now >= (next_pick[id] or -1000) then
            next_pick[id] = now + 1
            SelectHero(id, "npc_dota_hero_" .. roster[id][1])
            return
        end
    end
end

function UpdateLaneAssignments()
    local roster, slots = assignment()
    if not roster then return end
    local lanes = {}
    for i,id in ipairs(slots) do lanes[i] = roster[id] and roster[id][2] or LANE_MID end
    return lanes
end
