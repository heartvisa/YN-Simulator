--!strict
-- Safe 1.1: the cash safe you put in your house holds your clean cash and your dirty money.
--
-- Stand at a safe placed with Homestead and hold Square (X on an Xbox pad, E on a keyboard).
-- D-pad up and down picks clean cash or dirty money, left and right how much, Square puts it in, Triangle takes it out, Circle closes it.
-- The small safe holds $100,000, the big one $1,000,000, both kinds together. All your safes share what is in them, so
-- moving one, or swapping it for the other, loses nothing. Nothing can take it from there: not dying, not the cops, not
-- a robber. You can carry $20,000 of clean cash, so taking out stops there. Dirty money needs ZoeLife with Dirty Money on, and the ZoeLife that comes with this pack.
--
-- Change a setting and save the file: VISE reloads the script at once.

local SETTINGS = {
	small_holds = 100000,
	big_holds = 1000000,
	reach = 1.9, -- metres from the safe
	pocket = 20000, -- the most clean cash the game lets you carry
	hold_s = 0.35, -- how long Square is held to open it
	amounts = { 100, 1000, 5000, 10000, 50000, 100000 }, -- and then "all of it"
}

local Notes = require("zoe_notes")
local TAG = "safe: "
local FONT = "speed_limit_sign/Roboto-Bold.ttf"
local SMALL, BIG = "0x5B0A420BC93C830C", "0x5C5DD3FBE570FFE9"
-- Homestead's homes and garages: nowhere else is looked at, so a shop's safe stays a shop's safe.
local PLACES: { { number } } = {
	{ -1001.5, 1070.5 }, { -778.7, 1470.7 }, { -6661.0, -263.7 }, { 595.1, 378.9 }, { 537.4, 2288.2 }, { -1444.0, 2986.4 },
	{ -15.9, 3507.9 }, { -1355.2, -727.7 }, { -2668.8, -3226.7 }, { -1958.5, 7047.4 }, { -4578.9, -2939.8 }, { -2585.3, 4244.0 },
	{ -1874.5, -2074.7 }, { -1707.6, 2624.0 }, { -2356.6, -3427.6 }, { -5458.2, 3596.5 }, { -6623.1, 3644.4 }, { -3987.4, -3018.6 },
	{ -2327.9, -5696.8 }, { -1811.3, 442.9 }, { -669.1, 1390.9 }, { -981.1, 1390.6 }, { -1407.9, -702.2 }, { -1361.7, -373.0 },
	{ -1409.3, -1279.4 }, { -2914.9, 4218.9 }, { -2675.0, 4037.9 }, { -340.8, 1706.9 }, { -6826.3, 18.8 }, { 1511.3, 2052.3 },
	{ 1830.1, 1017.7 }, { 1957.7, 866.1 }, { 1651.8, 444.2 },
}
-- Where your safe stood when this was set up: only used when the game can't be asked for it.
local KNOWN: { { number } } = {}
-- The controller, as ZoeLife's helper (drug-inv.asi) answers for any pad.
local PAD: { [string]: number } = { square = 0xC5, triangle = 0xC6, circle = 0xC4, left = 0xCD, right = 0xCE, up = 0xCB, down = 0xCC }
local KEY: { [string]: number } = { square = 0x45, triangle = 0x51, circle = 0x08, left = 0x25, right = 0x27, up = 0x26, down = 0x28 } -- E, Q, Backspace, arrows
-- What the game does not do while the safe is open (the phone, fists, guns, the wheel), but for walking.
local HANDS = {
	0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xE8342FF2, 0x580C4473, 0xF1301666, 0xAC4BD4F1, 0xD9D0E1C0,
	0x8FFC75D6, 0xCEFD9220, 0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0xE30CD707, 0xDE794E3E, 0xDB096B85,
	0x06052D11, 0x7DCA9C75, 0xB73BCA77, 0xF19BE385, 0x9469BE68, 0xCEE12B50, 0xD0842EDF, 0xF78D7337,
	0x7F8D09B8, 0x9959A6F0, 0xF8982F00, 0xF63A17F9, 0x26A18F47, 0x09A92B8B, 0xF6BB7378, 0x424BD2D2,
	0xFEFAB9B4, 0x63A0D258, 0x65D24C98, 0x22E0F7E7, 0x9785CE13, 0x889A626F,
}

local function log(m: string)
	vise.log(string.sub(TAG .. m, 1, 250))
end
local function call(name: string, sig: string, ...: any): (boolean, any, any, any)
	return pcall(vise.native.call :: any, name, sig, ...)
