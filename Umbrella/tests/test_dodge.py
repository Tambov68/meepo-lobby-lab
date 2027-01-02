"""Replay Dodger Lab casts and inspect UI totals and the emitted CSV in Lua 5.4."""
import csv
import sys
import unittest
from pathlib import Path

from lupa.lua54 import LuaRuntime

src = Path(sys.argv[1]).read_text(encoding="utf-8-sig")
LuaRuntime().compile(src)
lab = src[src.index("local DL ="):src.index('local tab = UI.Create("Scripts", "Scripts", "Lobby Tests")')].rstrip()
lab = lab[:lab.rindex("\ndo")]

STUB = r"""
local script,db,Menu,ui,Engine,NPC,Hero,Heroes,Player,Players,GameRules,Entity,Ability,Modifier={},{},{},{},{},{},{},{},{},{},{},{},{},{}
local function yes()return true end
local function no()return false end
local function L(k)return k end
local function switch(v)return {Get=function()return v end,Set=function(_,x)v=x end}end
local n,o,d=switch(true),switch(true),switch(true)
Menu.Find=function(a,b,c,e,g,k)
 if k=='mc_enable' then return o elseif k=='mc_dodger' then return d elseif k=='Enable' then return n end
end
local tab={}
buttons={}
tab.Create=function()return tab end
tab.Combo,tab.Slider,tab.Switch=function()end,function()end,function()end
tab.Label=function()return {Name=function(self,value) self.text=value end} end
tab.Button=function(_,name,cb) buttons[name]=cb return {ToolTip=function()end} end
lines={}
function Logger(k) assert(k=="DodgerLab") return {info=function(_,s) lines[#lines+1]=s end} end
Log={Write=function()error("export went to console")end}
ui.enable=switch(true)
local available=yes
local main={id=11,name='npc_dota_hero_meepo',team=2,x=190,hp=100}
local h={id=21,name='npc_dota_hero_bex',team=3,x=0,hp=100}
local clone={id=12,name=main.name,team=2,x=200,hp=100}
local far={id=13,name=main.name,team=2,x=1750,hp=100}
local spell={cd=0}
local dig={name="meepo_petrify",owner=main,cd=0}
Heroes.GetLocal=function()return main end
Heroes.GetAll=function()return {main,h,clone,far} end
Players.GetLocal=yes
Player.GetPlayerID=function()return 0 end
Hero.GetPlayerID=function(u)return u.team-2 end
NPC.GetUnitName=function(u)return u.name end
NPC.IsIllusion=function(u)return u.illusion or false end
NPC.IsMeepoClone=function(u)return u==clone or u==far end
NPC.GetHullRadius=function()return 24 end
NPC.GetItem=function()end
NPC.GetMana=function()return 100 end
NPC.GetAbility=function(u,name)
 if u==h then return spell elseif u==main and name==dig.name then return dig end
end
Entity.GetIndex=function(u)return u.id end
Entity.GetAbsOrigin=function(u)return {x=u.x,y=0} end
Entity.GetHealth=function(u)return u.hp end
Entity.GetMaxHealth=function()return 100 end
Entity.GetTeamNum=function(u)return u.team end
Entity.IsAlive,Entity.IsEntity,Entity.IsDormant=yes,yes,no
Entity.IsAbility=function(a)return a==dig or a==spell end
NPC.IsControllableByPlayer=yes
GameRules.GetGameTime=function()return t end
GameRules.IsPaused=no
Engine.GetLevelNameShort=function()return 'hero_demo_frostivus' end
Enum={GroupSide={},TargetTeam={DOTA_UNIT_TARGET_TEAM_FRIENDLY=1},
 AbilityBehavior={DOTA_ABILITY_BEHAVIOR_UNIT_TARGET=1},UnitOrder={DOTA_UNIT_ORDER_CAST_POSITION=1,DOTA_UNIT_ORDER_CAST_TARGET=2,DOTA_UNIT_ORDER_CAST_NO_TARGET=3},
 PlayerOrderIssuer={DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY=1}}
Vector=function(x,y,z)return {x=x,y=y,z=z} end
Ability.GetLevel=function()return 1 end
Ability.GetTargetTeam=function()return idx==2 and 1 or 2 end
Ability.GetBehavior=function()return idx==2 and 1 or 0 end
Ability.GetCastRange=function()return 900 end
Ability.IsCastable=function(a)return a.cd==0 and not a.phase end
Ability.GetName=function(a)return a.name end
Ability.GetOwner=function(a)return a.owner end
Ability.GetLevelSpecialValueFor=function(a,k)return ({impact_radius=275,projectile_travel_time=.75,tentacle_range=425,damage_radius=250,transform_duration=.5,duration=idx==2 and 3 or 12})[k] end
Ability.GetCooldown=function(a)return a.cd end
Ability.SecondsSinceLastUse=function(a)return a.used and t-a.used or -1 end
Ability.GetCastPoint=function()return 0.1 end
Ability.IsInAbilityPhase=function(a)return a.phase end
Player.PrepareUnitOrders=function() end
Modifier.GetName=function(m)return m.name end
Modifier.GetAbility=function(m)return m.a end
Modifier.GetCaster=function(m)return m.c end
"""

