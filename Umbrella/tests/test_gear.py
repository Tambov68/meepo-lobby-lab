"""Exercise Lobby Tests equipment checks with a changing fake roster."""
from pathlib import Path
import re
import sys

from lupa.lua54 import LuaRuntime, LuaError


src = Path(sys.argv[1]).read_text(encoding="utf-8-sig")
LuaRuntime().compile(src)
start = src.index("local profiles = {")
gear = src[start:src.index("local function server(action)", start)]
if src.index("local function practice_host()") < start:
    gear = src[src.index("local function practice_host()"):src.index("local function finish(key)")] + gear
status = re.search(r"\bgear_checks\s*=\s*(.+?),\s*gear_active\s*=", src)[1]

stubs = r"""
local now, ingame, summary = 0, true, ""
local me, heroes = {team=2}, {}
local Bots = {checks={}, funded=true}
local function yes() return true end
local function ready() return ingame end
local function host_status()
    return {local_host=true, members=1, lab=me.team==2, arc=me.team==3}
end
local function roster()
    local list = {}
    for _,hero in pairs(heroes) do
        list[#list+1] = {name=hero.name, team=hero.team, hero=hero, level=30}
    end
    return list
end
local ui = {enable={Get=yes}}
local Engine = {IsInGame=function() return ingame end}
local GameRules = {GetGameTime=function() return now end, GetMatchID=function() return 7 end,
    GetGameMode=function() return 11 end, IsPaused=function() return false end}
local Heroes = {GetLocal=function() return me end}
local Entity = {GetTeamNum=function(h) return h.team end, IsDormant=function(h) return h.hidden end}
local NPC = {GetUnitName=function() return "npc_dota_hero_meepo" end,
    GetItemByIndex=function(h,i) assert(not h.hidden) return h.slots[i] end}
local Ability = {GetName=function(item) return item end}
local ConVar = {Find=yes, GetBool=yes}
local send = yes
local Render = {CenteredNotification=function(s) summary=s end}
local function L(k) return k=="lt_gear" and "%s" or k end
"""

fixture = r"""
for id,profile in pairs(profiles) do
    local slots = {}
    for i,name in ipairs(profile.items) do slots[i-1]=name end
    heroes[id]={name=profile.name, slots=slots, team=id=="arc" and 2 or 3}
end
local function tick(t)
    now=t
    Bots.check_gear()
end
local function begin(key)
    assert(equip(key))
    tick(now+1)
    assert(Bots.gear.sent==now)
end
local function hidden(r)
    assert(r.visible==false and not r.complete and not r.count and not r.at, "stale item count")
end
local function poll()
    local lab_inventory = Bots.lab_inventory()
    return STATUS_EXPRESSION
end
""".replace("STATUS_EXPRESSION", status)

cases = {
    "all five visible": """
        begin()
        tick(2)
        assert(not Bots.gear and not Bots.checks.arc)
        for _,id in ipairs(recipients) do
            if id~="arc" then
                local r=Bots.checks[id]
                assert(r.complete and r.count==6 and r.at==2)
            end
        end
    """,
    "65 seconds since last sighting": """
        heroes.willow.hidden=true
        begin()
        tick(2)
        assert(Bots.checks.lina.complete)
        heroes.willow.hidden=false
        heroes.lina.hidden=true
        tick(67)
        assert(Bots.gear and Bots.gear.active, "false success")
        hidden(Bots.checks.lina)
        assert(summary:find("lina lt_lab_hidden") and not summary:find("lina 6/6"))
        heroes.lina.hidden=false
        tick(68)
        assert(not Bots.gear and summary:find("lina 6/6"))
    """,
    "adjacent snapshots cannot be combined": """
        heroes.lina.hidden=true
        begin()
        tick(2)
        heroes.lina.hidden=false
        heroes.qop.hidden=true
        tick(2.5)
        assert(Bots.gear and Bots.gear.active)
        hidden(Bots.checks.qop)
    """,
    "hero missing from roster": """
        heroes.legion.hidden=true
        begin()
        tick(2)
        heroes.shaker=nil
        heroes.legion.hidden=false
        tick(3)
        hidden(Bots.checks.shaker)
        assert(Bots.gear.active)
    """,
    "item moved to backpack": """
        heroes.legion.hidden=true
        begin()
        tick(2)
        heroes.legion.hidden=false
        local slots=heroes.lina.slots
        slots[6], slots[3]=slots[3], nil
        tick(50)
        local r=Bots.checks.lina
        assert(Bots.gear.active and r.visible and not r.complete and r.count==5)
        assert(r.missing[1]=="blink" and summary:find("lina 5/6"))
        slots[3], slots[6]=slots[6], nil
        tick(51)
        assert(not Bots.gear)
    """,
    "queued individual checks": """
        heroes.lina.hidden=true
        begin("lina")
        tick(2)
        begin("qop")
        tick(4)
        assert(Bots.checks.qop.complete and not Bots.checks.willow)
        heroes.lina.hidden=false
        heroes.qop.hidden=true
        tick(5)
        assert(Bots.gear and Bots.gear.active)
        hidden(Bots.checks.qop)
    """,
    "Arc and timeout": """
        me.team=3
        heroes.arc.hidden=true
        begin()
        tick(241)
        assert(Bots.gear and not Bots.gear.active and not Bots.checks.lina)
        hidden(Bots.checks.arc)
        tick(361)
        assert(not Bots.gear and not summary:find("6/6"))
        heroes.arc.hidden=false
        begin()
        tick(363)
        assert(not Bots.gear and Bots.checks.arc.complete)
    """,
    "status after hiding a completed hero": """
        begin("lina")
        tick(2)
        assert(not Bots.gear)
        heroes.lina.hidden=true
        hidden(poll().lina)
    """,
    "status after losing an item": """
        begin("lina")
        tick(2)
        heroes.lina.slots[3]=nil
        tick(80)
        local r=poll().lina
        assert(r.visible and not r.complete and r.at==80 and r.count==5)
    """,
    "status without inventory": """
        begin("lina")
        tick(2)
        ingame=false
        local r=poll().lina
        if r then hidden(r) end
    """,
}

failures = 0
for name, case in cases.items():
    try:
        LuaRuntime().execute("\n".join((stubs, gear, fixture, case)))
    except LuaError as exc:
        failures += 1
        print("FAIL", name, str(exc).splitlines()[0])
print(f"Gear checks passed {len(cases)-failures}/{len(cases)}")
sys.exit(int(bool(failures)))
