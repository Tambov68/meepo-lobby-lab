"""Regression tests for the installed lobby panel, without a Dota session."""
from pathlib import Path
import sys

from lupa.lua54 import LuaRuntime, LuaError


src = Path(sys.argv[1]).read_text(encoding="utf-8-sig")
LuaRuntime().compile(src)


def section(start, end):
    a = src.index(start)
    return src[a:src.index(end, a)]


stubs = r"""
local commands, buttons, controls = {}, {}, {}
local now, match, side, level, mode = 100, 25, 2, 30, 11
local ingame, inlobby, allowed, cheats = true, true, true, false
local host = {local_host=true, lab=true, arc=false, state="RUN", members=1}
local current = {name="npc_dota_hero_meepo", team=side, player=0}
local enemy = {name="npc_dota_hero_lina", team=3, player=1}
local roster = {}
for i=1,5 do roster[i]={id=i,alive=true} end
local function yes() return true end
local function no() return false end
local function host_status() return host end
local function available() return ingame and allowed end
local last_notice
local function notify(k) last_notice = k end
local function L(k) return k end
local function track(w) return w end
local function tracked_button(group,k,icon,fn) return group:Button(k,fn) end
local function show_launch() end
local function record(cmd)
    commands[#commands+1] = cmd
    if cmd=="sv_cheats 1" then cheats=true end
    if cmd=="sv_cheats 0" then cheats=false end
end
local function count(cmd)
    local n=0
    for _,v in ipairs(commands) do if v==cmd then n=n+1 end end
    return n
end
local Engine = {
    IsInGame=function() return ingame end, IsInLobby=function() return inlobby end,
    ExecuteCommand=record
}
local ConVar = {Find=yes, GetBool=function() return cheats end}
local GameRules = {GetGameMode=function()return mode end, GetMatchID=function()return match end,
    GetGameTime=function()return now end, IsPaused=no}
local NPC = {GetUnitName=function(h)return h.name end, IsIllusion=no,
    IsMeepoClone=function(h) return h.clone end}
local Entity = {GetTeamNum=function(h)return h.team or 5-current.team end,
    IsEntity=yes, IsNPC=yes, IsAlive=function(h)return h.alive~=false end,
    IsDormant=function(h)return h.hidden end, IsAbility=yes}
local Hero = {GetPlayerID=function(h)return h.player end}
function Hero.GetRespawnTime(h)
    if h.unknown then return nil end
    return h.alive and now-30 or now+14
end
local Heroes = {GetLocal=function()return current end}
local Ability = {GetName=function(a)return a.name end}
local Players = {GetAll=function()return roster end}
local Player = {
    GetPlayerData=function()return {fakeClient=true} end,
    GetAssignedHero=function(p)return p end,
    GetPlayerID=function(p)return p.id end,
    GetTeamData=function()return nil end
}
local K, Enum = {DEFAULT_BUILD=7052}, {GroupSide={}}
local ui, launch, DL = {}, {stage="idle"}, {}
local kit_requests=0
local function start_kit(level,items) assert(level==30);kit_requests=kit_requests+1 end
local methods = {}
function methods:Create() return setmetatable({}, {__index=methods}) end
function methods:Switch(k,value) local w=self:Create();w.value=value;return w end
function methods:Combo(k,items,idx) local w=self:Switch(k,idx);w.items=items;return w end
function methods:Button(k,fn) buttons[k]=fn;return self:Create() end
function methods:Get() return self.value end
function methods:SetCallback(fn,init) self.callback=fn;if init then fn() end end
function methods:Set(v) self.value=v;if self.callback then self.callback() end end
methods.Gear=methods.Create
methods.Input=methods.Create
methods.Label=methods.Create
methods.Disabled=methods.Create
function methods:Visible(value) if value~=nil then self.visible=value end return self.visible~=false end
methods.ToolTip=methods.Create
local tab=methods:Create()
local function arc()
    current.team,host.lab,host.arc=3,false,true
    ui.lab_choice:Set(6)
end
local function disable() ui.enable:Set(false) end
local stop='say "!meepotest off"'
local function no_dispatch()
    for _,cmd in ipairs(commands) do
        assert(not cmd:match("meepo_test_hold_allies$") and not cmd:match("meepo_test_respawn$"),cmd)
    end
end
local function no_restart(bots)
    assert(not bots.revive and (not bots.rounds or not bots.rounds.active))
    for _,cmd in ipairs(commands) do
        assert(cmd==stop or not cmd:find("!meepotest ",1,true),cmd)
    end
end
"""

