"""Replay the menu callbacks and bot lifecycle with only documented enemy data."""
import sys
import unittest
from lupa.lua54 import LuaRuntime
from test_trace import STUB, source
from test_cancel import HOST
from test_kit import KIT


FIXTURE = STUB + HOST + source.rsplit("return script", 1)[0] + KIT + r"""
local roster={}
for i=1,5 do roster[i]={id=100+i,team=3,due=95} end
local bot=roster[2]
bot.hidden=true
Entity.GetTeamNum=function(u) return u.team or 2 end
Entity.IsDormant=function(u)return u.hidden end
Players.GetAll=function()return roster end
Player.GetPlayerData=function()return {fakeClient=true} end
Player.GetAssignedHero=function(p)if not p.missing then return p end end
Player.GetPlayerID=function(p)return p.id end
Player.GetTeamData=function()return nil end
Hero.GetRespawnTime=function(h)
    assert(h and Entity.IsEntity(h))
    return h.due
end
local function sent(text)
    for _,c in ipairs(commands) do if c:find(text,1,true) then return true end end
    return false
end
local function replay()
    widgets.lt_repeat.click()
    tick()
end
local function running()
    return Bots.rounds and Bots.rounds.active=="willow"
end
local function timed_out()
    tick(2.1)
    assert(not running() and Bots.revive)
    tick(5.1)
    assert(not running() and not Bots.revive and Bots.revive_status=="lt_interrupted")
end
"""


class RoundTests(unittest.TestCase):
    def run_case(self, case):
        LuaRuntime().execute(FIXTURE+case)

    def test_round_death_without_kill_callback_or_trace(self):
        self.run_case("""
            assert(not widgets.lt_trace:Get())
            widgets.lt_lab_apply.click()
            hero.dead=true
            tick();tick(1.2);tick(3)
            assert(Bots.rounds.willow.deaths==1 and Bots.rounds.last:find(" · - · -",1,true))
            hero.dead=false;tick(0.1)
            hero.dead=true;tick(0.1)
            assert(Bots.rounds.willow.deaths==2)
        """)

    def test_death_event_and_poll_share_count_and_best_cause(self):
        for first in (True, False):
            with self.subTest(event_first=first):
                self.run_case("""
                    widgets.lt_lab_apply.click()
                    local event={target=hero,source=other,ability={id=42,ability="lina_laguna_blade"}}
                    hero.dead=true
                """+("script.OnEntityKilled(event);tick(1.2)" if first else
                     "tick();tick(1.2);script.OnEntityKilled(event)")+"""
                    script.OnEntityKilled({target=hero})
                    assert(Bots.rounds.willow.deaths==1)
                    assert(Bots.rounds.last:find("lina_laguna_blade",1,true))
                """)

    def test_quick_respawn_rearms_death_counter(self):
        self.run_case("""
            widgets.lt_lab_apply.click()
            for i=1,2 do
                hero.dead=true;tick(0.1)
                script.OnEntityKilled({target=hero})
                hero.dead=false;tick(0.1)
            end
            assert(Bots.rounds.willow.deaths==2)
        """)

    def test_existing_death_and_inactive_round_do_not_count(self):
        self.run_case("""
            hero.dead=true
            widgets.lt_lab_apply.click();tick()
            assert(Bots.rounds.willow.deaths==0)
            hero.dead=false;tick()
            widgets.lt_lab_off.click()
            hero.dead=true;tick()
            assert(Bots.rounds.willow.deaths==0)
        """)

    def test_different_match_is_not_counted(self):
        self.run_case("""
            widgets.lt_lab_apply.click();tick()
            match=92;hero.dead=true;tick()
            assert(Bots.rounds.willow.deaths==0)
        """)

    def test_hidden_live_no_enemy_team_data(self):
        self.run_case("""
            replay()
            assert(sent("meepo_test_hold_allies") and not sent("meepo_test_respawn"))
            tick(2.1)
            assert(running() and not Bots.revive)
        """)

    def test_hidden_future_timer_overrides_stale_live_flag(self):
        self.run_case("""
            bot.due=118
            replay()
            assert(sent("meepo_test_respawn"))
            timed_out()
        """)

    def test_hidden_dead_past_timer_is_not_confirmation(self):
        self.run_case("""
            bot.dead=true
            replay()
            assert(sent("meepo_test_respawn"))
            timed_out()
        """)

    def test_hidden_dead_becomes_alive(self):
        self.run_case("""
            bot.dead=true
            bot.due=118
            replay()
            tick(2.1)
            assert(not running() and Bots.revive)
            bot.dead=false
            bot.due=now-0.1
            tick(0.3)
            assert(running() and not Bots.revive)
        """)

    def test_missing_or_invalid_hero_blocks_replay(self):
        for field in ("missing","removed"):
            with self.subTest(field=field):
                self.run_case(f"bot.{field}=true;replay();timed_out()")

    def test_hidden_invalid_timer_does_not_confirm_life(self):
        for value in ("nil","false","'95'","0/0","-math.huge","math.huge"):
            with self.subTest(value=value):
                self.run_case(f"bot.due={value};replay();timed_out()")

    def test_visible_enemies_use_current_life_state(self):
        self.run_case("""
            bot.hidden=false
            bot.due=nil
            replay()
            assert(not sent("meepo_test_respawn"))
            tick(2.1)
            assert(running() and not Bots.revive)
        """)

    def test_manual_respawn_visible_and_hidden(self):
        self.run_case("""
            widgets.lt_lab_respawn.click()
            assert(not Bots.revive and Bots.revive_status=="lt_revive_alive" and #commands==0)
            bot.dead=true
            bot.due=120
            widgets.lt_lab_respawn.click()
            tick()
            assert(sent("meepo_test_respawn"))
            bot.dead=false
            bot.due=now-0.1
            tick(0.5)
            assert(not Bots.revive and Bots.revive_status=="lt_revive_ok")
        """)

    def test_personal_kit_blocks_replay(self):
        self.run_case("""
            level=1
            prepare()
            widgets.lt_repeat.click()
            tick()
            assert(job and not Bots.revive and not running())
            assert(#commands==1 and commands[1]=="dota_hero_level 29")
        """)

    def test_replay_blocks_personal_kit_until_finished(self):
        for phase in ("","tick()"):
            with self.subTest(phase=phase):
                self.run_case("""
                    level=1
                    widgets.lt_repeat.click()
                """+phase+"""
                    widgets.lt_personal.click()
                    assert(not job and Bots.revive)
                    tick()
                    tick(2.1)
                    assert(running() and not sent("dota_hero_level") and not sent("dota_create_item"))
                    prepare()
                    tick()
                    assert(sent("dota_hero_level 29"))
                """)

    def test_cancelled_replay_releases_personal_kit(self):
        self.run_case("""
            replay()
            widgets.lt_lab_off.click()
            assert(not Bots.revive)
            prepare()
            tick()
            assert(sent("dota_create_item") and not running())
        """)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]])