HARNESS = r"""
DL.menu(tab)
function run(i,only,action)
 idx=i main.x=190 clone.x=200 far.x=1750 h.x=0 spell.cd=0 t=0 spell.phase=false
 dig.cd=(action=="existing_cd" or action=="ready_again") and 5 or 0
 dig.phase=false
 DL.start(1,i,1,only,false)
 t=1 DL.tick()
 local job=assert(DL.job)
 local watch=assert(job.watch[main])
 spell.cd=10
 if action=="order_only" or action=="abort" then
    t=1.03
    assert(script.OnPrepareUnitOrders({order=Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET,ability=dig,npc=main}))
 end
 if action=="abort" or action=="phase_only" or action=="cooldown" then dig.phase=true end
 t=1.1 DL.tick()
 local data={target=main,source=h,ability=spell,damage=20}
 if action=="hit" then script.OnEntityHurt(data) end
 if action=="foreign" then data.ability={} script.OnEntityHurt(data) end
 if action=="modifier" then script.OnModifierCreate(main,{name="modifier_bex_test",a=spell,c=h}) end
 if action=="dig" then script.OnModifierCreate(main,{name="modifier_meepo_petrify"}) end
 if action=="own_mod" then script.OnModifierCreate(main,{name="modifier_meepo_petrify",c=main,a=dig}) end
 if action=="near_mod" then script.OnModifierCreate(main,{name="modifier_meepo_petrify_delay",c=main,a=dig}) end
 if action=="wrong_caster" then script.OnModifierCreate(main,{name="modifier_meepo_petrify",c=clone,a=dig}) end
 if action=="wrong_ability" then script.OnModifierCreate(main,{name="modifier_meepo_petrify",c=main,a=spell}) end
 dig.phase=false
 if action=="cooldown" then dig.cd=15 end
 if action=="ready_again" then dig.cd=0 end
 for k=1,7 do
   if action=="ready_again" and k==2 then dig.cd=15 end
   if action=="ready_again" and k==1 then
      main.x=190
   elseif action=="late" then
      if k==1 then h.x=-400 else main.x=main.x+65 end
   elseif action=="back" then main.x=main.x+(k<5 and 75 or -75)
   elseif action=="caster" then h.x=h.x-70
   elseif action=="jump" then main.x=700
   elseif action~="idle" then main.x=main.x+65 end
   t=1.1+k*.1 DL.tick()
 end
 t=1.9 DL.tick()
 t=15 DL.tick()
 assert(not DL.job)
 assert(n:Get() and o:Get() and d:Get() and not db.lobby_dodger_restore)
 local key=job.spell..(only and "/main" or "/all").."/current"
 return watch.row,(DL.stats[1].buckets or {})[key],job.watch,DL.rows
end
function cancel()
 idx=1 t=0 DL.start(1,1,1,true,false)
 t=1 DL.tick()
 t=1.05 spell.phase=true DL.tick()
 t=1.25 spell.phase=false DL.tick()
 t=3.1 DL.tick()
 assert(not DL.job and #DL.rows==0)
end
"""

SAFETY = r"""
idx=1
t=0
local cosmic={priority={"item_blink"}}
local grasp={priority={"meepo_petrify"}}
local settings={bex_cosmic_horrors=cosmic,bex_eldritch_grasp=grasp}
db.dodger={custom_settings=settings,global_priority={"item_blink"}}
local find=Menu.Find
local missing
Menu.Find=function(a,b,c,e,g,k)
    if not missing or k~=missing then return find(a,b,c,e,g,k) end
end
"""

