-- Настройки Meepo Bot Tests.
-- scenario выбирает стартовый сценарий, loadouts задаёт тестовые предметы.

return {
    -- willow, lina, shaker, legion, qop, mixed
    scenario = "off",
    log_orders = false,
    attack_in_single_scenario = false,
    loadouts = {
        arc = {"item_travel_boots", "item_mjollnir", "item_bloodthorn", "item_hurricane_pike", "item_black_king_bar", "item_sheepstick"},
        willow = {"item_arcane_boots", "item_cyclone", "item_blink", "item_force_staff", "item_aeon_disk", "item_glimmer_cape"},
        lina = {"item_travel_boots", "item_yasha_and_kaya", "item_ultimate_scepter", "item_blink", "item_black_king_bar", "item_dagon_5"},
        shaker = {"item_power_treads", "item_blink", "item_black_king_bar", "item_ultimate_scepter", "item_octarine_core", "item_refresher"},
        legion = {"item_phase_boots", "item_blade_mail", "item_blink", "item_black_king_bar", "item_assault", "item_ultimate_scepter"},
        qop = {"item_power_treads", "item_yasha_and_kaya", "item_ultimate_scepter", "item_black_king_bar", "item_shivas_guard", "item_octarine_core"},
    },
    heroes = {
        {id = "arc", name = "npc_dota_hero_arc_warden"},
        {id = "willow", name = "npc_dota_hero_dark_willow"},
        {id = "lina", name = "npc_dota_hero_lina"},
        {id = "shaker", name = "npc_dota_hero_earthshaker"},
        {id = "legion", name = "npc_dota_hero_legion_commander"},
        {id = "qop", name = "npc_dota_hero_queenofpain"},
    },
}