setup = "\n".join([
    stubs,
    section("local function practice_host()", "local function finish(key)") if src.index("local function practice_host()")<src.index("local Bots = ") else "",
    section("local function send(command,", "local function track("),
    section("local Bots = ", "local DL = "),
    "Bots.lab_menu(tab)",
    section("\tui.enable:SetCallback(function()\n\t\tlocal off", "\nend\n\nfunction script.OnUpdate()"),
])

tests = {
    "no Arc in the five-hero recipient list": """
        assert(#ui.lab_recipient.items==6 and ui.lab_recipient:Visible())
        for _,name in ipairs(ui.lab_recipient.items) do assert(name~="Arc Warden") end
    """,
    "separate recipient survives an Arc switch": """
        ui.lab_recipient:Set(2)
        arc();assert(not ui.lab_recipient:Visible())
        buttons.lt_lab_equip();now=101;Bots.check_gear()
        assert(commands[#commands]=='say "!meepogear arc"')
        ui.lab_choice:Set(0)
        assert(ui.lab_recipient:Visible() and ui.lab_recipient:Get()==2)
    """,
    "saved incompatible recipient cannot send Arc request": """
        ui.lab_recipient:Set(6)
        buttons.lt_lab_equip();now=101;Bots.check_gear()
        assert(commands[#commands]=='say "!meepogear willow"')
    """,
    "mixed needs explicit recipient": """
        ui.lab_choice:Set(5);buttons.lt_lab_equip()
        assert(last_notice=="lt_lab_pick" and #commands==0)
        ui.lab_recipient:Set(3);buttons.lt_lab_equip();now=101;Bots.check_gear()
        assert(commands[#commands]=='say "!meepogear shaker"')
    """,
    "all still explicitly equips five": """
        ui.lab_choice:Set(3);buttons.lt_lab_all();now=101;Bots.check_gear()
        assert(commands[#commands]=='say "!meepogear all"')
    """,
    "explicit all on Arc selects only Arc": """
        arc();buttons.lt_lab_all();now=101;Bots.check_gear()
        assert(commands[#commands]=='say "!meepogear arc"')
    """,
    "Arc scenario blocked in the five-bot lobby": """
        ui.lab_choice:Set(6);buttons.lt_lab_prepare();buttons.lt_lab_equip()
        assert(#commands==0 and last_notice=="lt_lab_switch" and kit_requests==0)
    """,
    "cancel pending shop on quick toggle": """
        buttons.lt_lab_prepare();assert(Bots.gear and cheats)
        disable();ui.enable:Set(true);now=101;Bots.check_gear()
        assert(not cheats and not Bots.gear)
        for _,cmd in ipairs(commands) do assert(not cmd:match("meepogear")) end
    """,
    "disable during mixed, once": """
        ui.lab_choice:Set(5)
        buttons.lt_lab_apply()
        assert(Bots.rounds.active=="mixed")
        disable()
        assert(count(stop)==1 and not Bots.rounds.active)
        disable()
        assert(count(stop)==1)
    """,
    "disable during Arc": """
        arc();buttons.lt_lab_apply();disable()
        assert(count(stop)==1 and not Bots.rounds.active)
    """,
    "disable before a round": """
        disable()
        assert(#commands==0)
    """,
    "disable after manual stop": """
        buttons.lt_lab_apply();buttons.lt_lab_off();disable()
        assert(count(stop)==1)
    """,
    "death filter per round": """
        local clone={name=current.name,player=0,clone=true}
        buttons.lt_lab_apply()
        Bots.death({target=clone, source=enemy, ability={name='spell'}})
        Bots.death({target=current})
        assert(Bots.rounds.willow.deaths==1)
        now=now+0.9
        ui.lab_choice:Set(1);buttons.lt_lab_apply()
        Bots.death({target=current})
        Bots.death({target=clone})
        assert(Bots.rounds.lina.deaths==1)
        assert(Bots.rounds.last:match("lt_lab_lina"))
        now=now+1.1;Bots.death({target=current})
        assert(Bots.rounds.lina.deaths==2)
    """,
    "same scenario, new round": """
        buttons.lt_lab_apply();Bots.death({target=current})
        now=now+0.5;buttons.lt_lab_apply();Bots.death({target=current})
        assert(Bots.rounds.willow.deaths==2 and Bots.rounds.willow.runs==2)
    """,
    "all opponents alive": """
        buttons.lt_lab_respawn();Bots.check_respawn()
        assert(not Bots.revive and #commands==0 and not cheats)
        assert(last_notice=="lt_revive_alive" and Bots.revive_status==last_notice)
    """,
    "last dead opponent revives before dispatch": """
        roster[4].alive=false
        buttons.lt_lab_respawn()
        roster[4].alive=true;Bots.check_respawn()
        assert(not Bots.revive and not cheats and last_notice=="lt_revive_alive")
        for _,cmd in ipairs(commands) do assert(not cmd:match("meepo_test_respawn$")) end
    """,
    "hidden but confirmed alive": """
        arc();for _,p in ipairs(roster) do p.hidden=true end
        buttons.lt_lab_respawn();Bots.check_respawn()
        assert(not Bots.revive and #commands==0 and last_notice=="lt_revive_alive")
    """,
    "hidden and missing data": """
        roster[3].hidden=true;roster[3].unknown=true
        buttons.lt_lab_respawn();Bots.check_respawn()
        assert(cheats and commands[#commands]:match("meepo_test_respawn$"))
        now=now+5;Bots.check_respawn()
        assert(not cheats and last_notice=="lt_revive_unknown")
    """,
    "hidden dead opponent": """
        roster[2].hidden=true;roster[2].alive=false
        buttons.lt_lab_respawn();Bots.check_respawn()
        assert(cheats and commands[#commands]:match("meepo_test_respawn$"))
        roster[2].alive=true;now=now+1;Bots.check_respawn()
        assert(not cheats and last_notice=="lt_revive_ok")
    """,
    "repeat with five alive": """
        buttons.lt_repeat();Bots.check_respawn()
        assert(count(stop)==1 and commands[#commands]:match("hold_allies$"))
        for _,cmd in ipairs(commands) do assert(not cmd:match("meepo_test_respawn$")) end
        now=now+3;Bots.check_respawn()
        assert(Bots.rounds.active=="willow" and not cheats)
    """,
    "opponent dies before repeat dispatch": """
        buttons.lt_repeat();roster[2].alive=false;Bots.check_respawn()
        assert(commands[#commands-1]:match("hold_allies$") and commands[#commands]:match("meepo_test_respawn$"))
        now=now+3;Bots.check_respawn()
        assert(Bots.revive and not cheats)
        roster[2].alive=true;now=now+1;Bots.check_respawn()
        assert(not Bots.revive and Bots.rounds.active=="willow")
    """,
    "repeat Arc with hidden opponents": """
        arc();for _,p in ipairs(roster) do p.hidden=true end
        buttons.lt_repeat();Bots.check_respawn()
        now=now+3;Bots.check_respawn()
        assert(Bots.rounds.active=="arc" and not cheats)
    """,
    "repeat rejects stale selection without a callback": """
        roster[1].alive=false
        buttons.lt_repeat();ui.lab_choice.value=1
        Bots.check_respawn()
        no_dispatch();no_restart(Bots)
        assert(not cheats and last_notice=="lt_interrupted")
    """,
    "repeat callback keeps original sv_cheats": """
        cheats=true
        buttons.lt_repeat();ui.lab_choice:Set(5)
        assert(not Bots.revive and Bots.revive_status=="lt_interrupted")
        Bots.check_respawn();no_dispatch();no_restart(Bots)
        assert(cheats and count("sv_cheats 0")==0)
    """,
    "repeat cancels after dispatch, before next frame": """
        buttons.lt_repeat();Bots.check_respawn()
        assert(cheats and commands[#commands]:match("hold_allies$"))
        ui.lab_choice:Set(1);ui.lab_choice:Set(0)
        now=now+3;Bots.check_respawn()
        no_restart(Bots)
        assert(not cheats and count("sv_cheats 0")==1)
    """,
    "repeat death event while waiting for confirmation": """
        buttons.lt_lab_apply();buttons.lt_repeat();Bots.check_respawn()
        Bots.death({target=current})
        now=now+3;Bots.check_respawn()
        assert(not Bots.revive and not cheats and not Bots.rounds.active)
        assert(Bots.rounds.willow.runs==1 and Bots.rounds.willow.deaths==0)
    """,
    "repeat ignores other heroes and unchanged selection": """
        buttons.lt_repeat()
        ui.lab_choice:Set(0)
        Bots.death({target=enemy})
        Bots.death({target={name=current.name,player=1,clone=true}})
        Bots.check_respawn();now=now+3;Bots.check_respawn()
        assert(Bots.rounds.active=="willow" and not cheats)
    """,
    "manual respawn independent of selection and Meepo death": """
        roster[1].alive=false
        buttons.lt_lab_respawn();ui.lab_choice:Set(1)
        current.alive=false;Bots.death({target=current});Bots.check_respawn()
        assert(commands[#commands]:match("meepo_test_respawn$"))
        roster[1].alive=true;now=now+1;Bots.check_respawn()
        assert(last_notice=="lt_revive_ok" and not cheats)
    """,
}

