if GetGameMode() == 11 and require(GetScriptDirectory() .. "/meepo_test_mode") then
    local dir = GetScriptDirectory()
    if GetTeam() == TEAM_RADIANT then
        Think = require(dir .. "/meepo_test_ally")
    else
        local hero = GetBot():GetUnitName()
        for _, entry in ipairs(require(dir .. "/meepo_test_config").heroes) do
            if entry.name == hero and entry.id ~= "arc" then
                Think = require(dir .. "/meepo_test_brain")(entry.id)
                break
            end
        end
    end
    if not Think then function Think() end end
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
	local bot = GetBot()
	local shop = require(GetScriptDirectory() .. "/meepo_test_shop")
	local arc = "npc_dota_hero_arc_warden"
	local mid = Vector(-320, -270, 0)
	local skills = {"arc_warden_tempest_double", "arc_warden_flux", "arc_warden_spark_wraith", "arc_warden_magnetic_field"}
	local focus, last_seen, control_at, last_level, next_control
	local actors = {}
	local enabled = true
	if bot and bot:GetUnitName() == arc then
		InstallChatCallback(function(message)
			local id = message.playerid or message.player_id
			if not id or IsPlayerBot(id) or GetSelectedHeroName(id) ~= "npc_dota_hero_meepo" then return end
			if shop.request(message.string) then return end
			if message.string == "!meepotest off" then enabled = false
			elseif message.string == "!meepotest arc" then enabled = true
			else return end
			focus, last_seen, control_at, actors = nil, nil, nil, {}
		end)
	end
	local function ready(a, dist)
		return a and a:IsFullyCastable() and (not dist or a:GetCastRange() >= dist)
	end
	local function poofing(h)
		local spell = h:GetCurrentActiveAbility()
		return spell and spell:GetName() == "meepo_poof" and (h:IsCastingAbility() or h:IsUsingAbility())
	end
	local function choose(unit, now)
		local best, score
		if last_seen and now - last_seen > 2 then focus, next_control = nil, nil end
		for _, h in ipairs(unit:GetNearbyHeroes(1550, true, BOT_MODE_NONE) or {}) do
			if not h:IsNull() and h:CanBeSeen() and h:IsAlive() and h:GetUnitName() == "npc_dota_hero_meepo"
				and not h:IsIllusion() and not h:IsInvulnerable() and not h:HasModifier("modifier_meepo_petrify")
				and not h:HasModifier("modifier_meepo_fling_held") then
				local hp = h:GetHealth() / math.max(1, h:GetMaxHealth())
				local chase = hp < 0.45 or h == focus
				if GetUnitToLocationDistance(h, mid) <= (chase and 2850 or 1850) then
					local clone = true
					for i = 0, 5 do
						local item = h:GetItemInSlot(i)
						if item and item:GetName() ~= "item_power_treads" and item:GetName() ~= "item_boots" then
							clone = false
							break
						end
					end
					local value = hp * 100 + GetUnitToUnitDistance(unit, h) * 0.005 - (clone and 21 or 0)
					if h == focus then value = value - 11 end
					if hp < 0.45 and poofing(h) then value = value - 38 end
					if not best or value < score then best, score = h, value end
				end
			end
		end
		if best then
			if best ~= focus then next_control = nil end
			focus, last_seen = best, now
		end
		return best
	end

	local function kite(u, target, dist, state, now)
		local shot = u:GetLastAttackTime()
		if dist > 380 or dist < 1 or u:IsRooted() or shot == state.shot or shot <= 0
			or now < shot or now - shot > 0.23 or target:GetHealth() / target:GetMaxHealth() < 0.30 then return false end
		local window = u:GetSecondsPerAttack() - (now - shot) - 0.06
		if window < 0.11 then return false end
		local p, t = u:GetLocation(), target:GetLocation()
		local step = math.min(125, window * 300) / dist
		local point = Vector(p.x + (p.x - t.x) * step, p.y + (p.y - t.y) * step, p.z)
		if (point.x - mid.x)^2 + (point.y - mid.y)^2 > 2300^2 then return false end
		u:Action_MoveToLocation(point)
		state.shot, state.attacking, state.due = shot, nil, now + math.min(0.28, window)
		return true
	end

	local function fight(u, double)
		if not u or u:IsNull() or u:GetUnitName() ~= arc or (not double and u:IsIllusion()) then return end
		if not u:IsAlive() then
			if not double then focus, last_seen = nil, nil end
			return
		end
		local now = GameTime()
		local key = double and 2 or 1
		local state = actors[key]
		if not state or state.u ~= u then
			state = {u = u, due = -1000}
			actors[key] = state
		end
		if now < state.due or u:IsStunned() or u:IsHexed() or u:IsChanneling() or u:IsCastingAbility() or u:IsUsingAbility() then return end
		state.due = now + 0.10
		if not double and u:GetAbilityPoints() > 0 and now >= (last_level or -1000) then
			last_level = now + 0.15
			for _, name in ipairs(skills) do
				local a = u:GetAbilityByName(name)
				if a and a:CanAbilityBeUpgraded() then
					u:ActionImmediate_LevelAbility(name)
					break
				end
			end
		end
		if GetGameState() ~= GAME_STATE_GAME_IN_PROGRESS then return end
		if not enabled then
			local home = GetShopLocation(u:GetTeam(), SHOP_HOME)
			if home and GetUnitToLocationDistance(u, home) > 350 then u:Action_MoveToLocation(home)
			else u:Action_ClearActions(true) end
			state.due = now + 0.6
			return
		end
		local target = choose(u, now)
		if not target or GetUnitToLocationDistance(u, mid) > 3000 then
			if GetUnitToLocationDistance(u, mid) > 160 then
				u:Action_MoveToLocation(mid)
				state.due = now + 0.35
			elseif state.attacking then
				u:Action_ClearActions(true)
			end
			state.attacking = nil
			return
		end
		local dist = GetUnitToUnitDistance(u, target)
		local vulnerable = not target:IsMagicImmune()
		local skills_ok = not u:IsSilenced()
		local ult = not double and skills_ok and u:GetAbilityByName(skills[1])
		local items = {}
		if not u:IsMuted() then
			for i = 0, 5 do
				local item = u:GetItemInSlot(i)
				if ready(item) then items[item:GetName()] = item end
			end
		end
		local hp = u:GetHealth() / math.max(1, u:GetMaxHealth())
		local hurt = u:WasRecentlyDamagedByAnyHero(1.6)
		local escaping = poofing(target)
		local hex, silence = items.item_sheepstick, items.item_bloodthorn or items.item_orchid
		local can_control = vulnerable and not target:IsHexed() and not target:IsSilenced() and now >= (control_at or -1000)
		local control
		if can_control then
			if ready(hex, dist) then control = hex end
			if ready(silence, dist) and (not control or (next_control == "silence" and not escaping)) then control = silence end
		end
		local field = skills_ok and u:GetAbilityByName(skills[4])
		local flux = skills_ok and u:GetAbilityByName(skills[2])
		local spark = skills_ok and u:GetAbilityByName(skills[3])
		state.due = now + 0.18
		if items.item_black_king_bar and not u:IsMagicImmune() and (u:IsRooted() or (hurt and dist < 450)) then
			u:Action_UseAbility(items.item_black_king_bar)
		elseif ready(items.item_hurricane_pike, dist) and vulnerable and dist < 325 and not u:IsRooted() and not escaping then
			u:Action_UseAbilityOnEntity(items.item_hurricane_pike, target)
		elseif ready(ult) and not (escaping and control) then
			u:Action_UseAbilityOnLocation(ult, u:GetLocation())
		elseif control then
			u:Action_UseAbilityOnEntity(control, target)
			control_at, next_control = now + 0.36, control == hex and "silence" or "hex"
		elseif items.item_satanic and hp < 0.56 and dist <= u:GetAttackRange() + 70 and not u:HasModifier("modifier_item_satanic_unholy") then
			u:Action_UseAbility(items.item_satanic)
			state.drain = now + 3.2
		elseif (state.drain or 0) > now and dist <= u:GetAttackRange() + 70 and hp < 0.87 then
			if u:GetAttackTarget() ~= target then u:Action_AttackUnit(target, false) end
			state.attacking = target
		elseif ready(field) and (hurt or dist < 450) and not u:HasModifier("modifier_arc_warden_magnetic_field") then
			if ((field:GetBehavior() / ABILITY_BEHAVIOR_POINT) % 2) >= 1 then
				u:Action_UseAbilityOnLocation(field, u:GetLocation())
			else
				u:Action_UseAbility(field)
			end
		elseif items.item_mjollnir and (hurt or dist < 550) and not u:HasModifier("modifier_item_mjollnir_static") then
			u:Action_UseAbilityOnEntity(items.item_mjollnir, u)
		elseif vulnerable and ready(flux, dist) and not target:HasModifier("modifier_arc_warden_flux") then
			u:Action_UseAbilityOnEntity(flux, target)
		elseif vulnerable and ready(spark, dist) and dist <= 1050 then
			u:Action_UseAbilityOnLocation(spark, target:GetLocation())
		elseif items.item_silver_edge and dist <= 1100 and not u:IsInvisible() then
			u:Action_UseAbility(items.item_silver_edge)
			state.attacking = nil
		else
			state.due = now + 0.07
			if not kite(u, target, dist, state, now) and (u:GetAttackTarget() ~= target or state.attacking ~= target) then
				u:Action_AttackUnit(target, false)
				state.attacking = target
				state.due = now + 0.16
			end
		end
	end
	function Think()
		if bot and bot:GetUnitName() == arc and shop.tick(bot, "arc") then return end
		fight(bot, bot and bot:HasModifier("modifier_arc_warden_tempest_double"))
	end
	function MinionThink(unit)
		if unit and not unit:IsNull() and unit:HasModifier("modifier_arc_warden_tempest_double") then fight(unit, true) end
	end
	return
end
