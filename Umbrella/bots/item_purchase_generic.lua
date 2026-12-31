if GetGameMode() == 11 and require(GetScriptDirectory() .. "/meepo_test_mode") then
    function ItemPurchaseThink() end
    return
end
local function arc_drill()
	if GetGameMode() ~= 11 then return false end
	local radiant = GetTeamPlayers(TEAM_RADIANT)
	local dire = GetTeamPlayers(TEAM_DIRE)
	if not radiant or #radiant ~= 5 or not dire or #dire ~= 5 then return false end
	local humans, arc = 0, false
	for _, id in ipairs(radiant) do
		if not IsPlayerBot(id) then return false end
		if GetSelectedHeroName(id) == "npc_dota_hero_arc_warden" then arc = true end
	end
	for _, id in ipairs(dire) do
		if not IsPlayerBot(id) then humans = humans + 1 end
	end
	return arc and humans == 1
end
if arc_drill() then
	function ItemPurchaseThink() end
	return
end
