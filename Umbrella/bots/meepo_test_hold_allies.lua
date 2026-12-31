-- Возвращает союзных ботов к фонтану.

local server = dofile("bots/meepo_test_server")
local heroes, team = server.session()
if not heroes then return end

local fountain
for _, building in ipairs(Entities:FindAllByClassname("ent_dota_fountain")) do
    if building:GetTeamNumber() == team then
        fountain = building
        break
    end
end
if not fountain then
    print("[MeepoBotTests] allied fountain not found")
    return
end

local parked = 0
for _, hero in ipairs(heroes) do
    if server.is_bot(hero) and hero:GetTeamNumber() == team and hero:IsAlive() then
        hero:Stop()
        FindClearSpaceForUnit(hero, fountain:GetAbsOrigin(), true)
        parked = parked + 1
    end
end
print("[MeepoBotTests] allies returned to fountain: " .. parked)
