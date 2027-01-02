"""Replay local lobby cancellation via the real menu callbacks with a fake Panorama panel."""
import sys
import unittest
from lupa.lua54 import LuaRuntime
from test_trace import STUB, source


HOST = r"""
now=100
os.time=function()return now end
local function no()return false end
local function yes()return true end
Engine.IsInGame=no
Engine.IsInLobby=yes
Engine.CanAcceptMatch=no
Render={CenteredNotification=function(s)notice=s end}
local setup={lobby_id="401",lobby_type=1,game_name="Meepo Lab Five",game_mode=11,
    lan=true,allow_cheats=true,fill_with_bots=true,visibility=2,bot_radiant="1",bot_dire="1",
    bot_difficulty_radiant=4,bot_difficulty_dire=4,leader_id="501",all_members={{id="501",team=0}},state="UI"}
lobby_model=setup
GameRules.GetLobbyObjectJson=function() if lobby_model then return "{}" end end
package.preload["assets.JSON"]=function() return {decode=function()return lobby_model end,encode=function()return "{}" end} end
package.preload["protobuf"]=function() return {encodeFromJSON=function()return {binary="x",size=1} end,free=function()end} end
sent,starts,stops=0,0,0
GC={GetSteamID=function()return "501" end,SendMessage=function()sent=sent+1 end}
active,show_cancel,works,display=false,true,true,true
local classes={LocalPlayerIsLeader=true,LANLobby=true,LobbyLeaderStart=true}
local panel={}
function panel:GetPanelType()return "DOTAPlay" end
function panel:HasClass(k)
    if k=="FindingMatch" then return active end
    if k=="LocalPlayerOnDire" then return lobby_model and lobby_model.all_members[1].team==1 end
    return classes[k] or false
end
function panel:FindChildTraverse(k)
    if k=="Lobby" then return self end
    if k=="CancelSearch" and not show_cancel then return nil end
    return {IsVisible=yes,GetLayoutWidth=function()return 100 end}
end
Panorama={GetPanelByName=function()if display then return panel end end}
Engine.RunScript=function(js,context)
    assert(context==panel)
    if js:find("DOTACancelFindMatch",1,true) then stops=stops+1
    elseif js:find("DOTAPlayButtonClicked",1,true) then starts=starts+1
    else error(js) end
    return works
end
"""

DRIVER = r"""
function begin_test()
    widgets.lt_lab_launch.click()
    assert(launch.stage=="start" and starts==1)
    lobby_model.state="SERVERSETUP";active=true
end
function current_step() return launch.stage end
function set_class(name,value) classes[name]=value end
function cancel() widgets.lt_cancel.click() end
function step(delta) now=now+(delta or 1);script.OnUpdateEx() end
function finished(key)
    assert(launch.stage=="idle",launch.stage)
    assert(launch.result==key,tostring(launch.result))
end
"""


