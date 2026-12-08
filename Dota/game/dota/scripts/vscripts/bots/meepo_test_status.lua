local s = dofile("bots/meepo_test_server")
local heroes, _, enemy = s.session()
if not heroes then print("[MeepoBotTests] Lua loaded; solo LAN 4+5 not confirmed"); return end
print("[MeepoBotTests] Server Lua OK (original bots)")
for _, h in ipairs(heroes) do
    if s.is_bot(h) and h:GetTeamNumber() == enemy then
        print("[MeepoBotTests] enemy: " .. h:GetUnitName())
    end
end
