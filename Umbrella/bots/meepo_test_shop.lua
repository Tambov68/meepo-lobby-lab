local config = require(GetScriptDirectory() .. "/meepo_test_config")
local pending = {}
local shop = {}

function shop.request(message)
	local key = type(message) == "string" and message:match("^!meepogear ([a-z]+)$")
	if not key or (key ~= "all" and not config.loadouts[key]) then return false end
	for id in pairs(config.loadouts) do
		if key == "all" or key == id then
			pending[id] = {limit=GameTime()+240, next=GameTime()}
		end
	end
	return true
end

local function collect(name, owned, stash, needs, depth)
	if not name or name == "" or depth > 10 then return end
	if (owned[name] or 0) > 0 then
		owned[name] = owned[name] - 1
		return
	end
	if stash[name] then return true end
	local options = GetItemComponents(name)
	local parts = options and options[1]
	if name == "item_power_treads" then parts = {"item_boots","item_belt_of_strength","item_gloves"} end
	if not parts or #parts == 0 then
		needs[#needs+1] = name
		return
	end
	for _, part in ipairs(parts) do
		if part ~= name and collect(part, owned, stash, needs, depth+1) then return true end
	end
end

function shop.tick(bot, id)
	local state = pending[id]
	if not state or not bot then return end
	local now = GameTime()
	if now >= state.limit then pending[id] = nil return end
	if not bot:IsAlive() or bot:IsIllusion() or bot:HasModifier("modifier_arc_warden_tempest_double") then return end
	if now < state.next then return true end
	state.next = now + 0.13
	local owned, positions, free, stash = {}, {}, 9, {}
	for i=0,14 do
		local item = bot:GetItemInSlot(i)
		if item then
			local name = item:GetName()
			if i < 9 then
				owned[name] = (owned[name] or 0) + 1
				positions[name] = positions[name] or i
				free = free-1
			else
				stash[name] = true
			end
		end
	end
	local team = bot:GetTeam()
	local function travel(secret)
		local dest
		if secret then
			local a,b = GetShopLocation(team, SHOP_SECRET),GetShopLocation(team, SHOP_SECRET2)
			dest = GetUnitToLocationDistance(bot,a) < GetUnitToLocationDistance(bot,b) and a or b
		else
			dest = team == TEAM_DIRE and Vector(7050,6500,256) or Vector(-7200,-6650,256)
		end
		bot:Action_MoveToLocation(dest)
		state.next = now + 0.45
		return true
	end
	local kit = config.loadouts[id]
	local desired={}
	for _,name in ipairs(kit) do desired[name]=true end
	for _,name in ipairs(kit) do
		local slot = positions[name]
		if slot and slot >= 6 and slot < 9 then
			local replace
			for i=0,5 do
				local active=bot:GetItemInSlot(i)
				if not active then replace=i break end
				if not desired[active:GetName()] or positions[active:GetName()]~=i then replace=i end
			end
			if replace then
				bot:ActionImmediate_SwapItems(slot,replace)
				state.next=now+0.45
				return true
			end
		end
	end
	local first, needs = nil, {}
	for _,name in ipairs(kit) do
		if not positions[name] then
			first = first or name
			if collect(name,owned,stash,needs,0) then return travel(false) end
		end
	end
	if not first then pending[id] = nil return end
	local nextpart = needs[1]
	if not nextpart then return true end
	local near = bot:DistanceFromSecretShop() == 0
	if near and free > 3 then
		for _,part in ipairs(needs) do
			if IsItemPurchasedFromSecretShop(part) then nextpart=part break end
		end
	end
	if IsItemPurchasedFromSecretShop(nextpart) then
		if not near then return travel(true) end
	elseif bot:DistanceFromFountain() > 900 then
		return travel(false)
	end
	local result = bot:ActionImmediate_PurchaseItem(nextpart)
	if result ~= PURCHASE_ITEM_SUCCESS and state.failed ~= nextpart then
		state.failed = nextpart
		print("[MeepoBotTests] " .. id .. " " .. nextpart .. " result=" .. tostring(result))
	end
	return true
end
return shop