class CancelTests(unittest.TestCase):
    @staticmethod
    def new_lobby():
        lua=LuaRuntime()
        lua.execute(STUB+HOST+source.rsplit("return script",1)[0]+DRIVER)
        return lua

    def setUp(self):
        self.lua=self.new_lobby()

    def test_normal_start_succeeds_once(self):
        self.lua.execute("""
            begin_test();step();widgets.lt_lab_launch.click()
            Engine.IsInGame=function()return true end
            step();finished("lt_loaded");assert(starts==1 and stops==0)
        """)

    def test_native_cancel_unlocks_menu_after_server_setup(self):
        for side in (0, 1):
            with self.subTest(side=side):
                self.new_lobby().execute(f"""
                    if {side}==1 then
                        lobby_model.all_members[1].team=1
                        lobby_model.game_name="Meepo Arc Warden Mid"
                        widgets.lt_lab_choice:Set(6)
                    end
                    begin_test();step()
                    active=false;lobby_model.state="UI"
                    step();assert(current_step()=="start")
                    step();finished("lt_cancelled")
                    assert(not widgets.lt_lab_choice:Disabled() and not widgets.lt_lab_launch:Disabled())
                    step(61);assert(starts==1 and stops==0 and sent==0)
                """)

    def test_initial_idle_and_transient_ui_do_not_cancel(self):
        self.lua.execute("""
            widgets.lt_lab_launch.click();step();step(3)
            assert(current_step()=="start")
            active=true;lobby_model.state="SERVERSETUP";step()
            active=false;lobby_model.state="UI";step()
            active=true;lobby_model.state="SERVERSETUP";step()
            active=false;lobby_model.state=0;step()
            assert(current_step()=="start")
            Engine.IsInGame=function()return true end;step();finished("lt_loaded")
        """)

    def test_native_cancel_needs_same_confirmed_lobby(self):
        for change in ('lobby_model.lobby_id="999"', 'lobby_model.leader_id="someone_else"',
                       'lobby_model.all_members[2]={id="502"}', 'display=false',
                       'active=true', 'set_class("LANLobby",false)', 'set_class("LobbyLeaderStart",false)'):
            with self.subTest(change=change):
                self.new_lobby().execute('begin_test();step();active=false;lobby_model.state="UI";'+change+"""
                    step();step(3);assert(current_step()=="start")
                    assert(stops==0 and starts==1 and sent==0)
                """)

    def test_choice_locked_from_create_until_load(self):
        self.lua.execute("""
            Engine.IsInLobby=function()return false end
            assert(not widgets.lt_lab_choice:Disabled())
            widgets.lt_lab_launch.click()
            assert(widgets.lt_lab_choice:Disabled() and widgets.lt_lab_launch:Disabled())
            Engine.IsInLobby=function()return true end
            step()
            assert(widgets.lt_lab_choice:Disabled() and starts==1)
            Engine.IsInGame=function()return true end;step()
            assert(not widgets.lt_lab_choice:Disabled() and not widgets.lt_lab_launch:Disabled())
        """)

    def test_scripted_choice_change_cannot_start_wrong_lobby(self):
        for first,second in [(0,6),(6,2),(1,4)]:
            with self.subTest(first=first,second=second):
                self.new_lobby().execute(f"""
                    Engine.IsInLobby=function()return false end
                    if {first}==6 then
                        lobby_model.game_name="Meepo Arc Warden Mid"
                        lobby_model.all_members[1].team=1
                    end
                    widgets.lt_lab_choice:Set({first});widgets.lt_lab_launch.click()
                    widgets.lt_lab_choice:Set({second})
                    Engine.IsInLobby=function()return true end
                    step();step(30)
                    assert(current_step()=="idle" and starts==0 and sent==1)
                    assert(not widgets.lt_lab_choice:Disabled())
                """)

    def test_choice_unlocks_after_cancel_and_timeout(self):
        self.lua.execute("""
            begin_test();cancel();step()
            assert(widgets.lt_lab_choice:Disabled())
            active=false;lobby_model.state="UI";step()
            assert(not widgets.lt_lab_choice:Disabled())
            Engine.IsInLobby=function()return false end
            widgets.lt_lab_launch.click();assert(widgets.lt_lab_choice:Disabled())
            step(20);assert(not widgets.lt_lab_choice:Disabled())
        """)

    def test_choice_changed_after_play_stops_old_start(self):
        self.lua.execute("""
            begin_test();widgets.lt_lab_choice:Set(6)
            step();step()
            assert(stops==1 and starts==1)
            active=false;lobby_model.state="UI";step()
            finished("lt_cancelled")
        """)

    def test_recovery_without_user_cancel_restarts_once(self):
        self.lua.execute("""
            active=true;lobby_model.state="SERVERSETUP";widgets.lt_lab_launch.click()
            assert(stops==1 and current_step()=="recover")
            active=false;lobby_model.state="UI";step();step()
            assert(starts==1 and stops==1 and current_step()=="start")
        """)

    def test_confirm_only_when_same_lobby_is_idle(self):
        self.lua.execute("""
            begin_test();cancel();cancel();step()
            assert(stops==1 and current_step()=="cancel")
            lobby_model.state="UI";step();assert(current_step()=="cancel")
            active=false;step();finished("lt_cancelled")
            step(60);assert(starts==1 and stops==1 and sent==0)
        """)

    def test_cancel_before_server_setup(self):
        self.lua.execute("""
            begin_test();active=false;lobby_model.state="UI";cancel();step()
            assert(stops==0 and current_step()=="cancel")
            lobby_model.state="SERVERSETUP";active=true;step()
            assert(stops==1)
            lobby_model.state=0;active=false;step();finished("lt_cancelled")
        """)

    def test_recover_never_restarts_after_cancel(self):
        self.lua.execute("""
            active=true;lobby_model.state="SERVERSETUP";widgets.lt_lab_launch.click()
            assert(stops==1 and current_step()=="recover")
            cancel();step();active=false;lobby_model.state="UI";step();step(20)
            finished("lt_cancelled");assert(starts==0 and stops==1 and sent==0)
        """)

    def test_stop_before_joining(self):
        self.lua.execute("""
            Engine.IsInLobby=function()return false end
            widgets.lt_lab_launch.click();assert(sent==1);cancel()
            Engine.IsInLobby=function()return true end
            step(30);finished("lt_auto_stopped")
            assert(starts==0 and stops==0 and sent==1)
        """)

    def test_slot_pending(self):
        self.lua.execute("""
            lobby_model.all_members[1].team=1;widgets.lt_lab_launch.click();assert(sent==1)
            cancel();lobby_model.all_members[1].team=0;step()
            finished("lt_auto_stopped");assert(starts==0 and stops==0)
        """)

    def test_unconfirmed_or_unsafe(self):
        for change in ('lobby_model.lobby_id="999"', 'lobby_model.leader_id="other"', 'lobby_model.lan=false',
            'lobby_model.all_members[2]={id="777"}', 'lobby_model.state="RUN"', 'lobby_model=nil',
            'Engine.CanAcceptMatch=function()return true end', 'show_cancel=false',
            'display=false','active=false','lobby_model.all_members[1].team=1'):
            with self.subTest(change=change):
                self.new_lobby().execute('begin_test();'+change+"""
                    ;cancel();step();step(30)
                    finished("lt_cancel_unknown")
                    assert(stops==0 and starts==1 and sent==0)
                """)

    def test_lost_confirmation(self):
        self.lua.execute("""
            begin_test();cancel();step()
            lobby_model.state="UI";active=false;display=false
            step();step(30);finished("lt_cancel_unknown");assert(stops==1)
        """)

    def test_other_lobby_cannot_confirm(self):
        self.lua.execute("""
            begin_test();cancel();step()
            lobby_model.state="UI";lobby_model.lobby_id="999";active=false
            step();finished("lt_cancel_unknown")
            assert(stops==1 and starts==1)
        """)

    def test_client_rejects_event(self):
        self.lua.execute("""
            begin_test();works=false;cancel();step();step(20)
            finished("lt_cancel_unknown");assert(stops==1 and starts==1)
        """)

    def test_timeout_without_retry(self):
        self.lua.execute("""
            begin_test();cancel();step();step(2);step(30)
            finished("lt_cancel_unknown");assert(stops==1 and starts==1)
        """)

    def test_game_loaded_while_waiting(self):
        self.lua.execute("""
            begin_test();cancel();step()
            Engine.IsInGame=function()return true end;step()
            finished("lt_loaded");assert(starts==1 and stops==1)
        """)

    def test_quick_toggle_stops_pending_start(self):
        self.lua.execute("""
            begin_test();widgets.lt_enable:Set(false);widgets.lt_enable:Set(true)
            step();lobby_model.state="UI";active=false;step();finished("lt_cancelled")
            assert(stops==1 and starts==1)
        """)

    def test_arc_cancel(self):
        self.lua.execute("""
            lobby_model.all_members[1].team=1;lobby_model.game_name="Meepo Arc Warden Mid";widgets.lt_lab_choice:Set(6)
            begin_test();cancel();step()
            lobby_model.state="UI";active=false;step()
            finished("lt_cancelled");assert(stops==1 and starts==1)
        """)


if __name__=="__main__":
    unittest.main(argv=[sys.argv[0]])
