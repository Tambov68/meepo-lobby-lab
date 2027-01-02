"""Use the production menu and update callbacks with a local practice lobby and inventory."""
import sys
import unittest
from lupa.lua54 import LuaRuntime
from test_trace import STUB, source
from test_cancel import HOST


KIT = r"""
local commands,slots={},{}
local level,team,match,lobby=30,2,91,401
local blessing,shard=false,false
Engine.GetLevelNameShort=function()return 'dota' end
Engine.IsInGame=yes
Engine.ExecuteCommand=function(cmd)commands[#commands+1]=cmd end
Player.PrepareUnitOrders=function()commands[#commands+1]="train" end
ConVar={Find=yes,GetBool=yes}
GameRules.GetGameMode=function()return 11 end
GameRules.GetLobbyID=function()return lobby end
GameRules.GetMatchID=function()return match end
GameRules.IsPaused=no
Entity.GetTeamNum=function()return team end
Hero.GetAbilityPoints=function()return 0 end
NPC.GetCurrentLevel=function()return level end
NPC.GetItemByIndex=function(h,i) assert(h==hero);return slots[i] end
NPC.GetItem=function(h,name,real)
    assert(h==hero)
    for i=0,16 do
        local item=slots[i]
        if item and item.ability==name and (real==false or i<6 or i==16) then return item end
    end
end
NPC.HasScepter=function()return blessing or NPC.GetItem(hero,"item_ultimate_scepter",true)~=nil end
NPC.HasShard=function()return shard or NPC.GetItem(hero,"item_aghanims_shard",true)~=nil end
local function put(slot,name) slots[slot]={id=100+slot,ability="item_"..name} end
local function tick(dt) now=now+(dt or 0.3);script.OnUpdate() end
local function prepare(items)
    if items then late=items end
    widgets.lt_personal.click()
    assert(job, notice)
end
"""


class KitTests(unittest.TestCase):
    def run_case(self, case):
        return LuaRuntime().execute(STUB+HOST+source.rsplit("return script",1)[0]+KIT+case)

    def test_second_player_before_any_order(self):
        for action in ('level=1', 'level=30', '''
            Hero.GetAbilityPoints=function()return 1 end
            NPC.GetAbility=function()return {ability="meepo_poof"} end
            Ability.GetLevel=function()return 0 end
            Ability.GetMaxLevel=function()return 4 end
            Ability.CanBeUpgraded=yes
            Vector=function()return {} end
        '''):
            with self.subTest(action=action):
                self.run_case(action+"""
                    prepare();lobby_model.all_members[2]={id="502"};tick()
                    assert(not job and #commands==0 and result~="lt_equipped")
                """)

    def test_second_player_after_first_item(self):
        self.run_case("""
            prepare();tick();assert(commands[1]=='dota_create_item item_ultimate_scepter_2')
            blessing=true;lobby_model.all_members[2]={id="502"};tick(1)
            lobby_model.all_members[2]=nil;tick(1)
            assert(not job and #commands==1)
        """)

    def test_session_change_invalidates_queue(self):
        for change in ('match=92','lobby=402','Engine.IsInLobby=no','lobby_model.game_name="other"',
                       'team=3','classes.LANLobby=false','GameRules.GetGameMode=function()return 23 end'):
            with self.subTest(change=change):
                self.run_case('prepare();'+change+';tick();assert(not job and #commands==0)')

    def test_five_and_arc_level_up(self):
        for setup in ('','team=3;lobby_model.game_name="Meepo Arc Warden Mid";widgets.lt_lab_choice:Set(6)'):
            self.run_case(setup+"""
                level=20;prepare({"power_treads"});tick()
                assert(commands[1]=="dota_hero_level 10")
                level=30;tick(1.6);assert(commands[2]=="dota_create_item item_power_treads")
                put(1,"power_treads");tick()
                assert(result=="lt_equipped" and not job and #commands==2)
            """)

    def test_inactive_item_never_duplicated(self):
        for slot in (6,7,8,9,14,16):
            with self.subTest(slot=slot):
                self.run_case(f'put({slot},"power_treads")'+"""
                    prepare({"power_treads"});tick();tick(2)
                    assert(not job and #commands==0 and result=="lt_kit_inactive")
                    assert(progress_view.extra:find("power_treads"))
                """)

    def test_full_active_slots_with_empty_backpack(self):
        self.run_case("""
            for i=0,5 do put(i,"other"..i) end
            prepare({"skadi"});tick()
            assert(result=="lt_full" and not job and #commands==0)
        """)

    def test_active_duplicate_precedes_backpack(self):
        self.run_case("""
            put(5,"skadi");put(6,"skadi")
            prepare({"skadi"});tick()
            assert(result=="lt_equipped" and not job and #commands==0)
        """)

    def test_recheck_on_finish(self):
        self.run_case("""
            put(1,"power_treads");prepare({"power_treads","butterfly"});tick()
            assert(commands[1]=="dota_create_item item_butterfly")
            slots[1]=nil;put(7,"power_treads");put(3,"butterfly");tick()
            assert(#commands==1 and not job and result=="lt_kit_inactive")
        """)

    def test_delivery_to_backpack_then_manual_move(self):
        self.run_case("""
            prepare({"skadi"});tick();put(6,"skadi");tick();tick(2)
            assert(#commands==1 and not job and result=="lt_kit_inactive")
            slots[6]=nil;put(2,"skadi");prepare({"skadi"});tick()
            assert(result=="lt_equipped" and #commands==1)
        """)

    def test_consumed_upgrades(self):
        self.run_case("""
            blessing=true;shard=true
            prepare({"ultimate_scepter_2","aghanims_shard"});tick()
            assert(not job and #commands==0 and result=="lt_equipped")
        """)

    def test_recipe_for_equipped_scepter(self):
        self.run_case("""
            put(2,"ultimate_scepter");prepare({"ultimate_scepter_2"});tick()
            assert(commands[1]=="dota_create_item item_recipe_ultimate_scepter_2")
            slots[2]=nil;blessing=true;tick()
            assert(result=="lt_equipped" and #commands==1)
        """)

    def test_unconsumed_upgrade_outside_inventory(self):
        for item in ("ultimate_scepter","ultimate_scepter_2","recipe_ultimate_scepter_2","aghanims_shard"):
            with self.subTest(item=item):
                target="aghanims_shard" if item=="aghanims_shard" else "ultimate_scepter_2"
                self.run_case(f'put(6,"{item}");prepare({{"{target}"}});tick();tick(2);'
                              'assert(not job and #commands==0 and result=="lt_kit_inactive")')

    def test_failed_delivery_no_repeat(self):
        self.run_case("""
            prepare({"skadi"});tick();tick(2);tick()
            assert(#commands==1 and not job and result=="lt_kit_missing")
        """)


if __name__=="__main__":
    unittest.main(argv=[sys.argv[0]])
