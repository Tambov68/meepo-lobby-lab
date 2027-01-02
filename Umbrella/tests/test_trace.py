"""Regression tests for the actual LobbyTests.lua callbacks, using an in-memory Umbrella API."""
import csv
import re
import sys
import unittest
from pathlib import Path
from lupa.lua54 import LuaRuntime, LuaError

source = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "LobbyTests.lua").read_text(encoding="utf-8-sig")

STUB = r"""
package.preload["protobuf"]=function() return {} end
package.preload["assets.JSON"]=function() return {} end
local function no() return false end
local function yes() return true end
local function noop() end
local function same(t) return t end
Enum={GroupSide={Left=0,Right=1},UnitTypeFlags={TYPE_STRUCTURE=16},ModifierState={},
      UnitOrder={DOTA_UNIT_ORDER_MOVE_TO_POSITION=1,DOTA_UNIT_ORDER_CAST_POSITION=5,
                 DOTA_UNIT_ORDER_CAST_TARGET=6,DOTA_UNIT_ORDER_STOP=21},
      PlayerOrderIssuer={DOTA_ORDER_ISSUER_SELECTED_UNITS=0,DOTA_ORDER_ISSUER_CURRENT_UNIT_ONLY=1,
        DOTA_ORDER_ISSUER_HERO_ONLY=2,DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY=3}}
widgets={}
local methods={}
local function widget(key,value,parent)
    local path=parent and (parent.path.."/"..key) or key
    if saved and saved[path]~=nil then value=saved[path] end
    local w=setmetatable({key=key,value=value,path=path},{__index=methods})
    widgets[key]=w
    return w
end
function methods:Get() return self.value end
function methods:Set(v) self.value=v if self.cb then self.cb(self) end end
function methods:SetCallback(cb,initialize) self.cb=cb if initialize then cb(self) end end
function methods:Create(k) return widget(k,nil,self) end
function methods:Switch(k,v) return widget(k,v,self) end
function methods:Combo(k,items,v) return widget(k,v,self) end
function methods:Slider(k,low,high,v) return widget(k,v,self) end
function methods:Button(k,cb) local w=widget(k) w.click=cb return w end
methods.Type=same
function methods:Name(value) if value then self.text=value end return self.key end
methods.Input=methods.Switch
methods.Label=methods.Create
methods.Gear=methods.Create
methods.Icon=same
methods.ToolTip=same
function methods:Disabled(value) if value~=nil then self.disabled=value end return self.disabled==true end
methods.Visible=same
methods.ForceLocalization=noop
Menu={Create=function(a,b,c) return widget(c) end,Find=function(a,b,c)
    if a=="General" and c=="Safeguard" then return native end
end}
now=10
hero,clone,other={id=11},{id=12},{id=13}
player={}
selected={hero,clone}
GameRules={GetGameTime=function()return now end,GetMatchID=function()return 100 end}
Engine={IsInGame=yes}
Heroes={GetLocal=function() return hero end,GetAll=function() return {hero,clone,other} end}
Players={GetLocal=function()return player end}
Player={GetSelectedUnits=function(p)assert(p==player)return selected end}
Hero={GetPlayerID=function(u)return u==other and 2 or 1 end}
Entity={IsEntity=function(u)return type(u)=="table" and u.id~=nil and not u.removed end,
    IsNPC=function(u)return not u.ability end, IsAbility=function(u)return u.ability~=nil end,
    IsAlive=function(u)return not u.dead end,IsHero=yes,
    GetIndex=function(u)return u.id end,GetHealth=function(u)return u.dead and 0 or 2300 end,
    GetMaxHealth=function(u)return 3000 end,GetAbsOrigin=function(u)return {x=22,y=47,z=0} end}
NPCs={GetAll=function()return {}end}
NPC={IsIllusion=no,IsMeepoClone=function(u)return u~=hero end,
    GetUnitName=function()return "npc_dota_hero_meepo" end,
    GetMana=function()return 500 end,HasState=no,HasModifier=no,
    GetItemByIndex=noop,GetAbilityByIndex=noop}
Ability={GetName=function(a)return a.ability end,GetOwner=function(a)return a.owner end}
log={}
function Logger(name)
    return {info=function(_,line) log[#log+1]=line end}
end
function order(u,x,y,issuer,a,p)
    return script.OnPrepareUnitOrders({order=a and 5 or 1, npc=u, queue=false, position={x=x,y=y,z=0},
        player=p or player, identifier="trace_test", ability=a, orderIssuer=issuer or 3})
end
function count(fragment)
    local n=0
    for _,line in ipairs(log) do if line:find(fragment,1,true) then n=n+1 end end
    return n
end
"""