for change in ["ui.lab_choice:Set(1);ui.lab_choice:Set(0)", "current.alive=false",
               "Bots.death({target=current})", "Bots.death({target={name=current.name,player=0,clone=true}})",
               "buttons.lt_lab_off()", "disable();ui.enable:Set(true)"]:
    tests["repeat cancelled before dispatch by "+change] = """
        roster[1].alive=false
        buttons.lt_repeat()
        assert(cheats and count(stop)==1)
    """ + change + """
        Bots.check_respawn()
        roster[1].alive=true;current.alive=true
        now=now+3;Bots.check_respawn()
        no_dispatch();no_restart(Bots)
        assert(not cheats and count("sv_cheats 0")==1)
    """

for index, key in enumerate(["willow","lina","shaker","legion","qop","all","arc"]):
    select = "arc()" if key=="arc" else f"ui.lab_choice:Set({index})"
    tests["prepare "+key] = select + f"""
        ;ui.lab_recipient:Set(2);buttons.lt_lab_prepare()
        now=101;Bots.check_gear()
        assert(kit_requests==1 and count('dota_bot_give_level 29')==1)
        assert(commands[#commands]=='say "!meepogear {key}"')
        if "{key}"~="all" then
            for id in pairs(Bots.gear.targets) do assert(id=="{key}") end
        end
    """

for change in ["match=match+1", "host.members=2", "host.local_host=false",
               "host.lab=false", "current.team=3", "current.name='other'",
               "allowed=false", "mode=23", "inlobby=false", "ingame=false"]:
    tests["no chat on "+change] = (
        "buttons.lt_lab_apply();" + change + ";disable();assert(count(stop)==0)"
    )

failed = []
for name, case in tests.items():
    try:
        LuaRuntime().execute(setup + "\n" + case)
    except LuaError as err:
        failed.append(name)
        print("FAIL", name, str(err).splitlines()[0])

print(f"Bot panel tests: {len(tests)-len(failed)}/{len(tests)} passed")
sys.exit(bool(failed))
