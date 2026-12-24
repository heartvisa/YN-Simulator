--!nocheck
-- Beef: the Opps app, on the screen of the phone in your hand (beef_screen), in the game's own
-- font. Pages are drawn 618 wide and 1080 high.
local UI = require("ui_kit")
local B = require("beef_base")
local K = require("beef_book")
local S = require("beef_scene")
local D = require("beef_drop")
local J = require("beef_jobs")
local W = require("beef_war")
local X = require("beef_screen")
local Z = require("beef_zoe")
local Draw, Input = UI.draw, UI.input
local A = { open = false, testing = true, ps = true, tests = {}, sets = {}, tile = nil, busy = nil }

local PW, PH = 618, 1080
local PAD_X = 26
local WHITE, GREY, DIM = { 246, 246, 250, 1 }, { 176, 178, 192, 1 }, { 120, 122, 138, 1 }
local RED, GREEN, GOLD, ROSE = { 244, 84, 74, 1 }, { 104, 212, 128, 1 }, { 244, 194, 92, 1 }, { 255, 208, 202, 1 }

-- The controls the phone under it and the menus listen to: off while the app is up, so the
-- presses are the app's alone (the kit then reads the controller itself).
local PHONE_KEYS = { 0x911CB09E, 0x0DC15ADD, 0x6319DB71, 0x4403F97F, 0xB1DA5574, 0x05CA7C52, 0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4,
	0x65F9EC5B, 0x82A9B758, 0xDEB34313, 0x43DBF61F, 0x37933367, 0xC7B5340A, 0x308588E6, 0x22A3B800, 0x156F7119, 0xFBD7B3E6,
	0xA4DB0458, 0x6DB8C62F, 0xD596CFB0, 0x771D6E13, 0x7C0162C0 }
local held_back = 0.0

-- Reading the controller with those off. The game's own reads go quiet for a control that is
-- off, and VISE's pad read only knows Xbox pads, so the buttons come from ZoeLife's helper
-- (drug-inv.asi), which answers Windows' gamepad key codes for any pad, a DualSense too.
-- Until it has shown one press here nothing of the phone's is switched off: then the phone
-- moves along underneath, but the app always listens and always closes.
local PAD = { accept = 0xC3, back = 0xC4, alt = 0xC5, extra = 0xC6, tab_right = 0xC7, tab_left = 0xC8,
	up = 0xCB, down = 0xCC, left = 0xCD, right = 0xCE }
local proven, warned = false, false
local function pad_key(action)
	local ok, v = pcall(vise.input.is_key_down, PAD[action])
	if ok and v == true then
		if not proven then
			proven = true
			B.log("the controller is read (" .. action .. ")")
		end
		return true
	end
	return false
end
-- What the game does not do while the app is up: all the kit switches off, but for walking.
local HANDS = {
	0x4CF871D0, 0x0F39B3D4, 0x972F8D1E, 0xE8342FF2, 0x580C4473, 0xF1301666, 0xAC4BD4F1, 0xD9D0E1C0,
	0x8FFC75D6, 0xCEFD9220, 0x07CE1E61, 0xF84FA74F, 0xB2F377E8, 0xE30CD707, 0xDE794E3E, 0xDB096B85,
	0x06052D11, 0x7DCA9C75, 0xB73BCA77, 0xF19BE385, 0x9469BE68, 0xCEE12B50, 0xD0842EDF, 0xF78D7337,
	0x7F8D09B8, 0x9959A6F0, 0xF8982F00, 0xF63A17F9, 0x26A18F47, 0x09A92B8B, 0xF6BB7378, 0x424BD2D2,
	0xFEFAB9B4, 0x63A0D258, 0x65D24C98, 0x22E0F7E7, 0x9785CE13, 0x889A626F,
}
local function hands_off()
	for _, id in HANDS do
		pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, id, false)
	end
end
local ARROWS = { up = true, down = true, left = true, right = true }
local kit_use = Input.use_game_controls
Input.use_game_controls = function(held, block)
	local mine = {}
	for k, f in held do
		mine[k] = f
	end
	for action in PAD do
		local game = held[action]
		mine[action] = function()
			-- The game's own up and down are the left stick too, and that one is for walking.
			return pad_key(action) or (game ~= nil and not (proven and ARROWS[action]) and game() == true)
		end
	end
	kit_use(mine, if block ~= nil then hands_off else nil)
