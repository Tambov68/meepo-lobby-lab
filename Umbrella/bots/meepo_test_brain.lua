-- Meepo Bot Tests для Dota 2
-- setup_bot(id) создаёт функцию Think для героя из bot_*.lua.
-- Стартовый сценарий и предметы задаются в meepo_test_config.lua.

--#region Профили героев и переключение сценариев
local config = require(GetScriptDirectory() .. "/meepo_test_config")
local shop = require(GetScriptDirectory() .. "/meepo_test_shop")
local meepo = "npc_dota_hero_meepo"
local scenario = config.scenario
local listening = false
local mixed_teams = {}
local assembly
local kits={}
for _,entry in ipairs(config.heroes) do
    if entry.id~="arc" then kits[entry.name]=config.loadouts[entry.id] end
end
local function assembled()
    local seen={}
    local rally=Vector(7050,6500,256)
    for i=1,5 do
        local unit=GetTeamMember(i)
        if not unit or unit:IsNull() or not unit:IsAlive() or unit:IsIllusion() then return false end
        local name=unit:GetUnitName()
        local kit=kits[name]
        if seen[name] or not kit or GetUnitToLocationDistance(unit,rally)>1600 then return false end
        seen[name]=true
        local slots={}
        for slot=0,5 do
            local gear=unit:GetItemInSlot(slot)
            if not gear then return false end
            slots[gear:GetName()]=true
        end
        for _,itemName in ipairs(kit) do
            if not slots[itemName] then return false end
        end
    end
    return true
end
local function gathering(bot,state,now)
    if not assembly then return false end
    local t=GameTime()
    if t>=assembly.check then
        assembly.check=t+0.2
        if assembled() then
            assembly=nil
            return false
        end
        if t>=assembly.limit and not assembly.warned then
            assembly.warned=true
            print("[MeepoBotTests] waiting for five complete kits at base")
        end
    end
    if now >= (state.rally or -math.huge) and not bot:IsUsingAbility() and not bot:IsChanneling() then
        state.rally=now+0.6
        bot:Action_MoveToLocation(Vector(7050,6500,256))
    end
    return true
end
local profiles = {
    willow = {"dark_willow_cursed_crown","dark_willow_bramble_maze","dark_willow_shadow_realm","dark_willow_terrorize"},
    lina = {"lina_light_strike_array","lina_dragon_slave","lina_fiery_soul","lina_laguna_blade"},
    shaker = {"earthshaker_fissure","earthshaker_enchant_totem","earthshaker_aftershock","earthshaker_echo_slam"},
    legion = {"legion_commander_overwhelming_odds","legion_commander_press_the_attack","legion_commander_moment_of_courage","legion_commander_duel"},
    qop = {"queenofpain_blink","queenofpain_scream_of_pain","queenofpain_shadow_strike","queenofpain_sonic_wave"},
}

local function listen_for_scenario(team)
    if listening then return end
    listening = true
    local enemy = team == TEAM_RADIANT and TEAM_DIRE or TEAM_RADIANT
    InstallChatCallback(function(message)
        local id = message.playerid or message.player_id
        local name = type(message.string) == "string" and message.string:match("^!meepotest ([a-z]+)$")
        for _,player in ipairs(GetTeamPlayers(enemy)) do
            if player == id and not IsPlayerBot(player) and GetSelectedHeroName(player) == meepo then
                if shop.request(message.string) then
                    if message.string=="!meepogear all" then
                        assembly={check=GameTime(),limit=GameTime()+240}
                        mixed_teams={}
                    end
                    return
                end
                if not name or (not profiles[name] and name ~= "mixed" and name ~= "off") then return end
                if scenario ~= name then
                    mixed_teams = {}
                    if config.log_orders then print("[MeepoBotTests] scenario: " .. name) end
                end
                scenario = name
                return
            end
        end
    end)
end

--#endregion

--#region Способности, предметы и выбор цели
local function health_fraction(unit)
    return unit:GetHealth() / math.max(1, unit:GetMaxHealth())
end

local function ready(bot, name)
    if bot:IsSilenced() then return nil end
    local spell = bot:GetAbilityByName(name)
    return spell and spell:GetLevel() > 0 and spell:IsFullyCastable() and spell or nil
end

local function item(bot, name)
    if bot.IsMuted and bot:IsMuted() then return nil end
    local slot = bot:FindItemSlot(name)
    local candidate = slot >= 0 and slot < 6 and bot:GetItemInSlot(slot)
    return candidate and candidate:IsFullyCastable() and candidate or nil
end

local function alive(unit)
    return unit and (not unit.IsNull or not unit:IsNull()) and unit:IsAlive()
end

local function inside_base(point)
    local dx,dy=point.x+7200,point.y+6650
    return dx*dx+dy*dy < 2400*2400
end

local function visible_meepo(unit)
    return alive(unit) and unit:CanBeSeen() and unit:GetUnitName() == meepo
        and not unit:IsIllusion() and not unit:IsInvulnerable() and not inside_base(unit:GetLocation())
end