end
local function yes(name: string, sig: string, ...: any): boolean
	local ok, v = call(name, sig, ...)
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
local function dollars(n: number): string
	local s, more = string.format("%d", n), 1
	while more > 0 do
		s, more = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return "$" .. s
end

-- ---- What is in it ----
local function kept(name: string): number
	local v = vise.storage.get(name)
	return if type(v) == "number" and v == v and v > 0 then math.floor(v) else 0
end
local cash = kept("cash") -- dirty
local clean = kept("clean")
local function keep()
	local ok, err = pcall(function()
		vise.storage.set("cash", cash)
		vise.storage.set("clean", clean)
	end)
	if not ok then
		log("could not be saved: " .. tostring(err))
	end
end

-- ---- The safe you stand at ----
type Safe = { x: number, y: number, z: number, big: boolean }
local me: any = nil
local px, py, pz = 0.0, 0.0, 0.0
local at: Safe? = nil
local found_once, told_known = false, false
local open = false
local dirty: number? = nil -- on you, as last read; nil: ZoeLife has not answered
local line, line_till = "", 0.0
local pick = 2
local is_clean = true -- which of the two is picked
local wallet = 0 -- clean cash on you
local waiting = false
local now, since, read_in, hold = 0.0, 0.0, 0.0, 0.0
local ps = true

local function near_a_place(): boolean
	for _, p in PLACES do
		if (p[1] - px) ^ 2 + (p[2] - py) ^ 2 < 90 * 90 then
			return true
		end
	end
	return false
end
local function look_for(model: string): Safe?
	for _, mission in { true, false } do
		local ok, h = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", px, py, pz, SETTINGS.reach + 0.6, model, 0, mission)
		if ok and h ~= nil and vise.native.handle_valid(h) and yes("ENTITY::DOES_ENTITY_EXIST", "h->b", h) then
			local okc, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
			if okc and type(x) == "number" and not (x == 0 and y == 0) then
				return { x = x, y = y, z = z, big = model == BIG }
			end
		end
	end
	return nil
end
local function reach_of(s: Safe): number
	return math.sqrt((s.x - px) ^ 2 + (s.y - py) ^ 2)
end
local function find(): Safe?
	if not near_a_place() then
		return nil
	end
	local best: Safe? = nil
	for _, m in { BIG, SMALL } do
		local s = look_for(m)
		if s ~= nil and reach_of(s) <= SETTINGS.reach and math.abs(s.z - pz) < 2.2 and (best == nil or reach_of(s) < reach_of(best)) then
			best = s
		end
	end
	if best ~= nil then
		if not found_once then
			found_once = true
			log(string.format("found a %s safe at %.1f %.1f %.1f", if best.big then "big" else "small", best.x, best.y, best.z))
		end
		return best
	end
	if not found_once then
		for _, k in KNOWN do
			local s = { x = k[1], y = k[2], z = k[3], big = k[4] == 1 }
			if reach_of(s) <= SETTINGS.reach and math.abs(s.z - pz) < 2.2 then
				if not told_known then
					told_known = true
					log("the game did not name the safe: using where it was set up")
				end
				return s
			end
		end
	end
	return nil
end

-- ---- Buttons ----
local was: { [string]: boolean } = {}
local edge: { [string]: boolean } = {}
local down: { [string]: boolean } = {}
local function is_down(vk: number): boolean
	local ok, v = pcall(vise.input.is_key_down :: any, vk)
	return ok and v == true
end
local function buttons()
	for name, vk in PAD do
		local pad = is_down(vk)
		local key = not pad and is_down(KEY[name])
		if pad or key then
			ps = pad
		end
		local d = pad or key
		edge[name] = d and not was[name]
		was[name] = d
		down[name] = d
	end
end
local function phone_out(): boolean
	local g = (vise :: any).gameui
	local ok, v = pcall(function()
		return g.phone.is_open()
	end)
	return ok and v == true
end

-- ---- In and out ----
local function tell(m: string)
	line, line_till = m, now + 4
end
local function holds(): number
	local s = at
	return if s ~= nil and s.big then SETTINGS.big_holds else SETTINGS.small_holds
end
local WALLET = 0x96F2DE61
local function pocket(change: number): number?
	local ok, v = call("VISE::_ADD_CASH", "u32,i64->i64", WALLET, change)
	local n = if ok then tonumber(v) else nil
	return if n ~= nil and n >= 0 then n else nil