class DodgeSafetyTests(unittest.TestCase):
    def run_demo(self, changes):
        return LuaRuntime().execute(STUB+lab+HARNESS+SAFETY+changes)

    def test_partial_restore_on_missing_switch(self):
        for key in ("Enable","mc_enable","mc_dodger"):
            with self.subTest(key=key):
                self.run_demo(f'missing_next="{key}"'+"""
                    n:Set(false)
                    DL.start(1,1,1,false,true)
                    assert(DL.job and n:Get() and not o:Get() and not d:Get() and cosmic.priority[1]=="by_move")
                    missing=missing_next
                    t=1 DL.tick()
                    assert(not DL.job and db.lobby_dodger_restore)
                    assert(DL.state=="dl_restore_pending")
                    assert(n:Get()==(missing=="Enable") and o:Get()==(missing~="mc_enable") and d:Get()==(missing~="mc_dodger"))
                    assert(cosmic.priority[1]=="item_blink" and grasp.priority[1]=="meepo_petrify")
                    missing=nil
                    buttons.dl_stop()
                    assert(not n:Get() and o:Get() and d:Get() and not db.lobby_dodger_restore)
                """)

    def test_retry_after_missing_priority(self):
        self.run_demo("""
            DL.start(1,1,1,false,true)
            assert(DL.job and cosmic.priority[1]=="by_move")
            settings.bex_cosmic_horrors=nil
            buttons.dl_stop()
            local old=assert(db.lobby_dodger_restore)
            assert(old.priorities.bex_cosmic_horrors and not old.priorities.bex_eldritch_grasp)
            assert(n:Get() and o:Get() and d:Get() and grasp.priority[1]=="meepo_petrify")
            DL.start(1,1,1,false,false)
            assert(not DL.job and db.lobby_dodger_restore)
            assert(DL.state=="dl_restore_pending")
            settings.bex_cosmic_horrors=cosmic
            DL.start(1,1,1,false,false)
            assert(DL.job and table.concat(cosmic.priority,",")=="item_blink")
            buttons.dl_stop()
            assert(not db.lobby_dodger_restore)
        """)

    def test_retry_preserves_manual_changes(self):
        self.run_demo("""
            n:Set(false)
            DL.start(1,1,1,false,true)
            assert(DL.job and n:Get() and not o:Get() and not d:Get())
            cosmic.priority={"meepo_petrify","by_move"}
            settings.bex_eldritch_grasp=nil
            buttons.dl_stop()
            assert(not n:Get() and o:Get() and d:Get() and db.lobby_dodger_restore)
            assert(table.concat(cosmic.priority,",")=="meepo_petrify,by_move")
            n:Set(true)
            o:Set(false)
            cosmic.priority={"by_move","item_blink","meepo_petrify"}
            grasp.priority={"by_move"}
            settings.bex_eldritch_grasp=grasp
            buttons.dl_stop()
            assert(not db.lobby_dodger_restore and n:Get() and not o:Get() and d:Get())
            assert(table.concat(cosmic.priority,",")=="by_move,item_blink,meepo_petrify")
            assert(table.concat(grasp.priority,",")=="by_move")
        """)

    def test_unchanged_unavailable_settings_do_not_block(self):
        self.run_demo("""
            cosmic.priority={"by_move","item_blink","meepo_petrify"}
            DL.start(1,1,1,false,true)
            assert(DL.job)
            settings.bex_cosmic_horrors=nil
            missing="Enable"
            buttons.dl_stop()
            assert(n:Get() and o:Get() and d:Get() and not db.lobby_dodger_restore)
        """)

    def test_illusions_not_targeted_or_counted(self):
        result = self.run_demo("""
            local fake={name=main.name,id=14,team=2,hp=100,x=40,illusion=true}
            local foreign={name="npc_dota_hero_lina",id=15,team=3,hp=100,x=60,illusion=true}
            local copy={name=h.name,id=16,team=3,hp=100,x=0,illusion=true}
            Heroes.GetAll=function()return {main,copy,h,clone,far,fake,foreign} end
            DL.start(1,1,1,false,false)
            t=1 DL.tick()
            local job=assert(DL.job)
            local target=job.point.x
            spell.cd=10
            t=1.1 DL.tick()
            t=1.9 DL.tick()
            t=4 DL.tick()
            local stat=DL.stats[1].buckets["bex_cosmic_horrors/all/current"]
            return target,#DL.rows,stat.n
        """)
        self.assertEqual(result,(190,3,2))

    def test_foreign_real_hero_and_extra_meepo_block_demo(self):
        self.run_demo("""
            local stranger={name=main.name,id=14,team=2,hp=100,x=40}
            Heroes.GetAll=function()return {main,h,clone,far,stranger} end
            for _,name in ipairs({main.name,h.name,"npc_dota_hero_lina"}) do
                stranger.name=name
                stranger.team=name==main.name and 2 or 3
                DL.start(1,1,1,false,false)
                assert(not DL.job and not db.lobby_dodger_restore)
            end
        """)

