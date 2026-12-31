return function(selected)
local server = dofile("bots/meepo_test_server")
local heroes, _, enemy_team = server.session()
if not heroes then return end
local config = dofile("bots/meepo_test_config")
local kits = {}
for _, entry in ipairs(config.heroes) do
    if not selected or selected == entry.id then kits[entry.name] = config.loadouts[entry.id] end
end

local function equip(hero, kit)
    local wanted, owned = {}, {}
    for _, name in ipairs(kit) do
        wanted[name] = true
    end
    for slot = 0, 8 do
        local item = hero:GetItemInSlot(slot)
        if item then
            local name = item:GetAbilityName()
            if wanted[name] and not owned[name] then
                owned[name] = slot
            else
                hero:RemoveItem(item)
            end
        end
    end
    for _, slot in pairs(owned) do
        if slot >= 6 then
            for empty = 0, 5 do
                if not hero:GetItemInSlot(empty) then
                    hero:SwapItems(slot, empty)
                    break
                end
            end
        end
    end
    for _, name in ipairs(kit) do
        if not owned[name] then hero:AddItemByName(name) end
    end
    local count = 0
    for slot = 0, 5 do
        local item = hero:GetItemInSlot(slot)
        if item and wanted[item:GetAbilityName()] then count = count + 1 end
    end
    print("[MeepoBotTests] equipment " .. hero:GetUnitName() .. ": " .. count .. "/" .. #kit)
end

for _, hero in ipairs(heroes) do
    if server.is_bot(hero) and hero:GetTeamNumber() == enemy_team and not hero:HasModifier("modifier_arc_warden_tempest_double") then
        local kit = kits[hero:GetUnitName()]
        if kit then equip(hero, kit) end
    end
end

end