end
local function read()
	read_in = 2
	wallet = pocket(0) or 0
	Notes.read(function(n: number?)
		if n ~= nil and dirty == nil then
			log("ZoeLife answers: $" .. n .. " of dirty money on you, $" .. cash .. " in the safe")
		end
		dirty = n
	end)
end
local function amount(have: number): number
	local a = SETTINGS.amounts[pick]
	return if a == nil then have else math.min(a, have)
end
local function put_in()
	local room = holds() - cash - clean
	if dirty == nil then
		return tell("ZoeLife isn't answering. Try again.")
	elseif dirty <= 0 then
		return tell("You got no dirty money on you.")
	elseif room <= 0 then
		return tell("It's full.")
	end
	waiting = true
	Notes.take(math.min(amount(dirty :: number), room), function(n: number?)
		waiting = false
		if n == nil then
			return tell("ZoeLife isn't answering. Nothing moved.")
		end
		cash += n
		keep()
		log("put in $" .. n .. ", $" .. cash .. " in it now")
		tell("Put in " .. dollars(n) .. ".")
		read()
	end)
end
local function take_out()
	if cash <= 0 then
		return tell("No dirty money in it.")
	end
	local n = math.min(amount(cash), Notes.ALL)
	waiting = true
	-- Out of the safe first: whatever happens, it is never in both.
	cash -= n
	keep()
	Notes.add(n, function(got: number?)
		waiting = false
		if got == nil then
			cash += n
			keep()
			return tell("ZoeLife isn't answering. Nothing moved.")
		end
		log("took out $" .. n .. ", $" .. cash .. " in it now")
		tell("Took out " .. dollars(n) .. ".")
		read()
	end)
end

-- Clean cash answers at once. What moved is what the wallet says moved.
local function clean_in()
	local before = pocket(0)
	local room = holds() - cash - clean
	if before == nil then
		return tell("The game isn't answering. Nothing moved.")
	elseif before <= 0 then
		return tell("You got no clean cash on you.")
	elseif room <= 0 then
		return tell("It's full.")
	end
	pocket(-math.min(amount(before), room))
	local n = before - (pocket(0) or before)
	if n <= 0 then
		return tell("The game isn't answering. Nothing moved.")
	end
	clean += n
	keep()
	log("put in $" .. n .. " clean, $" .. clean .. " clean in it now")
	tell("Put in " .. dollars(n) .. ".")
	wallet = before - n
end
local function clean_out()
	local before = pocket(0)
	if clean <= 0 then
		return tell("No clean cash in it.")
	elseif before == nil then
		return tell("The game isn't answering. Nothing moved.")
	end
	local n = math.min(amount(clean), SETTINGS.pocket - before)
	if n <= 0 then
		return tell("Your pockets are full. " .. dollars(SETTINGS.pocket) .. " is the most.")
	end
	pocket(n)
	local got = math.min((pocket(0) or before) - before, clean)
	if got <= 0 then
		return tell("The game isn't answering. Nothing moved.")
	end
	clean -= got
	keep()
	log("took out $" .. got .. " clean, $" .. clean .. " clean in it now")
	tell("Took out " .. dollars(got) .. ".")
	wallet = before + got
end