class BlinkTests(unittest.TestCase):
    def run_blink(self, initial_cd, event, name="item_blink"):
        lua = LuaRuntime()
        lua.globals().initial_cd = initial_cd
        lua.globals().blink_name = name
        return lua.execute(STUB + lab + """
            local blink={name=blink_name,owner=main,cd=initial_cd}
            NPC.GetItem=function(u,k)if u==main and k==blink.name then return blink end end
            Entity.IsAbility=function(u)return u==blink or u==spell or u==dig end
            DL.menu(tab)
            idx=1 t=0 DL.start(1,1,1,true,false)
            t=1 DL.tick()
            local w=assert(DL.job.watch[main])
            spell.cd=10
            t=1.1 DL.tick()
            t=1.2 blink.cd=math.max(initial_cd-0.2,0) DL.tick()
            t=1.4 blink.cd=math.max(initial_cd-0.4,0) main.x=270 DL.tick()
            t=1.6 blink.cd=math.max(initial_cd-0.6,0) main.x=355 DL.tick()
        """ + event + """
            t=1.77 DL.tick()
            t=1.9 DL.tick()
            t=4 DL.tick()
            return w.row,DL.stats[1].buckets["bex_cosmic_horrors/main/current"]
        """)

    def test_short_blink_after_readiness_changes(self):
        for item in ("item_blink", "item_swift_blink", "item_arcane_blink", "item_overwhelming_blink"):
            for cd in (0, 0.2):
                with self.subTest(item=item, cd=cd):
                    row, stat = self.run_blink(cd, """
                        t=1.76
                        script.OnPrepareUnitOrders({order=1,ability=blink,npc=main})
                        blink.cd=15
                        main.x=main.x+155
                    """, item)
                    self.assertEqual(row.blink_ready, cd == 0)
                    self.assertFalse(row.jump)
                    self.assertTrue(row.blink)
                    self.assertEqual((row.outcome, stat.walks), ("other", 0))

    def test_existing_blink_cooldown_does_not_count_as_use(self):
        row, stat = self.run_blink(12, "blink.cd=11.23")
        self.assertFalse(row.blink_ready or row.blink)
        self.assertEqual((row.outcome, stat.walks), ("other", 0))

    def test_short_blink_between_observations(self):
        for used in ("1.76", "0.95", "nil"):
            with self.subTest(used=used):
                row, stat = self.run_blink(0.7, """
                    blink.used="""+used+"""
                    blink.cd=15
                    main.x=main.x+155
                """)
                self.assertFalse(row.blink_ready)
                self.assertEqual(bool(row.blink), used=="1.76")
                self.assertEqual(stat.walks, 0 if row.blink else 1)

    def test_damage_lockout_is_not_blink(self):
        for cd in (0, 0.2):
            with self.subTest(cd=cd):
                row, stat = self.run_blink(cd, """
                    script.OnEntityHurt({target=main,source=h,ability=spell,damage=20})
                    blink.cd=3
                """)
                self.assertEqual(row.blink_ready, cd == 0)
                self.assertFalse(row.blink)
                self.assertEqual((row.outcome, stat.hits), ("hit", 1))

class DodgeTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime()
        self.lua.execute(STUB + lab + HARNESS)
        self.run_case = self.lua.globals().run

    def test_only_main(self):
        row, stat, _, rows = self.run_case(1, True, "idle")
        self.assertTrue(row.main)
        self.assertEqual(len(rows), 1)
        self.assertEqual(stat.n, 1)

    def test_all_spells_walk_and_far(self):
        for spell in (1, 2, 3):
            row, stat, _, rows = self.run_case(spell, False, "walk")
            self.assertEqual(row.outcome, "walk")
            self.assertEqual((stat.n, stat.walks, stat.hits), (2, 1, 0))
            self.assertEqual([r.outcome for r in rows.values() if r.unit == 13][-1], "unverified")

    def test_other_and_direct(self):
        for action in ("dig", "jump", "foreign", "idle", "caster"):
            row = self.run_case(2, True, action)[0]
            self.assertEqual(row.outcome, "other", action)
        for action in ("hit", "modifier"):
            row = self.run_case(2, True, action)[0]
            self.assertEqual(row.outcome, "hit", action)

    def test_no_walk_after_bex_left_or_on_reentry(self):
        for action in ("late", "back"):
            row = self.run_case(2, True, action)[0]
            self.assertEqual(row.outcome, "other", action)

    def test_separate_counters_and_clear(self):
        for spell, only, action in ((1,True,"hit"),(2,True,"walk"),(1,False,"walk")):
            self.run_case(spell,only,action)
        stat = self.run_case(1, True, "walk")[1]
        self.assertIsNotNone(stat)
        self.assertEqual((stat.n,stat.walks,stat.hits), (2,1,1))
        self.lua.execute("buttons.dl_clear()")
        self.assertEqual(self.run_case(1,True,"hit")[1].n,1)

    def test_cancelled_cast(self):
        self.lua.globals().cancel()

    def test_interrupted_dig_then_walk(self):
        for action in ("abort", "phase_only", "order_only"):
            with self.subTest(action=action):
                row, stat, _, _ = self.run_case(1, True, action)
                self.assertFalse(row.dig)
                self.assertEqual((row.outcome, row.action, row.reaction), ("walk", "move", 200))
                self.assertEqual(stat.walks, stat.n)
                self.assertTrue(row.dig_attempt)
                if action != "phase_only":
                    self.assertEqual((row.orders, row.last), (1, "meepo_petrify"))

    def test_exact_dig_modifier(self):
        for action in ("dig", "own_mod"):
            row = self.run_case(1, True, action)[0]
            self.assertTrue(row.dig)
            self.assertEqual((row.action, row.outcome), ("Dig", "other"))
        for action in ("near_mod", "wrong_caster", "wrong_ability"):
            with self.subTest(action=action):
                row = self.run_case(1, True, action)[0]
                self.assertFalse(row.dig)
                self.assertEqual(row.outcome, "walk")

    def test_dig_cooldown_transition(self):
        for action in ("cooldown", "ready_again"):
            with self.subTest(action=action):
                row = self.run_case(1, True, action)[0]
                self.assertEqual(row.dig_ready, action == "cooldown")
                self.assertTrue(row.dig)
                self.assertEqual((row.action, row.outcome), ("Dig", "other"))
                self.assertEqual(row.reaction, 200 if action == "cooldown" else 300)
        row = self.run_case(1, True, "existing_cd")[0]
        self.assertFalse(row.dig_ready or row.dig)
        self.assertEqual(row.outcome, "walk")

    def test_dig_attempt_export(self):
        for action in ("abort", "cooldown", "walk"):
            self.run_case(1, True, action)
        self.lua.execute("buttons.dl_csv()")
        rows = list(csv.DictReader(self.lua.globals().lines.values()))
        self.assertEqual([(r["dig_attempt"], r["dig"]) for r in rows],
                         [("true", "false"), ("true", "true"), ("false", "false")])

    def test_csv(self):
        row = self.run_case(2, True, "walk")[0]
        row.last = 'a,"quoted"\nline'
        row.control = '=1+2'
        self.lua.execute("buttons.dl_csv()")
        lines = list(self.lua.globals().lines.values())
        self.assertEqual(len(lines),2)
        self.assertNotIn('\n',lines[1])
        parsed = list(csv.DictReader(lines))[0]
        self.assertNotIn(None,parsed)
        self.assertEqual(parsed["last"],'a,"quoted"\\nline')
        self.assertEqual(parsed["control"],"'=1+2")
        self.assertEqual(parsed["outcome"],"walk")

if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]])
