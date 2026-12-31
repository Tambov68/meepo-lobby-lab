local server = dofile("bots/meepo_test_server")
local heroes = server.session()
if not heroes then return end
local seen = {}
for _, hero in ipairs(heroes) do
    if server.is_bot(hero) and not hero:HasModifier("modifier_arc_warden_tempest_double") then
        local id = hero:GetPlayerOwnerID()
        if not seen[id] then
            seen[id] = true
            for i = 1, 29 do
                local level = hero:GetLevel()
                if level >= 30 then break end
                hero:HeroLevelUp(false)
                if hero:GetLevel() <= level then break end
            end
        end
    end
end