vise.on_tick(function(dt: number)
	now += dt
	if not vise.native.available() then
		return
	end
	since += dt
	if since >= (if open then 0.2 else 0.4) then
		since = 0
		local ok, p = call("PLAYER::PLAYER_PED_ID", "->h")
		if not ok or p == nil or not vise.native.handle_valid(p) then
			at, open = nil, false
			return
		end
		me = p
		local okp, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
		if not okp or type(x) ~= "number" then
			return
		end
		px, py, pz = x, y, z
		local before = at
		at = if yes("ENTITY::IS_ENTITY_DEAD", "h->b", p) or phone_out() then nil else find()
		if at == nil then
			open = false
		elseif before == nil then
			read()
		end
	end
	if me == nil or not vise.native.handle_valid(me) then
		return
	end
	Notes.tick(dt, me)
	if at == nil then
		hold = 0
		return
	end
	buttons()
	read_in -= dt
	if read_in <= 0 and not waiting and not Notes.busy() then
		read()
	end
	if not open then
		hold = if down.square then hold + dt else 0
		if hold >= SETTINGS.hold_s then
			open, hold, line = true, -1000, ""
		end
		return
	end
	if not down.square then
		hold = 0
	end
	for _, id in HANDS do
		call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, id, false)
	end
	if edge.circle then
		open = false
		hold = -1000
	elseif edge.left then
		pick = (pick - 2) % (#SETTINGS.amounts + 1) + 1
	elseif edge.right then
		pick = pick % (#SETTINGS.amounts + 1) + 1
	elseif waiting then
		return
	elseif edge.up or edge.down then
		is_clean, line = not is_clean, ""
	elseif edge.square then
		if is_clean then clean_in() else put_in() end
	elseif edge.triangle then
		if is_clean then clean_out() else take_out() end
	end
end)

-- ---- On the screen ----
local function font(px_: number)
	return vise.ui.load_font(FONT, math.clamp(math.round(px_), 6, 128))
end
vise.ui.on_hud(function()
	if at == nil then
		return
	end
	local sw, sh = vise.ui.viewport_size()
	if sw <= 0 or sh <= 0 then
		return
	end
	local k = sh / 1080
	if not open then
		local f = font(24 * k)
		local text = (if ps then "Hold SQUARE" else "Hold E") .. "   SAFE"
		local tw, th = vise.ui.measure_text(text, f)
		local x, y = (sw - tw) / 2, sh * 0.80
		vise.ui.draw_rect(x - 16 * k, y - 9 * k, tw + 32 * k, th + 18 * k, 0.04, 0.04, 0.06, 0.82, 8 * k)
		vise.ui.draw_text(x, y, text, 1, 1, 1, 1, f)
		return
	end
	local w, h = 500 * k, 300 * k
	local x, y = (sw - w) / 2, sh * 0.80 - h
	vise.ui.draw_rect(x, y, w, h, 0.04, 0.04, 0.06, 0.90, 14 * k)
	local big, mid, small = font(30 * k), font(24 * k), font(19 * k)
	local function row(dy: number, left: string, right: string, r: number, g: number, b: number)
		vise.ui.draw_text(x + 24 * k, y + dy * k, left, 0.72, 0.73, 0.78, 1, mid)
		local tw = vise.ui.measure_text(right, mid)
		vise.ui.draw_text(x + w - 24 * k - tw, y + dy * k, right, r, g, b, 1, mid)
	end
	local s = at :: Safe
	vise.ui.draw_text(x + 24 * k, y + 18 * k, if s.big then "Big safe" else "Safe", 1, 1, 1, 1, big)
	local room = dollars(cash + clean) .. " / " .. dollars(holds())
	local rw = vise.ui.measure_text(room, small)
	vise.ui.draw_text(x + w - 24 * k - rw, y + 26 * k, room, 0.72, 0.73, 0.78, 1, small)
	local function column(right: number, dy: number, text: string, r: number, g: number, b: number, f: any)
		vise.ui.draw_text(x + w - right * k - vise.ui.measure_text(text, f), y + dy * k, text, r, g, b, 1, f)
	end
	column(170, 62, "On you", 0.72, 0.73, 0.78, small)
	column(24, 62, "In the safe", 0.72, 0.73, 0.78, small)
	vise.ui.draw_rect(x + 12 * k, y + (if is_clean then 84 else 118) * k, w - 24 * k, 34 * k, 1, 1, 1, 0.12, 8 * k)
	vise.ui.draw_text(x + 24 * k, y + 88 * k, "Clean cash", 0.45, 0.86, 0.55, 1, mid)
	column(170, 88, dollars(wallet), 1, 1, 1, mid)
	column(24, 88, dollars(clean), 1, 1, 1, mid)
	vise.ui.draw_text(x + 24 * k, y + 122 * k, "Dirty money", 0.96, 0.78, 0.40, 1, mid)
	column(170, 122, if dirty ~= nil then dollars(dirty) else "...", 1, 1, 1, mid)
	column(24, 122, dollars(cash), 1, 1, 1, mid)
	local a = SETTINGS.amounts[pick]
	row(162, "Amount", "<  " .. (if a ~= nil then dollars(a) else "All of it") .. "  >", 1, 1, 1)
	vise.ui.draw_text(x + 24 * k, y + 202 * k, if ps then "SQUARE put in     TRIANGLE take out     CIRCLE close" else "E put in     Q take out     Backspace close", 1, 1, 1, 1, small)
	vise.ui.draw_text(x + 24 * k, y + 229 * k, if ps then "D-PAD up/down clean or dirty, left/right amount" else "Arrows up/down clean or dirty, left/right amount", 0.72, 0.73, 0.78, 1, small)
	if now < line_till and line ~= "" then
		vise.ui.draw_text(x + 24 * k, y + 262 * k, line, 1, 1, 1, 1, small)
	end
end)

vise.on_unload(function()
	Notes.drop()
end)

log("Safe 1.1 loaded, $" .. cash .. " dirty and $" .. clean .. " clean in it")