end
-- The keyboard: arrows (WASD walks), Enter or Shift (the phone's own Select), Backspace or R (its Exit).
Input.bind("up", { "UP" })
Input.bind("down", { "DOWN" })
Input.bind("left", { "LEFT" })
Input.bind("right", { "RIGHT" })
Input.bind("accept", { "RETURN", "SHIFT" })
Input.bind("back", { "BACK", "R" })
local function phone_out()
	local g = vise.gameui
	if type(g) ~= "table" or type(g.phone) ~= "table" or type(g.phone.is_open) ~= "function" then
		return false
	end
	local ok, v = pcall(g.phone.is_open)
	return ok and v == true
end
local with_phone, away_t = false, 0.0

local page, at, sel = "home", nil, 1
local note, note_t = nil, 0.0
local level = 1 -- the test page's
local pay_said = nil
local gang = nil -- the one whose page is open

local function tell(s)
	note, note_t = s, 5
end
local function go(p, o)
	page, at, sel, pay_said = p, o, 1, nil
	note = nil
end
local function left(s)
	s = math.max(0, s)
	if s < 90 then
		return "1 min"
	elseif s < 5400 then
		return string.format("%d min", math.ceil(s / 60))
	end
	return string.format("%.1f h", s / 3600)
end
local function ago(t)
	local s = K.played - t
	if s < 120 then
		return "just now"
	end
	return left(s) .. " ago"
end
local function state_of(o)
	if o.back > K.played then
		return if o.doc then "Gang doctor" else "Hospital", GREY
	elseif S.sliding_on(o) then
		return "Sliding", GOLD
	elseif o.rest > K.played then
		return "Laying low", GREY
	end
	return "Outside", RED
end

-- ---- What can be picked on each page -------
local STATE = { cool = { "COOL", GREEN }, tension = { "TENSION", GOLD }, war = { "WAR", RED }, done = { "MARINATING", GREY } }
local function on_something()
	return J.at ~= nil or (A.busy ~= nil and A.busy())
end
local function rows()
	local r = {}
	local function add(icon, label, fn, value, color)
		local e = { icon = icon, label = label, fn = fn, value = value, color = color }
		table.insert(r, e)
		return e
	end
	if page == "home" then
		for _, o in K.opps do
			table.insert(r, { opp = o, fn = function()
				go("id", o)
			end })
		end
		if S.at ~= nil and S.at.kind == "slide" then
			add("dead", "Call the slide off", function()
				S.call_off("you called it off")
				tell("Slide's off.")
			end, nil, GOLD)
		end
		if W.at ~= nil and W.at.kind == "block" then
			add("dead", "Call it off", function()
				W.call_off("you called it off")
				tell("That's off.")
			end, nil, GOLD)
		end
		if J.at ~= nil then
			add("dead", "Call it off", function()
				J.stop("you called it off")
				tell("That's off.")
			end, nil, GOLD)
		elseif S.at == nil then
			add("bag", "Hit up Boobie", function()
				go("jobs")
			end, "jobs")
		end
		local worst, n = nil, 0
		for _, g in W.names do
			local s = W.gangs[g].state
			if s == "war" then
				n += 1
				worst = "war"
			elseif s == "tension" and worst == nil then
				worst = "tension"
			end
		end
		add("flag", "Gangs", function()
			go("gangs")
		end, if n > 0 then n .. " at war" elseif worst then "tension" else "all cool", if n > 0 then RED elseif worst then GOLD else nil)
		add("gear", "Settings", function()
			go("set")
		end)
		if A.testing then
			add("flask", "Test page", function()
				go("test")
			end)
		end
	elseif page == "id" then
		local o = at
		if not K.out(o) then
			add("cross", "Get his drop", nil, if o.doc then "with his doctor" else "in the hospital")
		elseif S.sliding_on(o) then
			add("dead", "Call the slide off", function()
				S.call_off("you called it off")
				tell("Slide's off.")
			end, nil, GOLD)
		elseif D.good(o) == nil then
			add("pin", "Get his drop", function()
				go("drop", o)
			end)
		else
			add("target", "Slide", function()
				if B.story then
					return tell("Not in a mission.")
				elseif on_something() then
					return tell("Finish what you doing first.")
				elseif S.at ~= nil and S.at.kind ~= "slide" then
					return tell("Not right now. Look around!")
				elseif S.at ~= nil then
					S.call_off("somebody else first")
				end
				D.stop_press()
				local where = S.slide(o, o.drop)
				tell(where .. ", " .. B.way_to(S.at.cx, S.at.cy) .. ".")
				B.say("SLIDE", "Follow your GPS. He's in the circle.", 7)
			end, "good for " .. D.wait(o.drop.till), RED)
		end
		if o.whip ~= nil and not on_something() then
			add("track", "Get your whip", if not o.tracker then nil else function()
				if B.story then
					return tell("Not in a mission.")
				end
				local _, said = J.track(o)
				tell(said)
			end, if o.tracker then "tracker on" else "no signal", GOLD)
		end
		add("cash", "Pay him off", if o.no > K.played then nil else function()
			go("pay", o)
		end, if o.no > K.played then "he said no" else nil)
		add("book", "History", function()
			go("hist", o)
		end)
	elseif page == "pay" then
		add("cash", "Pay " .. B.dollars(K.ask(at)), function()
			local o = at
			local said = K.offer(o)
			if said == "yes" then
				go("home")
				tell(o.name .. " took the money. It's dead.")
			elseif said == "broke" then
				tell("You ain't got it.")
			elseif said == "more" then
				pay_said = "\"Nah. " .. B.dollars(o.price) .. " now.\""
			else
				go("id", o)
				tell("He don't want your money.")
			end
		end)
		add("dead", "Nah", function()
			go("id", at)
		end)
	elseif page == "drop" then
		local function try(icon, label, fn, value)
			add(icon, label, function()
				local got, said = fn(at)
				pay_said = said
				if got and D.good(at) ~= nil then
					local o = at
					go("id", o)
					pay_said = said
				end
			end, value)
		end
		try("phone", "Check his posts", D.ig, if at.ig > K.played then D.wait(at.ig) else "free")
		add("crew", "Ask a mutual", function()
			go("mutual", at)
		end, "free")
		try("cash", "Pay for it", D.pay, B.dollars(D.price(at)))
		if D.press ~= nil and D.press.opp == at then
			add("dead", "Leave his people alone", function()
				D.stop_press()
				pay_said = nil
			end)
		elseif at.gang ~= "No set" then
			try("gun", "Press his people", D.start_press, "risky")
			add("car", "Follow his people", function()
				local _, said = J.follow(at)
				pay_said = said
			end, "bring a car")
		end
		try("eye", "Ride by his spots", D.ride, if at.ride > K.played then D.wait(at.ride) else "a guess")
	elseif page == "jobs" then
		local function job(icon, label, fn, value)
			add(icon, label, function()
				if B.story then
					pay_said = "Not in a mission."
					return
				end
				local _, said = fn()
				pay_said = "\"" .. said .. "\""
			end, value)
		end
		if J.can_sell() then
			job("cash", "Sell him this car", J.sell_it, "$600-2,500")
		end
		if J.at == nil then
			job("bag", "Hit a lick", J.lick, "$600-1,800")
			job("car", "Get a whip", J.whip, "$900-2,500")
		else
			add("dead", "Call it off", function()
				J.stop("you called it off")
				pay_said = "\"Aight. Another time.\""
			end, nil, GOLD)
		end
	elseif page == "mutual" then
		for _, m in K.mutuals do
			add("phone", m.name, function()
				local o = at
				local got, said = D.ask(o, m)
				if got then
					go("id", o)
				end
				pay_said = said
			end, if m.next > K.played then D.wait(m.next) else D.known(m))
		end
	elseif page == "gangs" then
		for _, g in W.names do
			table.insert(r, { gang = g, fn = function()
				go("gang")
				gang = g
			end })
		end
	elseif page == "gang" then
		local w = W.gangs[gang]
		local function answer(f)
			return function()
				pay_said = f(gang)
			end
		end
		if w.offer > 0 then
			add("cash", "Take the money", answer(W.take_offer), B.dollars(w.offer), GREEN)
			add("dead", "Turn it down", answer(W.turn_down), nil, RED)
		end
		add("target", "Spin their block", function()
			if B.story then
				pay_said = "Not in a mission."
				return
			end
			local _, said = W.block(gang)
			pay_said = said
		end, "5 of them", RED)
		if (w.state == "war" or w.state == "tension") and w.offer <= 0 then
			add("hand", "Pay to squash it", if w.asked > K.played then nil else answer(W.squash), if w.asked > K.played then "not right now" else B.dollars(W.price(gang)))
		end
	elseif page == "set" then
		for _, s in A.sets do
			add(s[1], s[2], s[4], s[3]()).side = true
		end
	elseif page == "test" then
		add("target", "Level", function(d)
			level = (level - 1 + (d or 1)) % 5 + 1
		end, tostring(level)).side = true
		for _, t in A.tests do
			add("flask", t[1], function()
				local said, stay = t[2](level)
				if stay then
					tell(said)
				else
					A.close()
				end
			end)
		end
	end
	return r
end

-- ---- Drawing ----------------------
-- Everything goes through these: on the phone as it is, beside it smaller.
local OX, OY, SC = 0, 0, 1
local function text(s, x, y, size, color, face, o)
	o = o or {}
	o.size, o.color, o.face = size * SC, color or WHITE, face or "plain"
	o.wrap = o.wrap and o.wrap * SC
	o.max_width = o.max_width and o.max_width * SC
	local w, h = Draw.text(s, OX + x * SC, OY + y * SC, o)
	return (type(w) == "number" and w or 0) / SC, (type(h) == "number" and h or 0) / SC
end
local function rect(x, y, w, h, c)
	Draw.rect(OX + x * SC, OY + y * SC, w * SC, h * SC, c)
end
local function round(x, y, w, h, r, c)
	Draw.round_rect(OX + x * SC, OY + y * SC, w * SC, h * SC, r * SC, c)
end
-- The sheet with the app's own pictures (art/make.py).
local SHEET = { bg = { 0, 0, 309, 540 }, opp = { 320, 0, 566, 128 }, opp_on = { 320, 132, 566, 128 }, row = { 320, 264, 566, 62 }, row_on = { 320, 330, 566, 62 },
	panel = { 320, 396, 566, 128 }, hero = { 0, 544, 566, 236 }, tile = { 572, 544, 200, 200 } }
for i, n in { "gun", "car", "crew", "pin", "bag", "skull", "cash", "clock", "eye", "phone", "gear", "shield", "flag", "cross", "target", "track", "flask", "book", "chev", "dead", "hand", "shirt" } do
	SHEET[n] = { ((i - 1) % 17) * 60, 800 + (i - 1) // 17 * 60, 56, 56 }
end
local function art(n, x, y, w, h, c)
	local p, s = Draw.picture("lib/beef_art.png", "beef_art"), SHEET[n]
	if p ~= nil then
		Draw.image(p, OX + x * SC, OY + y * SC, w * SC, h * SC, c, { (s[1] + 0.5) / 1024, (s[2] + 0.5) / 1024, (s[1] + s[3] - 0.5) / 1024, (s[2] + s[4] - 0.5) / 1024 })
	else
		rect(x, y, w, h, if n == "bg" then { 13, 13, 18, 1 } elseif string.find(n, "_on") then { 110, 34, 42, 1 } else { 32, 32, 41, 1 })
	end
end
local FACES = { ["0xF409F72CEE49EDE6"] = 0, ["0x760B47539CCB62EF"] = 1, ["0x82CE64EDB982F29B"] = 2 }
local function photo(o, x, y, w, h)
	local c = B.GANGS[o.gang].color
	art("tile", x, y, w, h, { c[1] * 0.85, c[2] * 0.85, c[3] * 0.85, 1 })
	local p = Draw.picture("lib/beef_faces.png", "beef_faces")
	if p ~= nil then
		local i = FACES[o.model] or 3
		Draw.image(p, OX + x * SC, OY + y * SC, w * SC, h * SC, nil, { i / 4, 0, (i + 1) / 4, 1 })
	end
end
local function pips(n, x, y, w)
	for i = 1, 5 do
		rect(x + (i - 1) * (w + 5), y, w, 7, if i <= n then (if n >= 4 then RED elseif n == 3 then GOLD else GREEN) else { 255, 255, 255, 0.16 })
	end
end
local function chip(s, x, y, c, on)
	local w = Draw.measure(s, 19 * SC, "bold") / SC
	round(x - w - 28, y, w + 28, 32, 16, { c[1], c[2], c[3], if on then 0.42 else 0.2 })
	text(s, x - 14, y + 5, 19, if on then WHITE else c, "bold", { align = "right" })
end
local IW = PW - PAD_X * 2
local function tall(r)
	return if r.opp ~= nil or r.gang ~= nil then 138 else 69
end
local function row_at(r, y, on)
	local x, w = PAD_X, IW
	if r.opp ~= nil then
		local o = r.opp
		art(if on then "opp_on" else "opp", x, y, w, 128)
		photo(o, x + 13, y + 13, 102, 102)
		text(o.name, x + 132, y + 15, 34, WHITE, "bold", { max_width = 230 })
		text(o.gang, x + 132, y + 56, 22, if on then ROSE else GREY)
		pips(o.level, x + 132, y + 95, 34)
		local s, c = state_of(o)
		chip(s, x + w - 16, y + 18, c, on)
		return
	elseif r.gang ~= nil then
		local n, c = W.gangs[r.gang], B.GANGS[r.gang].color
		art(if on then "opp_on" else "opp", x, y, w, 128)
		art("tile", x + 13, y + 13, 102, 102, { c[1] * 0.85, c[2] * 0.85, c[3] * 0.85, 1 })
		art(if n.state == "war" then "skull" else "flag", x + 36, y + 36, 56, 56, { 255, 255, 255, 0.95 })
		text(r.gang, x + 132, y + 15, 32, WHITE, "bold", { max_width = 260 })
		text(if n.offer > 0 then "They want to pay you" elseif n.state == "war" then n.got .. " of theirs down" elseif n.state == "done" then "Back in " .. left(n.till - K.played) else "No war", x + 132, y + 55, 22, if n.offer > 0 then GREEN elseif on then ROSE else GREY)
		-- How close to war, or how the war goes.
		local f = if n.state == "war" then n.got / math.max(1, n.need) else math.min(1, n.heat / 8)
		rect(x + 132, y + 96, 400, 7, { 255, 255, 255, 0.14 })
		if f > 0.01 then
			rect(x + 132, y + 96, 400 * math.min(1, f), 7, STATE[n.state][2])
		end
		chip(STATE[n.state][1], x + w - 16, y + 18, STATE[n.state][2], on)
		return
	end
	art(if on then "row_on" else "row", x, y, w, 62)
	local off = r.fn == nil
	art(r.icon, x + 18, y + 16, 30, 30, if off then DIM elseif on then WHITE else r.color or { 214, 216, 228, 1 })
	local vw = 0
	if r.value ~= nil then
		local edge = x + w - 20
		if r.side and on then
			art("chev", edge - 16, y + 21, 20, 20, ROSE)
			edge -= 26
		end
		vw = text(r.value, edge, y + 18, 23, if on then ROSE elseif r.value == "Off" then DIM else GREY, nil, { align = "right", max_width = 290 })
	elseif not off then
		art("chev", x + w - 42, y + 20, 22, 22, if on then ROSE else DIM)
	end
	text(r.label, x + 64, y + 15, 27, if off then DIM else WHITE, if on then "bold" else "plain", { max_width = w - 100 - math.min(vw, 290) })
end
local function fact(icon, v, y, c, wrap)
	art(icon, PAD_X + 20, y + 1, 26, 26, c or DIM)
	local _, h = text(v, PAD_X + 62, y, 23, c or WHITE, nil, if wrap then { wrap = IW - 84 } else { max_width = IW - 84 })
	return y + (if wrap then math.max(38, h + 12) else 38)
end
local function hero(color, y)
	art("hero", PAD_X, y, IW, 190, { color[1], color[2], color[3], 0.85 })
end
local function id_card(o, y)
	hero(B.GANGS[o.gang].color, y)
	photo(o, PAD_X + 18, y + 18, 154, 154)
	local tx, L = PAD_X + 192, K.level(o)
	text(o.name, tx, y + 16, 42, WHITE, "bold", { max_width = 230 })
	text(o.gang, tx, y + 66, 23, { 255, 255, 255, 0.8 })
	text("LEVEL " .. o.level .. "  " .. L.word, tx, y + 108, 20, WHITE, "bold")
	pips(o.level, tx, y + 142, 40)
	local s, c = state_of(o)
	chip(s, PAD_X + IW - 16, y + 18, c, true)
	y += 204
	if o.back > K.played then
		y = fact("clock", "Out in " .. left(o.back - K.played), y, GREY)
	elseif o.rest > K.played then
		y = fact("clock", "Won't slide for now", y, GREY)
	end
	if pay_said ~= nil then
		y = fact("phone", pay_said, y, GOLD, true)
	end
	y = fact("gun", B.GUNS[L.gun] .. (if L.vest > 0 then ", vest" else "") .. ", " .. (if L.with == 0 then "solo" else L.with .. " with him"), y)
	y = fact("car", B.CARS[o.car][2], y)
	y = fact("pin", B.SPOTS[o.gang][1][1] .. ", " .. B.SPOTS[o.gang][2][1], y)
	if o.whip ~= nil or o.cash > 0 or #o.guns > 0 or (o.dirty or 0) > 0 or not Z.empty(o.pack) then
		local l = {}
		if o.whip ~= nil then
			table.insert(l, "whip")
		end
		if o.cash > 0 then
			table.insert(l, B.dollars(o.cash))
		end
		if (o.dirty or 0) > 0 then
			table.insert(l, B.dollars(o.dirty) .. " dirty")
		end
		if #o.guns > 0 then
			table.insert(l, #o.guns .. (if #o.guns > 1 then " guns" else " gun"))
		end
		if not Z.empty(o.pack) then
			table.insert(l, Z.words(o.pack))
		end
		y = fact("bag", "He got your " .. table.concat(l, ", "), y, GOLD, true)
	end
	local here = S.at ~= nil and S.at.opp == o and S.at.fit ~= nil and S.at.fit ~= ""
	y = fact("shirt", if o.fit == nil then B.LOOKS[o.gang] else (if here then "Got on " else "Last seen in ") .. o.fit .. ".", y, if here then GOLD else nil, true)
	y = fact("skull", o.why .. ". You got him " .. o.drops .. ", he got you " .. o.losses .. ".", y, GREY, true)
	return y + 10
end
local TITLE = { home = "Opps", test = "Test", pay = "Pay him off", drop = "Get his drop", mutual = "Mutuals", jobs = "Boobie", hist = "History", id = "Opp ID", gangs = "Gangs", gang = "Gang", set = "Settings" }
local function words(s, y, c)
	local _, h = text(s, PAD_X + 6, y, 24, c or GREY, nil, { wrap = IW - 12 })
	return y + h + 22
end
-- What is above the list on a page. Returns where the list starts.
local function top_of(y)
	if page == "home" and #K.opps == 0 then
		return words("No opps. Enjoy it while it lasts.", y + 4)
	elseif page == "id" then
		return id_card(at, y)
	elseif page == "pay" then
		hero(B.GANGS[at.gang].color, y)
		photo(at, PAD_X + 18, y + 18, 154, 154)
		text(at.name .. " wants", PAD_X + 192, y + 34, 25, { 255, 255, 255, 0.8 }, nil, { max_width = 350 })
		text(B.dollars(K.ask(at)), PAD_X + 192, y + 70, 60, WHITE, "bold")
		y = words(pay_said or "He might take it, ask for more, or say no.", y + 212, if pay_said then GOLD else nil)
		if at.cash > 0 or #at.guns > 0 then
			y = words("He keeps what he took.", y - 6, RED)
		end
		return y
	elseif page == "drop" or page == "mutual" or page == "jobs" then
		return words(pay_said or (if page == "jobs" then "\"What you tryna do? Whoever you hit gonna want smoke though.\"" elseif page == "drop" then "Find out where " .. at.name .. " is at." else "Who you asking about " .. at.name .. "? Somebody could be playing both sides."), y, if pay_said then GOLD else nil)
	elseif page == "gangs" then
		return words("The more of theirs you drop, the closer it gets to war.", y)
	elseif page == "gang" then
		local w, c = W.gangs[gang], B.GANGS[gang].color
		hero(c, y)
		art("tile", PAD_X + 18, y + 18, 154, 154, { c[1] * 0.85, c[2] * 0.85, c[3] * 0.85, 1 })
		art(if w.state == "war" then "skull" else "flag", PAD_X + 50, y + 50, 90, 90)
		text(gang, PAD_X + 192, y + 58, 38, WHITE, "bold", { max_width = 350 })
		text("Wars you won: " .. w.all, PAD_X + 192, y + 112, 23, { 255, 255, 255, 0.8 })
		chip(STATE[w.state][1], PAD_X + IW - 16, y + 18, STATE[w.state][2], true)
		y += 208
		if pay_said ~= nil then
			y = fact("phone", pay_said, y, GOLD, true)
		end
		if w.offer > 0 then
			y = fact("cash", "They'll pay you " .. B.dollars(w.offer) .. " to leave it alone.", y, GREEN, true)
		end
		if w.state == "war" then
			y = fact("skull", w.got .. " of theirs down. About " .. math.max(1, w.need - w.got) .. " more and they're done.", y, nil, true)
			y = fact("dead", "They got you " .. w.lost .. " of 3 times.", y, if w.lost >= 2 then RED else nil)
		elseif w.state == "done" then
			y = fact("clock", (if w.won then "You won. They're out of it for " else "They won. They back off for ") .. left(w.till - K.played) .. ".", y, GREY, true)
		else
			y = fact("flag", if w.state == "tension" then "They're tired of you. Keep dropping them and it's war." else "They ain't tripping right now.", y, GREY, true)
		end
		local n = {}
		for _, o in K.opps do
			if o.gang == gang then
				table.insert(n, o.name)
			end
		end
		if #n > 0 then
			y = fact("crew", "Your opps in it: " .. table.concat(n, ", "), y, nil, true)
		end
		return y + 10
	elseif page == "hist" then
		for _, e in at.hist do
			art("row", PAD_X, y, IW, 62)
			text(e.w, PAD_X + 20, y + 16, 24, WHITE, nil, { max_width = 370 })
			text(ago(e.t), PAD_X + IW - 20, y + 18, 20, DIM, nil, { align = "right" })
			y += 69
		end
		return y + 10
	end
	return y
end
local TOP, BOTTOM = 148, 1004
local scroll, scroll_page = 0, ""
local function button(letter, name, x, word)
	if A.ps then
		round(x, 1027, 32, 32, 16, { 255, 255, 255, 0.16 })
		text(letter, x + 16, 1031, 22, WHITE, "bold", { align = "center" })
	else
		Draw.icon(name, OX + x * SC, OY + 1027 * SC, 32 * SC, 32 * SC)
	end
	local w = text(word, x + 42, 1030, 23, GREY)
	return x + 42 + w + 34
end
local function paint()
	art("bg", 0, 0, PW, PH)
	-- The strip on top, as a phone has it.
	local okh, hh = B.call("CLOCK::GET_CLOCK_HOURS", "->i32")
	local okm, mm = B.call("CLOCK::GET_CLOCK_MINUTES", "->i32")
	if okh and okm and type(hh) == "number" and type(mm) == "number" then
		text(string.format("%d:%02d", (hh + 11) % 12 + 1, mm), PAD_X + 14, 18, 22, WHITE, "bold")
	end
	text(TITLE[page] or "", PAD_X + 4, 66, 54, WHITE, "bold", { max_width = 430 })
	if page == "home" then
		chip(#K.opps .. " of " .. K.max, PAD_X + IW, 88, GREY, false)
	end
	local list = rows()
	sel = math.clamp(sel, 1, math.max(1, #list))
	Draw.clip({ OX, OY + (TOP - 4) * SC, PW * SC, (BOTTOM - TOP + 4) * SC })
	-- How far down the picked row is (the top part is measured as it is drawn).
	if scroll_page ~= page then
		scroll, scroll_page = 0, page
	end
	local y = top_of(TOP - scroll)
	local first, picked_y, picked_h = y, y, 0
	for i, r in list do
		local h = tall(r)
		if i == sel then
			picked_y, picked_h = y, h
		end
		if y < BOTTOM and y + h > TOP then
			row_at(r, y, i == sel)
		end
		y += h
	end
	-- The next picture has it in view.
	if sel == 1 and first + scroll - TOP + tall(list[1] or {}) <= BOTTOM - TOP then
		scroll = 0
	elseif picked_y + picked_h > BOTTOM then
		scroll += picked_y + picked_h - BOTTOM + 6
	elseif picked_y < TOP then
		scroll = math.max(0, scroll - (TOP - picked_y) - 6)
	end
	Draw.clip(nil)
	if note ~= nil then
		round(PAD_X, 1014, IW, 54, 27, { 52, 44, 26, 0.96 })
		return text(note, PW / 2, 1029, 23, GOLD, "bold", { align = "center", max_width = IW - 40 })
	end
	local bx = button("X", "btn_a", PAD_X + 6, "Pick")
	button("O", "btn_b", bx, if page == "home" then "Close" else "Back")
end
A.paint = paint
-- The picked row's name (for the tests).
function A.current()
	local r = rows()[sel]
	return if r == nil then "" elseif r.opp ~= nil then r.opp.name elseif r.gang ~= nil then r.gang else r.label
end
local last_dt = 0.03
local function draw_app()
	OX, OY, SC = 0, 0, 1
	if X.draw(Draw, last_dt, paint) then
		return
	end
	SC = 0.86
	OX, OY = Draw.width() - PW * SC - 46, 60
	Draw.round_rect(OX - 9, OY - 9, PW * SC + 18, PH * SC + 18, 40, { 4, 4, 6, 1 })
	paint()
end

-- ---- On the kit's stack ---------------------
local screen = {}
function screen.update(_, dt)
	last_dt = dt
	if not A.open then
		return false
	end
	if note ~= nil then
		note_t -= dt
		if note_t <= 0 then
			note = nil
		end
	end
	if at ~= nil and not K.has(at) then
		go("home")
	end
	local list = rows()
	local n = math.max(1, #list)
	if Input.pressed("up") then
		sel = (sel - 2) % n + 1
	elseif Input.pressed("down") then
		sel = sel % n + 1
	end
	local r = list[sel]
	if r ~= nil and r.side and (Input.pressed("left") or Input.pressed("right")) then
		r.fn(if Input.pressed("left") then -1 else 1)
	elseif Input.pressed("accept") then
		if r ~= nil and r.fn ~= nil then
			r.fn()
		end
	elseif Input.pressed("back") then
		if page == "home" then
			return false
		elseif page == "mutual" then
			go("drop", at)
		elseif page == "gang" then
			go("gangs")
		elseif page == "id" or page == "test" or page == "jobs" or page == "gangs" or page == "set" then
			go("home")
		else
			go("id", at)
		end
	end
	return A.open
end
function screen.draw()
	draw_app()
end
function screen._closed()
	A.open = false
	X.close()
	held_back = 0.4
end
function A.show()
	if A.open then
		return
	end
	go("home")
	note = nil
	A.open = true
	with_phone, away_t = phone_out(), 0
	X.taken = nil
	X.open(with_phone)
	UI.focus(screen)
	B.log("app opened")
end
function A.close()
	if A.open then
		A.open = false
		UI.unfocus(screen)
		X.close()
	end
end
function A.home_if(o)
	if at == o then
		go("home")
	end
end

-- The bit you see when they are about to notice you.
UI.hud(function()
	local s = S.seen
	if s <= 0.02 or A.open then
		return
	end
	local cx, y = Draw.width() / 2, 210
	local c = if s > 0.66 then RED elseif s > 0.33 then GOLD else WHITE
	Draw.rect(cx - 62, y, 124, 10, { 0, 0, 0, 0.55 })
	Draw.rect(cx - 60, y + 2, 120 * s, 6, c)
end)

-- ---- The tile on the game's phone ---------------------
local wait, said, icon = 5.0, false, nil
local function tile_tick(dt)
	local g = vise.gameui
	if type(g) ~= "table" or type(g.phone) ~= "table" or type(g.phone.app_add) ~= "function" then
		return
	end
	if A.tile ~= nil then
		local ok, opened = pcall(g.phone.app_poll, A.tile)
		if ok and (opened == A.tile or (type(opened) == "number" and opened > 0) or opened == true) then
			A.show()
		end
		return
	end
	wait -= dt
	if wait > 0 then
		return
	end
	wait = 15
	local up, on = pcall(g.available)
	if not (up and on == true) then
		if not said then
			said = true
			B.log("no phone tile yet")
		end
		return
	end
	if icon == nil then
		local ok, key, why = pcall(g.picture_load, "lib/beef_icon.png", "beef_icon")
		if ok and (type(key) == "string" or type(key) == "number") then
			icon = key
		elseif ok and type(why) == "string" and string.find(why, "already named", 1, true) and type(vise.mm3_64) == "function" then
			icon = vise.mm3_64("beef_icon")
		else
			return B.log("the tile's picture did not load: " .. tostring(if ok then why else key))
		end
	end
	local ok, id, why = pcall(g.phone.app_add, "beef_opps", "Opps", icon)
	if ok and type(id) == "number" then
		A.tile = id
		B.log("phone tile added (" .. tostring(why or "live") .. ")")
	else
		B.log("phone tile refused: " .. tostring(if ok then why else id))
	end
end
function A.tick(dt)
	tile_tick(dt)
	if not proven and not A.open and phone_out() then
		-- Moving around on the phone is enough to know the buttons are read.
		for action in PAD do
			pad_key(action)
		end
	end
	if A.open and with_phone then
		-- The phone went away: so does the app.
		away_t = if phone_out() then 0 else away_t + dt
		if away_t > 0.6 then
			A.close()
		end
	end
	UI.tick(dt)
	X.tick(dt)
	if A.open and X.taken then
		B.log("something else took the phone's screen")
		A.close()
	end
	if A.open then
		held_back = 0.25
	elseif held_back > 0 then
		held_back -= dt
	end
	if A.open and not proven and not warned then
		warned = true
		B.log("no button seen from the controller yet: the phone's own stay on")
	end
	if proven and (A.open or held_back > 0) then
		for _, id in PHONE_KEYS do
			pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, id, false)
		end
	end
end
function A.unload()
	X.close()
	X.finish()
	local g = vise.gameui
	if A.tile ~= nil and type(g) == "table" and type(g.phone) == "table" then
		pcall(g.phone.app_remove, A.tile)
	end
end

return A