class TraceTests(unittest.TestCase):
    def setUp(self):
        self.L = LuaRuntime()
        self.L.execute(STUB)
        self.L.globals().script = self.L.execute(source)

    def start(self):
        self.L.execute("widgets.lt_trace:Set(true);script.OnScriptsLoaded();script.OnUpdate();log={}")

    def test_no_protected_calls(self):
        self.assertEqual(re.findall(r"\b(?:x?pcall|MT\.call)\s*\(",source), [])

    def test_tab_names_and_settings_after_reload(self):
        state = {
            "Meepo Tests/lt_lab_play/lt_enable": False,
            "Meepo Tests/lt_lab_play/lt_waves": False,
            "Meepo Tests/lt_lab_play/lt_enable/lt_settings/lt_trace": True,
            "Meepo Tests/lt_lab_play/lt_enable/lt_settings/lt_custom": True,
            "Meepo Tests/lt_lab_play/lt_enable/lt_settings/lt_build": "7100",
            "Meepo Tests/lt_lab_play/lt_lab_choice": 4,
            "Meepo Tests/lt_lab_kit/lt_lab_recipient": 5,
            "Dodger Lab/dl_setup/dl_mode": 2,
            "Dodger Lab/dl_setup/dl_spell": 1,
        }
        runtime = LuaRuntime()
        runtime.execute(STUB)
        runtime.globals().saved = runtime.table_from({"Lobby Tests/"+k:v for k,v in state.items()})
        runtime.execute(source)
        widgets = runtime.globals().widgets
        self.assertIsNone(widgets["lt_lab_page"])
        for path, value in state.items():
            w = widgets[path.split("/")[-1]]
            self.assertEqual(w.path, "Lobby Tests/"+path)
            self.assertEqual(w.value, value)

    def test_incompatible_saved_recipient(self):
        runtime = LuaRuntime()
        runtime.execute(STUB)
        runtime.globals().saved=runtime.table_from({"Lobby Tests/Meepo Tests/lt_lab_kit/lt_lab_recipient":6})
        runtime.execute(source)
        self.assertEqual(runtime.globals().widgets.lt_lab_recipient.value,0)

    def test_quick_disable_aborts_level_and_item_queue(self):
        for level in (1,30):
            L=LuaRuntime()
            L.execute(STUB)
            L.globals().input_level=level
            L.execute(source.rsplit("return script",1)[0]+"""
                local commands={}
                Engine.ExecuteCommand=function(cmd)commands[#commands+1]=cmd end
                Engine.GetLevelNameShort=function()return 'dota' end
                Engine.IsInLobby=function()return true end
                ConVar={Find=function()return true end,GetBool=function()return true end}
                GameRules.GetLobbyID=function()return 400 end
                GameRules.GetGameMode=function()return 11 end
                host_status=function()return {local_host=true,members=1,lab=true,arc=false} end
                Entity.GetTeamNum=function()return 2 end
                GameRules.IsPaused=function()return false end
                Hero.GetAbilityPoints=function() return 0 end
                NPC.HasScepter=function()return false end
                NPC.HasShard=function()return false end
                NPC.GetItem=function()end
                NPC.GetCurrentLevel=function()return input_level end
                Render={CenteredNotification=function()end}
                start_kit(30,late)
                ui.enable:Set(false);ui.enable:Set(true)
                script.OnUpdate()
                assert(job==nil and result=="lt_aborted" and #commands==0)
                start_kit(30,late);script.OnUpdate()
                assert(job and #commands==1)
                ui.enable:Set(false);ui.enable:Set(true);now=15;script.OnUpdate()
                assert(job==nil and #commands==1)
            """)

    def test_real_callback_errors_visible(self):
        self.start()
        self.L.execute('Entity.GetHealth=function()error("test failure")end')
        for i in range(5):
            with self.assertRaisesRegex(LuaError,"test failure"):
                self.L.execute(f"now={12+i}; script.OnUpdate()")

    def test_trace_off(self):
        self.L.execute("assert(widgets.lt_trace:Get()==false);script.OnScriptsLoaded();script.OnUpdate();order(hero,3,7);assert(#log==0)")

    def test_lab_and_selected_units_with_trace_off(self):
        self.L.execute("""
            db={}
            local function on() return true end
            local function off() return false end
            local function value(n) return function() return n end end
            local settings={}
            for _,k in ipairs({"Enable","mc_enable","mc_dodger"}) do
                settings[k]={v=true,Get=function(self)return self.v end,Set=function(self,v) self.v=v end}
            end
            Menu.Find=function(a,b,c,d,e,key) return settings[key] end
            Engine.GetLevelNameShort=value("hero_demo_main")
            GameRules.IsPaused=off
            Player.GetPlayerID=value(1)
            Player.PrepareUnitOrders=function() end
            Entity.GetTeamNum=function(u) return u==other and 3 or 2 end
            Entity.IsDormant=off
            NPC.GetUnitName=function(u) return u==other and "npc_dota_hero_bex" or "npc_dota_hero_meepo" end
            NPC.IsControllableByPlayer=on
            NPC.GetHullRadius=value(24)
            local spell={id=23,ability="bex_cosmic_horrors"}
            NPC.GetAbility=function(u) if u==other then return spell end end
            NPC.GetItem=value(nil)
            Enum.TargetTeam={DOTA_UNIT_TARGET_TEAM_FRIENDLY=1}
            Enum.AbilityBehavior={DOTA_ABILITY_BEHAVIOR_UNIT_TARGET=1}
            Ability.GetLevel=value(1)
            Ability.GetTargetTeam=value(2)
            Ability.GetCastRange=value(900)
            Ability.GetBehavior=value(0)
            Ability.GetLevelSpecialValueFor=function(a,key) return key=="impact_radius" and 275 or 0 end
            Ability.IsCastable=on
            Ability.IsInAbilityPhase=off
            Ability.GetCooldown=value(5)
            script.OnScriptsLoaded()
            widgets.dl_main:Set(true)
            widgets.dl_start.click()
            now=11;script.OnUpdate()
            selected={hero,hero,clone}
            assert(order(nil,55,33,0))
            assert(order(hero,55,33,0,{id=52,owner=clone,ability="meepo_poof"}))
            now=11.2;script.OnUpdate()
            now=14;script.OnUpdate()
            assert(#log==0 and not db.lobby_dodger_restore)
            widgets.dl_csv.click()
        """)
        rows = list(csv.DictReader(self.L.globals().log.values()))
        self.assertEqual([(r["unit"], r["orders"]) for r in rows], [("11", "1")])

    def test_changed_destinations(self):
        self.start()
        self.L.execute("""
            assert(order(hero,10,70));now=10.16;assert(order(hero,700,30))
            now=10.18;order(hero,700,30)
            assert(count(" order ")==2 and count("point=700,30")==1)
            now=10.58;order(hero,700,30);assert(count(" order ")==3)
            script.OnEntityKilled({target=hero})
            hero.dead=true
            now=11;script.OnUpdate()
            local history=""
            for _,line in ipairs(log) do if line:find("history") then history=history..line end end
            assert(history:find("point=10,70",1,true) and history:find("point=700,30",1,true))
            assert(count("umbrella_dodge=unknown")==1)
        """)

    def test_recipient_filter(self):
        self.start()
        self.L.execute("""
            selected={hero,clone,clone,other}
            order(nil,7,9,0)
            assert(count("main#11 order")==1 and count("clone#12 order")==1 and count("#13 order")==0)
            order(clone,1,1,2)
            assert(count("main#11 order")==2 and count("clone#12 order")==1)
            order(clone,55,55,3,nil,{})
            order(other,15,20,3)
            assert(count(" order ")==3)
            order(clone,56,56,1)
            assert(count("clone#12 order")==2)
            selected={}
            order(hero,57,57,0)
            assert(count("main#11 order")==3)
        """)

    def test_cast_owner(self):
        self.start()
        self.L.execute("""
            local a={id=41,owner=clone,ability="meepo_poof"}
            order(hero,10,20,0,a); order(hero,10,20,0,a)
            assert(count("clone#12 order")==2 and count("main#11 order")==0)
        """)

    def test_incomplete_cast_does_not_spread(self):
        self.start()
        self.L.execute("""
            order(clone,10,20,0,{id=52,ability="meepo_poof"})
            order(clone,11,21,0,{id=45,removed=true,ability="meepo_poof"})
            script.OnPrepareUnitOrders({order=5,npc=clone,player=player,orderIssuer=0})
            assert(count("main#11 order")==0 and count("clone#12 order")==3)
        """)

    def test_eight_second_window_and_expired_anchor(self):
        self.L.execute('OpenAIFiveMeepoTelemetry={at=10,hero=11,match="100",anchor="12",settings="active"}')
        self.start()
        self.L.execute("""
            order(clone,10,11)
            now=11;order(clone,20,21)
            now=18.97;order(clone,30,31)
            log={};now=19;script.OnEntityKilled({target=clone});script.OnGameEnd()
            assert(count("anchor=unknown")==1)
            assert(count("point=10,11")==0 and count("point=20,21")==1 and count("point=30,31")==2)
        """)

    def test_unrounded_position_and_queue(self):
        self.start()
        self.L.execute("""
            local d={order=1,npc=clone,player=player,orderIssuer=3,position={x=5,y=6,z=0},queue=false}
            local function issue() assert(script.OnPrepareUnitOrders(d)) end
            issue(); issue(); d.position.x=5.1;issue();d.position.z=70;issue();d.queue=true;issue()
            assert(count("clone#12 order")==4)
        """)

    def test_snapshot_and_end(self):
        self.L.execute("""
            native={Get=function() return false end}
            OpenAIFiveMeepoTelemetry={at=10,hero=11,match="100",anchor="12",settings="active"}
        """)
        self.start()
        self.L.execute("""
            script.OnEntityHurt({source=other,target=clone,damage=166})
            script.OnEntityKilled({target=clone,source=other})
            script.OnGameEnd()
            assert(count("anchor=12 active umbrella_dodge=false")==1)
            assert(count("clone#12 sample=")==1 and count("main#11 sample=")==1)
            assert(count("dmg=166")>=1)
            assert(count("end reason=game_end")==1)
            script.OnGameEnd();assert(count("end reason=game_end")==1)
        """)

    def test_safeguard_snapshot_precedes_delayed_dump(self):
        for initial, changed in (("true","false"), ("false","true"), ("nil","true")):
            with self.subTest(initial=initial):
                self.setUp()
                self.L.execute('function sg(v) native=nil if v~=nil then native={Get=function()return v end} end end')
                self.L.execute("sg("+initial+")")
                self.start()
                self.L.execute("""
                    now=10.05;clone.dead=true;hero.dead=true
                    script.OnEntityKilled({target=clone})
                    sg("""+changed+""")
                    now=10.4;script.OnUpdate()
                """)
                expected="unknown" if initial=="nil" else initial
                self.assertEqual(self.L.globals().count("umbrella_dodge="+expected),1)

    def test_safeguard_snapshot_on_polled_death(self):
        self.L.execute("native={Get=function() return true end}")
        self.start()
        self.L.execute("""
            now=10.1;clone.dead=true;hero.dead=true;script.OnUpdate()
            native=nil
            script.OnGameEnd()
            assert(count("umbrella_dodge=true")==1)
        """)

    def test_death_window_keeps_boundary_after_later_events(self):
        self.start()
        self.L.execute("""
            Modifier={GetName=function()return "modifier_stunned" end,GetCaster=function()return other end}
            now=10.01;order(clone,100,100)
            now=10.125;order(clone,200,200);order(hero,201,201)
            now=18;order(clone,210,210);order(hero,211,211)
            now=18.125;clone.dead=true;hero.dead=true
            script.OnEntityKilled({target=clone})
            script.OnEntityHurt({source=other,target=clone,damage=166})
            now=18.325;script.OnModifierDestroy(clone,{})
            order(hero,300,300)
            log={};now=18.5;script.OnUpdate()
            assert(count("point=200,200")==1 and count("point=201,201")==1)
            assert(count("point=100,100")==0 and count("point=300,300")==0)
            assert(count("dmg=166")==1)
        """)

    def test_wrapped_history_survives_post_death_burst(self):
        self.start()
        self.L.execute("""
            now=11
            for i=1,550 do order(clone,i,42) end
            clone.dead=true;hero.dead=true
            script.OnEntityKilled({target=clone})
            now=11.2
            for i=1,520 do order(clone,i,99) end
            log={};now=11.4;script.OnUpdate()
            assert(count("history_truncated")==1)
            for i,line in ipairs(log) do if not line:find(" history ",1,true) then log[i]="" end end
            assert(count("point=39,42,")==1 and count("point=550,42,")==1)
            assert(count("point=38,42,")==0 and count("point=520,99,")==0)
        """)

    def test_stale_optional_data(self):
        self.L.execute('OpenAIFiveMeepoTelemetry={hero=11,match="100"}')
        self.start()
        self.L.execute("""
            now=10.4;OpenAIFiveMeepoTelemetry.at=now;script.OnUpdate()
            script.OnEntityKilled({target=hero})
            script.OnGameEnd()
            assert(count("anchor=unknown")==1)
            assert(count("error ")==0)
        """)

if __name__=="__main__":
    unittest.main(argv=[sys.argv[0]],verbosity=2)
