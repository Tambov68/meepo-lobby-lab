"""Run the Dota bot shop against simulated inventory slots and shop orders."""
from pathlib import Path
import sys
import unittest

from lupa.lua54 import LuaRuntime


BOTS = Path(__file__).resolve().parents[1] / "bots"
SHOP = Path(sys.argv[2]) if len(sys.argv) > 2 else BOTS / "meepo_test_shop.lua"
CONFIG = SHOP.with_name("meepo_test_config.lua")
if not CONFIG.exists():
    CONFIG = BOTS / "meepo_test_config.lua"

FIXTURE = r"""
local now, bag, orders = 100, {}, {}
TEAM_DIRE=3
PURCHASE_ITEM_SUCCESS=0
function GameTime() return now end
function Vector(x,y,z) return {x=x,y=y,z=z} end
function IsItemPurchasedFromSecretShop() return false end
function GetItemComponents(item)
    if item=="item_travel_boots" then return {{"item_boots","item_recipe_travel_boots"}} end
end
local bot={}
function bot:IsAlive() return true end
function bot:IsIllusion() return false end
function bot:HasModifier() return false end
function bot:GetTeam() return TEAM_DIRE end
function bot:GetItemInSlot(i)
    local name=bag[i]
    if name then return {GetName=function()return name end} end
end
function bot:DistanceFromSecretShop() return 900 end
function bot:DistanceFromFountain() return 0 end
function bot:Action_MoveToLocation(p)
    assert(p.x==7050 and p.y==6500)
    orders[#orders+1]="home"
end
function bot:ActionImmediate_PurchaseItem(name)
    orders[#orders+1]=name
    return PURCHASE_ITEM_SUCCESS
end
function bot:ActionImmediate_SwapItems(a,b)
    bag[a],bag[b]=bag[b],bag[a]
    orders[#orders+1]="swap"
end
local function tick()
    now=now+1
    return shop.tick(bot,"lina")
end
for i,name in ipairs(config.loadouts.lina) do bag[i-1]=name end
assert(shop.request("!meepogear lina"))
"""


class ShopTests(unittest.TestCase):
    def run_case(self, case):
        lua = LuaRuntime()
        lua.globals().config = lua.execute(CONFIG.read_text(encoding="utf-8-sig"))
        lua.execute('function GetScriptDirectory()return "bots" end; package.loaded["bots/meepo_test_config"]=config')
        lua.globals().shop = lua.execute(SHOP.read_text(encoding="utf-8-sig"))
        lua.execute(FIXTURE + case)

    def test_complete_kit_ignores_stash_on_repeat(self):
        self.run_case("""
            bag[9]="item_branches"
            assert(not tick() and #orders==0)
            bag[14]="item_blink"
            assert(shop.request("!meepogear all"))
            assert(not tick() and #orders==0)
        """)

    def test_incomplete_kit_buys_missing_item_with_unrelated_stash(self):
        self.run_case("""
            bag[3]=nil
            bag[9]="item_branches"
            assert(tick() and orders[1]=="item_blink")
            bag[3]="item_blink"
            assert(not tick() and #orders==1)
        """)

    def test_needed_stashed_item_is_retrieved(self):
        self.run_case("""
            bag[14],bag[3]=bag[3],nil
            bag[9]="item_branches"
            assert(tick() and orders[1]=="home")
            bag[3],bag[14]=bag[14],nil
            assert(not tick() and #orders==1)
        """)

    def test_needed_stashed_component_is_retrieved_before_purchase(self):
        self.run_case("""
            bag[0]=nil
            bag[10]="item_recipe_travel_boots"
            assert(tick() and orders[1]=="home")
            bag[6],bag[10]=bag[10],nil
            assert(tick() and orders[2]=="item_boots")
        """)

    def test_spare_component_in_stash_is_not_needed(self):
        self.run_case("""
            bag[0]="item_boots"
            bag[12]="item_boots"
            assert(tick() and orders[1]=="item_recipe_travel_boots")
        """)

    def test_backpack_swap_precedes_stash_trip(self):
        self.run_case("""
            bag[8],bag[3]=bag[3],nil
            bag[9]="item_blink"
            assert(tick() and orders[1]=="swap" and bag[3]=="item_blink")
            assert(not tick() and #orders==1)
        """)


if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]])
