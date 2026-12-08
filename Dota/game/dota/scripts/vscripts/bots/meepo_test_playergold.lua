local s = dofile("bots/meepo_test_server")
local _, _, _, player = s.session()
if player ~= nil then
    PlayerResource:ModifyGold(player, 32000, true, DOTA_ModifyGold_Unspecified or 0)
    print("[MeepoBotTests] Meepo gold: +32000")
end
