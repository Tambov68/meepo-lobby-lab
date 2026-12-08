local s = dofile("bots/meepo_test_server")
local heroes = s.session()
if not heroes then return end
local seen = {}
for _, hero in ipairs(heroes) do
    if s.is_bot(hero) then
        local id = hero:GetPlayerOwnerID()
        if not seen[id] then
            seen[id] = true
            for _ = 1, 29 do
                local before = hero:GetLevel()
                if before >= 30 then break end
                hero:HeroLevelUp(false)
                if hero:GetLevel() <= before then break end
            end
            PlayerResource:ModifyGold(id, 32000, true, DOTA_ModifyGold_Unspecified or 0)
        end
    end
end
print("[MeepoBotTests] Bot level and gold requested")