local function enemy_meepos(bot)
    local targets = {}
    for _,unit in ipairs(bot:GetNearbyHeroes(1550, true, BOT_MODE_NONE) or {}) do
        if visible_meepo(unit) then
            targets[#targets + 1] = unit
        end
    end
    return targets
end

local function choose(bot, targets, range, cluster_radius, pierces, focus)
    local best, best_score, best_count = nil, -math.huge, 0
    for _,unit in ipairs(targets) do
        local point = unit:GetLocation()
        local distance = GetUnitToLocationDistance(bot, point)
        if distance <= range and (pierces or not unit:IsMagicImmune()) then
            local count = 1
            if cluster_radius then
                for _,neighbor in ipairs(targets) do
                    if unit ~= neighbor and GetUnitToLocationDistance(neighbor, point) <= cluster_radius then
                        count = count + 1
                    end
                end
            end
            local score = count * 1000 - distance * 0.35 - health_fraction(unit) * 100 + (unit == focus and 580 or 0)
            if score > best_score then best, best_score, best_count = unit, score, count end
        end
    end
    return best, best_count
end

local function clamp_point(bot, point, range)
    local distance = GetUnitToLocationDistance(bot, point)
    local origin = bot:GetLocation()
    if distance > range and distance > 1 then return origin + (point - origin) * (range / distance) end
    return point
end

local function blink_range(blink)
    local range = blink:GetCastRange()
    return range > 0 and range or blink:GetSpecialValueInt("blink_range")
end

local roles = {
    legion = {depth = 155, side = 60},
    shaker = {depth = 340, side = -180},
    lina = {depth = 625, side = -300},
    willow = {depth = 690, side = 310},
    qop = {depth = 440, side = 365},
}

local function ally_count(scene, point, range, except)
    local count = 0
    for _, ally in ipairs(scene.allies) do
        if ally ~= except and alive(ally) and health_fraction(ally) > 0.38
            and GetUnitToLocationDistance(ally, point) <= range then
            count = count + 1
        end
    end
    return count
end

local function is_escaping(unit)
    if unit:IsChanneling() then return true end
    local ability = unit:IsCastingAbility() and unit.GetCurrentActiveAbility and unit:GetCurrentActiveAbility()
    return ability and ability:GetName() == "meepo_poof" or false
end

local function hard_disabled(unit)
    return unit:IsStunned() or unit:IsHexed() or unit:HasModifier("modifier_legion_commander_duel")
end

local function mixed_scene(bot, local_targets, now)
    local team = bot:GetTeam()
    local scene = mixed_teams[team]
    if not scene or now < scene.updated then
        local ancient = GetAncient(team)
        scene = {allies = {}, control = {}, updated = -math.huge,
            home = ancient and ancient:GetLocation() or GetLaneFrontLocation(team, LANE_MID, -1700)}
        mixed_teams[team] = scene
    end
    if now < scene.updated + 0.11 and (not scene.focus or visible_meepo(scene.focus)) then return scene end
    scene.updated, scene.allies = now, {}
    for slot = 1, 5 do
        local ally = GetTeamMember(slot)
        if alive(ally) then scene.allies[#scene.allies + 1] = ally end
    end
    for target, control in pairs(scene.control) do
        if control.ends <= now or not alive(target) then scene.control[target] = nil end
    end

    local targets, seen = {}, {}
    local function add_targets(units)
        for _, u in ipairs(units or {}) do
            if not seen[u] and visible_meepo(u) then
                seen[u] = true
                targets[#targets + 1] = u
            end
        end
    end
    if GetUnitList and UNIT_LIST_ENEMY_HEROES then add_targets(GetUnitList(UNIT_LIST_ENEMY_HEROES)) end
    add_targets(local_targets)

    local focus, best_score
    for _, u in ipairs(targets) do
        local point = u:GetLocation()
        if ally_count(scene, point, 1580) > 0 then
            local isolated = true
            for _, other in ipairs(targets) do
                if other ~= u and GetUnitToLocationDistance(other, point) <= 460 then isolated = false break end
            end
            local score = (1 - health_fraction(u)) * 1050 + 75 * ally_count(scene, point, 950)
                + (isolated and 70 or 0) + (is_escaping(u) and 350 or 0)
                + (hard_disabled(u) and 45 or 0) + (u == scene.focus and 80 or 0)
            if not best_score or score > best_score then focus, best_score = u, score end
        end
    end
    if focus then
        scene.last_point, scene.last_seen = focus:GetLocation(), now
        if config.log_orders and focus ~= scene.focus then
            print(string.format("[MeepoBotTests] %.2f mixed focus hp=%.0f%% point=%.0f,%.0f", now,
                health_fraction(focus) * 100, scene.last_point.x, scene.last_point.y))
        end
    elseif scene.last_seen and now - scene.last_seen > 1.6 then
        scene.last_seen, scene.last_point = nil, nil
    end
    scene.focus = focus
    return scene
end

local function tower_danger(bot, point)
    for _, tower in ipairs(bot:GetNearbyTowers(1600, true) or {}) do
        if alive(tower) and GetUnitToLocationDistance(tower, point) <= tower:GetAttackRange() + 140 then
            local covered = false
            for _, creep in ipairs(bot:GetNearbyLaneCreeps(1400, false) or {}) do
                if alive(creep) and GetUnitToUnitDistance(tower, creep) <= tower:GetAttackRange() then
                    covered = true
                    break
                end
            end
            if not covered then return true end
        end
    end
    return false
end

local function role_position(role, home, point, depth)
    local x, y = home.x - point.x, home.y - point.y
    local length = math.sqrt(x*x + y*y)
    if length <= 1 then return point end
    local line = point + Vector(x / length, y / length, 0) * (depth or role.depth)
    local flank = line + Vector(-y / length, x / length, 0) * role.side
    if IsLocationPassable(flank) then return flank end
    if IsLocationPassable(line) then return line end
    local near = point + (line - point) * 0.6
    return IsLocationPassable(near) and near or nil
end

--#endregion

local function setup_bot(id)
    local build = profiles[id]
    listen_for_scenario(GetTeam())
    local state = {next_think = -100, next_order = -100, next_skill = -100}
    local mixed = false
    local scene

    --#region Прокачка, приказы и использование предметов
    local function cast(bot, spell, unit, point, reason)
        if not spell then return false end
        if point and inside_base(point) and (spell:GetName()=="item_blink" or spell:GetName()=="queenofpain_blink") then return false end
        if unit then
            bot:Action_UseAbilityOnEntity(spell, unit)
        elseif point then
            bot:Action_UseAbilityOnLocation(spell, point)
        else
            bot:Action_UseAbility(spell)
        end
        local delay = mixed and math.max(0.11, spell:GetCastPoint() + 0.06)
            or math.max(0.25, spell:GetCastPoint() + 0.15)
        state.next_order = DotaTime() + delay
        if config.log_orders then
            local aim = unit and unit:GetLocation() or point or bot:GetLocation()
            print(string.format("[MeepoBotTests] %.2f %s %s (%.0f, %.0f)%s", DotaTime(), id, spell:GetName(),
                aim.x, aim.y, reason and " " .. reason or ""))
        end
        return true
    end

    local function can_chain(unit, windup, root)
        if not mixed then return true end
        local now, active = DotaTime(), scene.control[unit]
        local disabled = hard_disabled(unit)
        if active and active.ends > now and (root or not active.root)
            and (now <= active.impact + 0.2 or disabled or (active.root and unit:IsRooted())) then
            return now + windup >= active.ends - 0.16
        end
        return not disabled and (not root or not unit:IsRooted())
    end

    local function reserve_control(unit, windup, duration, root)
        if not mixed or not duration or duration <= 0 then return end
        local impact = DotaTime() + windup
        local active, ends = scene.control[unit], impact + duration
        if not active or active.ends <= ends or (active.root and not root) then
            scene.control[unit] = {impact = impact, ends = ends, root = root}
        end
    end

    local function cast_control(bot, spell, unit, duration)
        local windup = spell:GetCastPoint()
        if not can_chain(unit, windup) or not cast(bot, spell, unit, nil, mixed and "chain_control" or nil) then return false end
        reserve_control(unit, windup, duration)
        return true
    end

    local function train(bot, now)
        if now < state.next_skill or bot:GetAbilityPoints() <= 0 then return end
        state.next_skill = now + 0.35
        for _,index in ipairs({4, 1, 2, 3}) do
            local name = build[index]
            local spell = bot:GetAbilityByName(name)
            if spell and spell:CanAbilityBeUpgraded() then
                bot:ActionImmediate_LevelAbility(name)
                return
            end
        end
    end

    local function point_spell(bot, spell, targets, radius, delay, min_hits, speed, control, projectile)
        if not spell then return false end
        local range = spell:GetCastRange()
        if mixed then
            if range <= 0 or radius <= 0 then return false end
            local here, predicted = bot:GetLocation(), {}
            for _, target in ipairs(targets) do
                local distance = GetUnitToUnitDistance(bot, target)
                if distance <= range + radius and not target:IsMagicImmune() then
                    local eta = spell:GetCastPoint() + delay + (speed and math.min(distance, range) / math.max(1, speed) or 0)
                    if not control or can_chain(target, eta, control.root) then
                        predicted[#predicted + 1] = {unit = target, point = target:GetExtrapolatedLocation(eta), eta = eta}
                    end
                end
            end
            local best, best_hits, best_score
            local aims={}
            for i,candidate in ipairs(predicted) do
                aims[#aims+1]=candidate.point
                if not projectile and not (control and control.line) then
                    for j=1,i-1 do
                        local p,q=candidate.point,predicted[j].point
                        local dx,dy=p.x-q.x,p.y-q.y
                        if dx*dx+dy*dy<=4*radius*radius then
                            aims[#aims+1]=Vector((p.x+q.x)/2,(p.y+q.y)/2,p.z)
                        end
                    end
                end
            end
            for _, candidate in ipairs(aims) do
                local aim = clamp_point(bot, candidate, range)
                local dx, dy = aim.x - here.x, aim.y - here.y
                local length = math.sqrt(dx*dx + dy*dy)
                local hits, score = {}, 0
                for _, other in ipairs(predicted) do
                    local hit
                    if projectile or (control and control.line) then
                        if length > 1 then
                            local x, y = other.point.x - here.x, other.point.y - here.y
                            local along, across = (x*dx + y*dy) / length, math.abs(x*dy - y*dx) / length
                            local width=radius
                            if projectile then
                                width=projectile+(radius-projectile)*math.min(1,math.max(0,along/range))
                            end
                            hit = along >= 0 and along <= range and across <= width
                        end
                    else
                        local x, y = other.point.x - aim.x, other.point.y - aim.y
                        hit = x*x + y*y <= radius*radius
                    end
                    if hit then
                        hits[#hits + 1] = other
                        score = score + 10 + (other.unit == scene.focus and 3 or 0)
                    end
                end
                if #hits >= (min_hits or 1) and (not best_score or score > best_score) then
                    best, best_hits, best_score = aim, hits, score
                end
            end
            if not best or not cast(bot, spell, nil, best, "predicted_hits=" .. #best_hits) then return false end
            if control then
                for _, hit in ipairs(best_hits) do reserve_control(hit.unit, hit.eta, control.duration, control.root) end
            end
            return true
        end
        local target, hits = choose(bot, targets, range + math.min(radius,150), radius)
        if not target or hits < (min_hits or 1) then return false end
        local travel = speed and GetUnitToUnitDistance(bot, target) / math.max(1, speed) or 0
        local future = target:GetExtrapolatedLocation(spell:GetCastPoint() + delay + travel)
        local point = clamp_point(bot, future, range)
        if GetUnitToLocationDistance(target, point) > radius + 160 then return false end
        return cast(bot, spell, nil, point)
    end

    local function pressured_target(bot, cast_range, targets, threshold, acceptable)
        local best
        for _, target in ipairs(targets) do
            local hp = health_fraction(target)
            if hp <= threshold and not target:IsMagicImmune() and GetUnitToUnitDistance(bot, target) <= cast_range
                and (not acceptable or acceptable(target)) then
                best, threshold = target, hp
            end
        end
        return best
    end

    local function catch_items(bot, targets, interrupt)
        local hex = item(bot, "item_sheepstick")
        local target = hex and pressured_target(bot, hex:GetCastRange(), targets, 1, function(u)
            return can_chain(u, hex:GetCastPoint())
        end)
        if target then return cast_control(bot, hex, target, hex:GetSpecialValueFloat("sheep_duration")) end

        local bloodthorn = item(bot, "item_bloodthorn")
        target = bloodthorn and pressured_target(bot, bloodthorn:GetCastRange(), targets, 1, function(u)
            return not u:IsSilenced() and can_chain(u, bloodthorn:GetCastPoint()) and (not interrupt or not u:IsChanneling())
        end)
        if target then
            return cast(bot, bloodthorn, target, nil, "silence_escape")
        end

        local gleipnir = not interrupt and item(bot, "item_gungir")
        if gleipnir then
            return point_spell(bot, gleipnir, targets, gleipnir:GetSpecialValueInt("radius"), 0, 2, nil,
                {duration = gleipnir:GetSpecialValueFloat("duration"), root = true})
        end
    end

    local function sonic_wave(bot, wave, targets)
        local length = wave:GetSpecialValueInt("distance")
        local cast_range = wave:GetCastRange()
        if length <= 0 or cast_range <= 0 then return false end
        local speed = math.max(1, wave:GetSpecialValueInt("speed"))
        local start_width = wave:GetSpecialValueInt("starting_aoe")
        local end_width = wave:GetSpecialValueInt("final_aoe")
        local damage = wave:GetSpecialValueInt("damage")
        local here = bot:GetLocation()
        local predicted = {}
        for _, target in ipairs(targets) do
            local distance = GetUnitToUnitDistance(bot, target)
            if distance <= length + end_width then
                local where = target:GetExtrapolatedLocation(wave:GetCastPoint() + math.min(distance, length) / speed)
                local dx, dy = where.x - here.x, where.y - here.y
                predicted[#predicted + 1] = {
                    point = where, x = dx, y = dy,
                    lethal = target:GetHealth() <= damage * 0.9,
                    threatened = distance <= 430 and health_fraction(bot) <= 0.52,
                }
            end
        end
        local best, best_score
        for _, aim in ipairs(predicted) do
            local distance = math.sqrt(aim.x * aim.x + aim.y * aim.y)
            if distance > 1 then
                local dx, dy = aim.x / distance, aim.y / distance
                local hits, finish, defend = 0, 0, false
                for _, target in ipairs(predicted) do
                    local forward = target.x * dx + target.y * dy
                    local side = math.abs(target.x * dy - target.y * dx)
                    local width = start_width + (end_width - start_width) * forward / length
                    if forward >= 0 and forward <= length and side <= width then
                        hits = hits + 1
                        if target.lethal then finish = finish + 1 end
                        defend = defend or target.threatened
                    end
                end
                local score = hits * 2 + finish
                if (hits >= 2 or finish > 0 or defend) and (not best_score or score > best_score) then
                    best, best_score = aim.point, score
                end
            end
        end
        return best and cast(bot, wave, nil, clamp_point(bot, best, cast_range))
    end

    --#endregion

    --#region Тактика по героям
    local function willow(bot, targets)
        local crown = ready(bot, build[1])
        if crown then
            local radius = mixed and crown:GetSpecialValueInt("stun_radius") or 520
            local target, count = choose(bot, targets, crown:GetCastRange(), radius, false, scene and scene.focus)
            if target and (not mixed or count >= 2 or (mixed and health_fraction(target) <= 0.55
                and ally_count(scene, target:GetLocation(), 875, bot) > 0)) then
                return cast(bot, crown, target, nil, mixed and "prepare_control" or nil)
            end
        end
        if mixed then
            local fear = ready(bot, build[4])
            if fear and point_spell(bot, fear, targets, fear:GetSpecialValueInt("destination_radius"), 0,
                2, fear:GetSpecialValueInt("destination_travel_speed"), {duration = fear:GetSpecialValueFloat("destination_status_duration")}) then
                return true
            end
            local maze = ready(bot, build[2])
            return point_spell(bot, maze, targets, 220, 0.2)
        end
    end

    local function lina(bot, targets)
        if mixed then
            local cloak = ready(bot, "lina_flame_cloak")
            if cloak and not cloak:IsHidden() and choose(bot, targets, 830) then
                return cast(bot, cloak, nil, nil, "spell_burst")
            end
            local ult = ready(bot, build[4])
            if ult then
                local damage = ult:GetSpecialValueInt("damage")
                local victim, best_hp
                for _, target in ipairs(targets) do
                    if not target:IsMagicImmune() and GetUnitToUnitDistance(bot, target) <= ult:GetCastRange() then
                        local hp = target:GetHealth()
                        local effective = target.GetActualIncomingDamage
                            and target:GetActualIncomingDamage(damage, DAMAGE_TYPE_MAGICAL) or damage * 0.75
                        local supported = hard_disabled(target) and ally_count(scene, target:GetLocation(), 650, bot) > 0
                        if (hp <= effective * 0.97 or (supported and (hp <= effective * 1.15
                            or (target == scene.focus and health_fraction(target) <= 0.55))))
                            and (not best_hp or hp < best_hp) then
                            victim, best_hp = target, hp
                        end
                    end
                end
                if victim then return cast(bot, ult, victim, nil, "finish") end
            end
        end
        local stun = ready(bot, build[1])
        if stun then
            local radius = stun:GetSpecialValueInt("light_strike_array_aoe")
            local delay = stun:GetSpecialValueFloat("light_strike_array_delay_time")
            if point_spell(bot, stun, targets, math.max(120,radius), delay, 1, nil,
                {duration = stun:GetSpecialValueFloat("light_strike_array_stun_duration")}) then return true end
        end
        if mixed then
            local ethereal = item(bot, "item_ethereal_blade")
            local target = ethereal and pressured_target(bot, ethereal:GetCastRange(), targets, 0.60, function(u)
                return not u:IsAttackImmune() and not u:HasModifier("modifier_legion_commander_duel")
            end)
            if target then return cast(bot, ethereal, target) end
            local dagon = item(bot, "item_dagon_5")
            target = dagon and pressured_target(bot, dagon:GetCastRange(), targets, 0.48)
            if target then return cast(bot, dagon, target) end
            local dragon = ready(bot, build[2])
            if dragon then
                return point_spell(bot, dragon, targets, dragon:GetSpecialValueInt("dragon_slave_width_end"),
                    0, 1, dragon:GetSpecialValueInt("dragon_slave_speed"), nil, math.max(1,dragon:GetSpecialValueInt("dragon_slave_width_initial")))
            end
        end
    end

    local function shaker(bot, targets)
        local echo = ready(bot, build[4])
        if echo then
            local radius = math.max(300, echo:GetSpecialValueInt("echo_slam_damage_range")) - 70
            local aftershock = bot:GetAbilityByName(build[3])
            local aftershock_range = aftershock and aftershock:GetSpecialValueInt("aftershock_range") or 0
            local close, fresh = 0, 0
            local affected = {}
            for _,unit in ipairs(targets) do
                local distance = GetUnitToUnitDistance(bot, unit)
                if not unit:IsMagicImmune() and distance <= radius then
                    close = close + 1
                    if can_chain(unit, echo:GetCastPoint()) then
                        fresh = fresh + 1
                        if distance <= aftershock_range then affected[#affected + 1] = unit end
                    end
                end
            end
            if close >= 2 and (not mixed or fresh > 0) and cast(bot, echo, nil, nil, mixed and "cluster" or nil) then
                if aftershock and aftershock:GetLevel() > 0 then
                    for _, unit in ipairs(affected) do reserve_control(unit, echo:GetCastPoint(), aftershock:GetDuration()) end
                end
                return true
            end
            local blink = item(bot,"item_blink")
            if blink and not bot:IsRooted() then
                local range = mixed and blink_range(blink) - 25 or 1180
                local target, count = choose(bot, targets, range, radius, false, scene and scene.focus)
                if target and count >= 2 and (not mixed or (close < 2 and not tower_danger(bot, target:GetLocation())
                    and ally_count(scene, target:GetLocation(), 1120, bot) > 0)) then
                    return cast(bot, blink, nil, target:GetLocation(), mixed and "echo_entry" or nil)
                end
            end
        end
        if mixed then
            local totem = ready(bot, build[2])
            local passive = bot:GetAbilityByName(build[3])
            if totem and passive and passive:GetLevel() > 0 then
                local radius = passive:GetSpecialValueInt("aftershock_range")
                local victim = choose(bot, targets, radius, nil, false, scene.focus)
                if victim and can_chain(victim, totem:GetCastPoint()) and cast(bot, totem, bot:HasScepter() and bot or nil, nil, "aftershock") then
                    for _, u in ipairs(targets) do
                        if not u:IsMagicImmune() and GetUnitToUnitDistance(bot, u) <= radius then
                            reserve_control(u, totem:GetCastPoint(), passive:GetDuration())
                        end
                    end
                    return true
                end
            end
            local refresher = item(bot, "item_refresher")
            local slam = bot:GetAbilityByName(build[4])
            if refresher and slam and slam:GetLevel() > 0 and not slam:IsCooldownReady() then
                local _, clustered = choose(bot, targets, 570, 400)
                if clustered >= 2 then return cast(bot, refresher) end
            end
            local fissure = ready(bot, build[1])
            if fissure then
                return point_spell(bot, fissure, targets, fissure:GetSpecialValueInt("fissure_radius"), 0, 1, nil,
                    {duration = fissure:GetSpecialValueFloat("stun_duration"), line = true})
            end
        end
    end

    local function legion(bot, targets)
        if mixed then
            local press = ready(bot, build[2])
            if press then
                local ally, score
                for _, other in ipairs(scene.allies) do
                    if alive(other) and not other:IsInvulnerable() and not other:IsMagicImmune()
                        and GetUnitToUnitDistance(bot, other) <= press:GetCastRange()
                        and (hard_disabled(other) or other:IsSilenced() or other:IsRooted()) then
                        local value = 1 - health_fraction(other)
                        if value >= 0.27 and (not score or value > score) then ally, score = other, value end
                    end
                end
                if ally then return cast(bot, press, ally, nil, "save_ally") end
            end
        end

        local duel = ready(bot, build[4])
        local candidates = targets
        if mixed and duel then
            candidates = {}
            for _, u in ipairs(targets) do
                local point = u:GetLocation()
                if can_chain(u, duel:GetCastPoint()) and not tower_danger(bot, point)
                    and (health_fraction(u) <= 0.42 or ally_count(scene, point, 900, bot) > 0) then
                    candidates[#candidates+1] = u
                end
            end
        end
        local target = duel and choose(bot, candidates, duel:GetCastRange(), nil, true, scene and scene.focus)
        if target then
            if mixed then
                local protection = item(bot, "item_black_king_bar")
                if protection and #targets >= 2 then return cast(bot, protection, nil, nil, "protect_duel") end
                local reflect = item(bot, "item_blade_mail")
                if reflect then return cast(bot, reflect) end
            end
            return cast_control(bot, duel, target, duel:GetSpecialValueFloat("duration"))
        end
        local blink = duel and item(bot, "item_blink")
        if blink and not bot:IsRooted() then
            local range = mixed and blink_range(blink) - 30 or 1160
            local victim = choose(bot, candidates, range, nil, true, scene and scene.focus)
            if victim then return cast(bot, blink, nil, victim:GetLocation(), mixed and "duel_entry" or nil) end
        end
        if mixed then
            local odds = ready(bot,build[1])
            if odds and choose(bot,targets,300) then return cast(bot,odds) end
        end
    end

    local function qop(bot,targets)
        if mixed then
            local wave = ready(bot, build[4])
            if wave and sonic_wave(bot, wave, targets) then return true end
        end
        local target = choose(bot,targets,1000)
        local blink = ready(bot,build[1])
        if target and blink and not bot:IsRooted() and (bot:WasRecentlyDamagedByAnyHero(1.0) or GetUnitToUnitDistance(bot,target)<375)
            and (not mixed or health_fraction(bot)<0.48) then
            local here = bot:GetLocation()
            local home = GetLaneFrontLocation(bot:GetTeam(),LANE_MID,-1300)
            if GetUnitToLocationDistance(bot,home)>250 then
                return cast(bot,blink,nil,clamp_point(bot,home,math.max(400,blink:GetCastRange()-35)))
            end
            local offset = here-target:GetLocation()
            local distance = GetUnitToUnitDistance(bot,target)
            if distance>1 then return cast(bot,blink,nil,here+offset*(math.min(750,blink:GetCastRange()-35)/distance)) end
        end
        if mixed then
            local scream = ready(bot, build[2])
            if scream and choose(bot, targets, scream:GetSpecialValueInt("area_of_effect")) then
                return cast(bot, scream)
            end
            local shadow = ready(bot,build[3])
            local victim = shadow and choose(bot,targets,shadow:GetCastRange(),nil,false,scene.focus)
            if victim then
                if bot:HasScepter() then return cast(bot, shadow, nil, victim:GetLocation(), "aoe_strike") end
                return cast(bot,shadow,victim)
            end
        end
    end

    --#endregion

    local function phase(name)
        if state.phase ~= name and config.log_orders then
            print(string.format("[MeepoBotTests] %.2f %s %s", DotaTime(), id, name))
        end
        state.phase = name
    end

    local function move(bot, point, name)
        if not point then return end
        if inside_base(point) then point=Vector(-2450,-2150,128) end
        phase(name)
        if GetUnitToLocationDistance(bot, point) > 100 then
            bot:Action_MoveToLocation(point)
            state.next_order = DotaTime() + 0.15
        end
    end

    local function counterplay(bot, targets)
        if #targets == 0 then return false end
        local close, casting = 0, false
        for _, u in ipairs(targets) do
            local d = GetUnitToUnitDistance(bot, u)
            if d <= 460 then close = close + 1 end
            if d <= 700 and is_escaping(u) and not u:IsMagicImmune() then
                if catch_items(bot, {u}, true) then return true end
                casting = true
            end
        end
        if id == "willow" then
            local eul = item(bot, "item_cyclone")
            if eul then
                for _, u in ipairs(targets) do
                    if is_escaping(u) and not u:IsMagicImmune() and can_chain(u, eul:GetCastPoint())
                        and GetUnitToUnitDistance(bot, u) <= eul:GetCastRange() then
                        return cast_control(bot, eul, u, eul:GetSpecialValueFloat("cyclone_duration"))
                    end
                end
            end
            local cape = item(bot, "item_glimmer_cape")
            if cape then
                local patient, hp = nil, 0.48
                for _, ally in ipairs(scene.allies) do
                    if alive(ally) and health_fraction(ally) < hp and ally:WasRecentlyDamagedByAnyHero(1.0)
                        and GetUnitToUnitDistance(bot, ally) <= cape:GetCastRange() and not ally:IsMagicImmune() then
                        patient, hp = ally, health_fraction(ally)
                    end
                end
                if patient then return cast(bot, cape, patient, nil, "cover_ally") end
            end
            local force = item(bot, "item_force_staff")
            if force and close > 0 and health_fraction(bot) < 0.55 and bot:IsFacingLocation(scene.home, 36) then
                return cast(bot, force, bot, nil, "force_home")
            end
        end
        local trapped = bot:IsRooted() and (close > 0 or casting or bot:WasRecentlyDamagedByAnyHero(0.8))
        if not bot:IsMagicImmune() and (trapped or close >= 2 or (casting and close > 0)) then
            if id == "willow" then
                local realm = ready(bot, build[3])
                if realm then return cast(bot, realm, nil, nil, "evade_focus") end
                if bot:HasModifier("modifier_dark_willow_shadow_realm_buff") then return false end
            end
            local bkb = item(bot, "item_black_king_bar")
            if bkb then return cast(bot, bkb, nil, nil, "break_net_or_burst") end
        end
        return false
    end

    local function recover(bot, targets)
        local hp = health_fraction(bot)
        if state.retreating and hp >= 0.72 and not bot:WasRecentlyDamagedByAnyHero(1.0) then
            state.retreating = false
        end
        if hp <= 0.32 or (hp <= 0.48 and #targets > 0 and bot:WasRecentlyDamagedByAnyHero(1.0)
            and ally_count(scene, bot:GetLocation(), 760, bot) == 0) then
            state.retreating = true
        end
        if not state.retreating then return false end

        local home = GetShopLocation(bot:GetTeam(), SHOP_HOME) or scene.home
        local danger = #targets > 0 and bot:WasRecentlyDamagedByAnyHero(1.1)
        if danger and not bot:IsRooted() and GetUnitToLocationDistance(bot, home) > 750 then
            local escape = id == "qop" and ready(bot, build[1]) or item(bot, "item_blink")
            local range = escape and blink_range(escape) - 35 or 0
            if range > 0 then
                local point = clamp_point(bot, home, range)
                if IsLocationPassable(point) and not tower_danger(bot, point) and cast(bot, escape, nil, point, "retreat") then
                    phase("retreat")
                    return true
                end
            end
        elseif danger and bot:IsRooted() then
            local bkb = item(bot, "item_black_king_bar")
            if bkb and cast(bot, bkb, nil, nil, "retreat_dispel") then return true end
        end
        move(bot, home, "recover")
        return true
    end

    local function attack(bot, target, reason)
        if inside_base(target:GetLocation()) then
            return move(bot,Vector(-2450,-2150,128),"hold_fountain_range")
        end
        phase(reason)
        bot:Action_AttackUnit(target, true)
        state.next_order = DotaTime() + math.max(0.35, bot:GetAttackPoint() + 0.08)
    end

    local function fight_position(bot, targets)
        local role, here = roles[id], bot:GetLocation()
        local target = choose(bot, targets, 1550, nil, true, scene.focus)
        if target then
            local point = target:GetLocation()
            local distance = GetUnitToUnitDistance(bot, target)
            local alone = role.depth < 400 and health_fraction(target) > 0.50
                and ally_count(scene, point, 900, bot) == 0
            local too_close = role.depth >= 400 and distance < role.depth * 0.57 and not hard_disabled(target)
            if not (alone or (too_close and not bot:IsMagicImmune() and health_fraction(target) > 0.30) or target:IsAttackImmune() or bot:IsDisarmed())
                and distance <= bot:GetAttackRange() + 60 and not tower_danger(bot, here) then
                return attack(bot, target, "focus_attack")
            end
            local position = role_position(role, scene.home, point, alone and 590 or nil)
            if position and not tower_danger(bot, position) then
                return move(bot, position, alone and "rally" or "reposition")
            end
            return move(bot, GetLaneFrontLocation(bot:GetTeam(), LANE_MID, -650), "hold_tower_range")
        end

        if scene.last_point and not tower_danger(bot, scene.last_point) then
            local position = role_position(role, scene.home, scene.last_point)
            if position then return move(bot, position, "last_seen") end
        end
        local river=Vector(-320,-270,0)
        move(bot,role_position(role,scene.home,river) or river,"hold_mid")
    end

    --#region Цикл Think
    local handlers = {willow=willow,lina=lina,shaker=shaker,legion=legion,qop=qop}
    return function()
        local bot = GetBot()
        if shop.tick(bot, id) then return end
        if not bot or bot:IsIllusion() then return end
        if not bot:IsAlive() then state.phase, state.retreating = nil, false return end
        local now = DotaTime()
        if now < state.next_think then return end
        state.next_think = now + (scenario == "mixed" and 0.065 or 0.13)
        mixed = scenario == "mixed"
        local active = mixed or scenario == id
        if active and not state.active and config.log_orders then
            print("[MeepoBotTests] active: " .. id .. " (" .. scenario .. ")")
        end
        train(bot,now)
        if not active then
            if state.active then state.returning = true end
            state.active, state.retreating, state.phase = false, false, nil
            if state.returning and now >= state.next_order and not bot:IsUsingAbility() and not bot:IsChanneling() then
                local ancient = GetAncient(bot:GetTeam())
                if ancient and GetUnitToUnitDistance(bot,ancient) > 400 then
                    bot:Action_MoveToLocation(ancient:GetLocation())
                    state.next_order = now + 1
                else
                    state.returning = false
                end
            end
            return
        end
        state.active, state.returning = true, false
        if mixed and gathering(bot,state,now) then return end
        if now < state.next_order or bot:IsUsingAbility() or bot:IsCastingAbility()
            or bot:IsChanneling() or hard_disabled(bot) then return end
        if inside_base(bot:GetLocation()) then
            return move(bot,Vector(-2450,-2150,128),"leave_fountain")
        end
        local targets = enemy_meepos(bot)
        if mixed then
            scene = mixed_scene(bot, targets, now)
            if counterplay(bot, targets) or recover(bot, targets) then return end
            if bot:WasRecentlyDamagedByTower(0.9) and tower_danger(bot, bot:GetLocation()) then
                return move(bot, clamp_point(bot, scene.home, 550), "drop_tower_aggro")
            end
            local focus = scene.focus
            if focus and visible_meepo(focus) and (id == "willow" or id == "qop")
                and catch_items(bot, {focus}, true) then return end
            if id == "qop" then
                local shiva = item(bot, "item_shivas_guard")
                if shiva then
                    local victim, count = choose(bot, targets, 680, 500, false, focus)
                    if victim and (count >= 2 or health_fraction(victim) < 0.42) then
                        return cast(bot, shiva, nil, nil, "slow_cluster")
                    end
                end
            end
            if (id == "lina" or id == "willow") and focus and visible_meepo(focus)
                and not bot:IsRooted() and health_fraction(bot) > 0.60 and GetUnitToUnitDistance(bot, focus) > 950
                and (hard_disabled(focus) or health_fraction(focus) < 0.45)
                and ally_count(scene, focus:GetLocation(), 650, bot) > 0 then
                local blink = item(bot, "item_blink")
                local point = blink and role_position(roles[id], scene.home, focus:GetLocation(), 485)
                if point and GetUnitToLocationDistance(bot, point) < blink_range(blink) - 25
                    and not tower_danger(bot, point) and not choose(bot, targets, 420, nil, true) then
                    return cast(bot, blink, nil, point, "follow_initiation")
                end
            end
            if handlers[id](bot, targets) or catch_items(bot, targets) then return end
            return fight_position(bot, targets)
        end
        scene, state.retreating, state.phase = nil, false, nil
        if handlers[id](bot,targets) then return end
        local target = choose(bot,targets,1250,nil,true)
        local destination = Vector(-320,-270,0)
        if target then
            local distance = GetUnitToUnitDistance(bot,target)
            if config.attack_in_single_scenario and distance < bot:GetAttackRange()+90 then
                bot:Action_AttackUnit(target,true)
                state.next_order=now+0.65
                return
            end
            local stand_off = id=="legion" and 110 or (id=="shaker" and 400 or 590)
            if distance <= stand_off then return end
            destination = clamp_point(target,bot:GetLocation(),stand_off)
        end
        if inside_base(destination) then destination=Vector(-2450,-2150,128) end
        if GetUnitToLocationDistance(bot,destination)>100 then
            bot:Action_MoveToLocation(destination)
            state.next_order=now+0.45
        end
    end
    --#endregion
end

return setup_bot
