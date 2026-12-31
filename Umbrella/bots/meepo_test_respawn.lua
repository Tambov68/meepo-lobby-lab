-- Возрождает погибших противников в локальном лобби.

local server = dofile("bots/meepo_test_server")
local heroes, _, enemy_team = server.session()
if not heroes then return end

local respawned = 0
for _, hero in ipairs(heroes) do
    if server.is_bot(hero) and hero:GetTeamNumber() == enemy_team and not hero:IsAlive() and not hero:HasModifier("modifier_arc_warden_tempest_double")
        and hero:UnitCanRespawn() then
        hero:SetTimeUntilRespawn(1)
        respawned = respawned + 1
    end
end
print("[MeepoBotTests] opponents queued for respawn: " .. respawned)
