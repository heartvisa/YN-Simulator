--!strict
-- Real Consequences 0.5: going down costs you.
--
-- Die: all of your cash, your dirty money and the guns on you are gone, and the hospital
-- bills your bank (Buckme). What the bank can't cover you owe, and it is taken
-- out of the next money that lands there. Get arrested: the cash, the dirty money and the guns.
-- No buttons, nothing on the screen but a message when it happens. Off in
-- missions. A stash is never touched.
--
-- Change a setting and save the file: VISE reloads the script at once.

local SETTINGS = {
	-- The part of your pocket cash you lose (1 = all of it, 0.75 = three quarters).
	lose_when_dead = 1,
	lose_when_arrested = 1,
	-- This much is always left in your pocket.
	always_keep = 0,
	-- All of your dirty money (ZoeLife) too. What is in your safe stays.
	lose_dirty = true,
	-- Lose the handguns and long guns on you (false = keep them).
	lose_guns = true,
	-- The hospital bill: this much, plus this part of what is in your bank.
	-- Both 0 = no bill.
	bill_base = 10000,
	bill_bank_share = 0.10,
	-- Nothing is taken in a mission, or for this many seconds after one.
	mission_grace_s = 30,
}

local Notes = require("zoe_notes")
local TAG = "broke_mode: "
local WALLET = 0x96F2DE61
local BANK = 0x545AA73A
local POLL_S = 0.25
local ALIVE_S = 5 -- on your feet this long before it can happen again

local function log(m: string)
	vise.log(string.sub(TAG .. m, 1, 250))
end
local function call(name: string, sig: string, ...: any): (boolean, any)
	return pcall(vise.native.call :: any, name, sig, ...)
end
local function yes(name: string, sig: string, ...: any): boolean
	local ok, v = call(name, sig, ...)
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
local function money(bucket: number, change: number): number
	local ok, v = call("VISE::_ADD_CASH", "u32,i64->i64", bucket, change)
	local n = if ok then tonumber(v) else nil
	return if n ~= nil then n else -1
end
local function dollars(n: number): string
	local s = string.format("%d", n)
	local more = 1
	while more > 0 do
		s, more = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return "$" .. s
end

-- Told once you are back on your feet, not under the WASTED screen, one at a time.
local tells: { { string } } = {}
local tell_in = 0.0
local function tell(title: string, body: string)
	table.insert(tells, { title, body })
end

-- ---- What you owe the hospital, kept for each character ----
local debts: { [string]: number } = {}
do
	local kept = vise.storage.get("debts")
	if type(kept) == "table" then
		for who, n in kept :: any do
			if type(who) == "string" and type(n) == "number" and n > 0 then
				debts[who] = n
			end
		end
	end
