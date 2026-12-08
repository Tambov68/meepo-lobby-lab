-- Функция Think для союзных ботов, которые остаются у фонтана.

local team = GetTeam()
local next_order = -math.huge
local active

return function()
    local bot = GetBot()
    if not bot or not bot:IsAlive() or bot:IsIllusion() then return end
    local now = GameTime()
    if now < next_order then return end
    next_order = now + 1

    if not active then
        for _, id in ipairs(GetTeamPlayers(team)) do
            if not IsPlayerBot(id) and GetSelectedHeroName(id) == "npc_dota_hero_meepo" then
                active = true
                print("[MeepoBotTests] ally stays at fountain: " .. bot:GetUnitName())
                break
            end
        end
    end
    if not active then return end

    local home = GetShopLocation(team, SHOP_HOME)
    if home and GetUnitToLocationDistance(bot, home) > 300 then
        bot:Action_MoveToLocation(home)
    else
        bot:Action_ClearActions(true)
    end
end
