-- Настройки Meepo Bot Tests.
-- scenario выбирает стартовый сценарий, loadouts задаёт тестовые предметы.

return {
    -- willow, lina, shaker, legion, qop, mixed
    scenario = "willow",
    log_orders = true,
    attack_in_single_scenario = false,
    loadouts = {
        willow = {"item_arcane_boots", "item_blink", "item_gungir", "item_sheepstick", "item_octarine_core", "item_black_king_bar"},
        lina = {"item_power_treads", "item_blink", "item_gungir", "item_ethereal_blade", "item_dagon_5", "item_black_king_bar"},
        shaker = {"item_blink", "item_arcane_boots", "item_refresher", "item_black_king_bar", "item_shivas_guard", "item_heart"},
        legion = {"item_blink", "item_blade_mail", "item_black_king_bar", "item_phase_boots", "item_greater_crit", "item_assault"},
        qop = {"item_power_treads", "item_bloodthorn", "item_sheepstick", "item_black_king_bar", "item_shivas_guard", "item_ultimate_scepter"},
    },
    heroes = {
        {id = "willow", name = "npc_dota_hero_dark_willow"},
        {id = "lina", name = "npc_dota_hero_lina"},
        {id = "shaker", name = "npc_dota_hero_earthshaker"},
        {id = "legion", name = "npc_dota_hero_legion_commander"},
        {id = "qop", name = "npc_dota_hero_queenofpain"},
    },
}