end
local function who(): string?
	local ok, hash = call("PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)
	local n = if ok then tonumber(hash) else nil
	return if n ~= nil and n ~= 0 then string.format("%08x", n) else nil
end
local function set_debt(name: string, n: number)
	debts[name] = if n > 0 then n else nil
	vise.storage.set("debts", debts :: any)
end
-- Takes up to this much from the bank; returns what really left it.
local function from_bank(want: number): number
	local have = money(BANK, 0)
	if have <= 0 or want <= 0 then
		return 0
	end
	money(BANK, -math.min(have, want))
	local left = money(BANK, 0)
	return if left >= 0 and left < have then have - left else 0
end
local function hospital()
	local have, name = money(BANK, 0), who()
	if have < 0 or name == nil then
		log("the bank could not be read: no hospital bill")
		return
	end
	local bill = math.floor((SETTINGS.bill_base + have * SETTINGS.bill_bank_share) / 50) * 50
	if bill <= 0 then
		return
	end
	local paid = from_bank(bill)
	local owed = (debts[name] or 0) + bill - paid
	set_debt(name, owed)
	log(string.format("hospital: $%d, $%d of it from the bank ($%d before), owed now $%d", bill, paid, have, owed))
	tell("HOSPITAL BILL", dollars(bill) .. (if paid > 0 then ". " .. dollars(paid) .. " came out of your Buckme." else ".")
		.. (if owed > 0 then " You owe " .. dollars(owed) .. ". It comes out of your Buckme when you get paid." else ""))
end
local function collect()
	local name = who()
	local owed = if name ~= nil then debts[name] else nil
	if name == nil or owed == nil then
		return
	end
	local paid = from_bank(owed)
	if paid > 0 then
		set_debt(name, owed - paid)
		log(string.format("hospital debt: took $%d, owed now $%d", paid, owed - paid))
		tell("HOSPITAL", "They took " .. dollars(paid) .. " out of your Buckme. "
			.. (if owed > paid then "You still owe " .. dollars(owed - paid) .. "." else "You're paid up."))
	end
end

-- The call VISE Menu's "Remove All Weapons" uses: 2 is handguns, 3 long guns.
-- Its class 1 (tools and the like) is left alone.
local function take_guns(me: any)
	local a = call("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", me, 2, 0)
	local b = call("WEAPON::_REMOVE_ALL_PED_WEAPONS_OF_CATEGORY", "h,i32,u32->", me, 3, 0)
	log("took the guns on you: handguns " .. tostring(a) .. ", long guns " .. tostring(b))
end

local function take(share: number, title: string, words: string)
	local have = money(WALLET, 0)
	if have < 0 then
		log("the wallet could not be read: nothing taken")
		return
	end
	local lose = math.floor(math.max((have - SETTINGS.always_keep) * share, 0))
	if lose < 1 then
		log(string.format("%s with $%d on you: nothing taken", title, have))
		return
	end
	log(string.format("%s with $%d on you: taking $%d", title, have, lose))
	money(WALLET, -lose)
	local left = money(WALLET, 0)
	log(string.format("now $%d on you", left))
	if left >= 0 and left < have then
		tell(title, words .. " " .. dollars(have - left) .. ".")
	end
end

-- Once you are back up: ZoeLife answers then.
local function take_dirty(tries: number)
	Notes.take(Notes.ALL, function(n: number?)
		if n == nil then
			if tries < 12 then
				take_dirty(tries + 1)
			else
				log("ZoeLife did not answer: dirty money left alone")
			end
			return
		end
		log("took $" .. n .. " of dirty money")
		if n > 0 then
			tell("DIRTY MONEY", dollars(n) .. " of dirty money gone with it.")
		end
	end)
end

local since, alive, down = 0.0, 0.0, true -- "down" until you are first seen on your feet
local check_in = 0.0
local went: string? = nil -- how you went down, settled once you are back up
local collect_in = 0.0
local safe_s = 0.0 -- above 0 in a mission and shortly after it
local in_mission: boolean? = nil
local mission_since = 0.0
local function look_for_mission()
	local ok, v = call("VISE::_IS_MISSION_ACTIVE", "->b")
	local now = ok and (v == true or (type(v) == "number" and v ~= 0))
	if not ok and in_mission == nil then
		log("can't tell when you are in a mission: " .. tostring(v))
	end
	if now then
		safe_s = SETTINGS.mission_grace_s
	end
	if now ~= in_mission then
		in_mission = now
		log(if now then "in a mission: off" else "not in a mission: on")
	end
end
local body: any = nil
vise.on_tick(function(dt: number)
	since += dt
	if body ~= nil and vise.native.available() and vise.native.handle_valid(body) then
		Notes.tick(dt, body)
	end
	if since < POLL_S then
		return
	end
	local step = since
	since = 0
	if not vise.native.available() then
		return
	end
	safe_s = math.max(0, safe_s - step)
	mission_since += step
	if mission_since >= 1 or in_mission == nil then
		mission_since = 0
		look_for_mission()
	end
	local ok, me = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok or me == nil or not vise.native.handle_valid(me) then
		alive = 0
		return
	end
	local dead = yes("ENTITY::IS_ENTITY_DEAD", "h->b", me)
	local held = not dead and yes("PLAYER::IS_PLAYER_BEING_ARRESTED", "h,b->b", me, true)
	if dead or held then
		alive = 0
		if not down then
			down = true
			look_for_mission()
			check_in = 20
			if safe_s > 0 then
				log("went down in a mission: nothing taken")
			elseif dead then
				went = "dead"
				take(SETTINGS.lose_when_dead, "ROBBED", "Somebody ran your pockets while you were down. You lost")
			else
				went = "busted"
				take(SETTINGS.lose_when_arrested, "BUSTED", "The cops took your cash. You lost")
			end
		end
		return
	end
	alive += step
	body = me
	if down and alive >= ALIVE_S then
		down = false
		local how = went
		went = nil
		if how ~= nil and safe_s <= 0 then
			if SETTINGS.lose_dirty then
				take_dirty(0)
			end
			if SETTINGS.lose_guns then
				log("taking guns")
				take_guns(me)
				tell("NO GUNS", if how == "dead" then "Whatever guns you had on you are gone." else "The cops kept the guns you had on you.")
			end
			if how == "dead" then
				log("making the bill")
				hospital()
			end
		end
	end
	if not down and safe_s <= 0 then
		collect_in -= step
		if collect_in <= 0 then
			collect_in = 5
			collect()
		end
	end
	tell_in -= step
	if not down and tell_in <= 0 and #tells > 0 then
		tell_in = 8
		local t = table.remove(tells, 1) :: { string }
		local shown = pcall(vise.gameui.notice :: any, "card", t[1], t[2], nil, 7)
		log(t[1] .. ": " .. t[2] .. (if shown then "" else " (could not be shown)"))
	end
	-- Only for the log: shows whether the game took something of its own too.
	if check_in > 0 then
		check_in -= step
		if check_in <= 0 then
			log(string.format("20 s back on your feet: $%d on you", money(WALLET, 0)))
		end
	end
end)

vise.on_unload(function()
	Notes.drop()
end)

log("Real Consequences 0.5 loaded")
