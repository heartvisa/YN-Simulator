--!nocheck
-- Franklin's Driving Ability 1.1, by Heartvisa. Franklin's kind of focus for GTA VI: time slows down and the car sticks.
--
-- Driving, press both sticks in (L3 + R3) to start it, and again to stop. While it is on:
--   * everything slows down,
--   * the tires hold much better (the car is pressed into the road),
--   * a slide is turned into the way you point, without losing the speed. Hold the handbrake to drift as usual.
-- It lasts 20 seconds and fills back up while you drive, faster when you drive fast.
-- The game's own Focus comes on with the same press and still shows you the police.
-- Cars, trucks, bikes and carts. Not boats, aircraft or trains.
--
-- How the tires are helped is the way Kerosene does it (downforce, velocity), worked out again here.
-- Change a setting and save the file: VISE reloads the script at once.

local SETTINGS = {
	slow = 0.45, -- the speed of time: 1 is normal, 0.45 a bit under half
	seconds = 20, -- how long a full bar lasts, in real seconds
	refill_s = 30, -- an empty bar is full again after this long in a car
	refill_fast_s = 15, -- and after this long over 60 mph
	grip = 2.2, -- how hard the tires hold: 1 is the car's own, 3 is a lot
	catch = 5.0, -- how fast a slide is caught: 0 is never, 8 is at once
	bar = true, -- the small bar while it is on
	key = 0, -- a keyboard key as well (a Windows key code, 0x14 is Caps Lock). 0: none
}

local NOT_ROAD = { [13] = true, [14] = true, [15] = true, [16] = true, [21] = true }
local BIKE = 8
local HANDBRAKE = vise.joaat("INPUT_VEH_HANDBRAKE")
local ABILITY = vise.joaat("INPUT_SPECIAL_ABILITY")
local FULL_GRIP_AT = 20.0 -- m/s: the help builds up to this speed
local FAST = 26.8 -- m/s, 60 mph

local function log(m)
	vise.log(string.sub("drive_focus: " .. m, 1, 250))
end
local function call(name, sig, ...)
	return pcall(vise.native.call, name, sig, ...)
end
local function yes(name, sig, ...)
	local ok, v = call(name, sig, ...)
	return ok and (v == true or (type(v) == "number" and v ~= 0))
end
local function num(name, sig, ...)
	local ok, v = call(name, sig, ...)
	return if ok and type(v) == "number" and v == v then v else nil
end

local on, left, scale = false, 1.0, 1.0
local car, class = nil, nil
local held, ready = false, false
local look_in, real, last_real = 0.0, 0.0, nil
local game_ms = nil
local slowed = false -- our number is in the game's clock
local base_seen, on_for, worst = false, 0.0, 0.0
local said_no = 0.0
local driving = false

local function down(name, code)
	local ok, v = pcall(vise.input.pad_is_down, name)
	if ok and v == true then
		return true
	end
	-- the same button as ZoeLife's helper reports it
	local ok2, v2 = pcall(vise.input.is_key_down, code)
	return ok2 and v2 == true
end
local function pressed()
	local k = down("LS", 0xD1) and down("RS", 0xD2)
	if not k and SETTINGS.key ~= 0 then
		local ok, v = pcall(vise.input.is_key_down, SETTINGS.key)
		k = ok and v == true
	end
	return k
end
local function clock(to)
	scale = to
	if call("MISC::SET_TIME_SCALE", "f32->", math.clamp(to, 0.2, 1)) then
		slowed = to < 1
	end
end
local function stop(why)
	if not on then
		return
	end
	on = false
	log(string.format("off (%s) after %.1f s, worst slide %.0f degrees, the game's own focus %s", why, on_for, math.deg(worst), if base_seen then "was on too" else "was not seen"))
end

-- The car you drive, looked up a few times a second.
local function find_car()
	local ok, me = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok or me == nil or not vise.native.handle_valid(me) or yes("ENTITY::IS_ENTITY_DEAD", "h->b", me) then
		return nil, nil
	end
	if not yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", me, false) then
		return nil, me
	end
	local okv, v = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", me, false)
	if not okv or v == nil or not vise.native.handle_valid(v) then
		return nil, me
	end
	local oks, who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1)
	if not oks or who ~= me then
		return nil, me
	end
	return v, me
end

-- The tires. dt is game time, so it stays right while time is slow, and nothing happens in the pause menu.
local function hold_road(dt)
	if yes("ENTITY::IS_ENTITY_IN_AIR", "h->b", car) or yes("ENTITY::IS_ENTITY_IN_WATER", "h->b", car) then
		return
	end
	local up = num("ENTITY::GET_ENTITY_UPRIGHT_VALUE", "h->f32", car)
	if up == nil or up < 0.35 then
		return
	end
	local ok, vx, vy, vz = call("ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", car, false)
	local okf, fx, fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", car)
	if not ok or not okf or type(vx) ~= "number" or type(fx) ~= "number" then
		return
	end
	local speed = math.sqrt(vx * vx + vy * vy)
	local flat = math.sqrt(fx * fx + fy * fy)
	if speed < 4 or flat < 0.2 then
		return
	end
	local k = math.min(1, speed / FULL_GRIP_AT)
	local press = (math.clamp(SETTINGS.grip, 1, 4) - 1) * 9.81 * k * k * dt
	if class == BIKE then
		press *= 0.5
	end
	if press > 0 then
		call("ENTITY::APPLY_FORCE_TO_ENTITY_CENTER_OF_MASS", "h,i32,v3,u64,b,b,b->", car, 1, 0, 0, -press, 0, true, true, false)
	end
	if yes("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, HANDBRAKE) then
		return
	end
	-- How far the car goes from where it points. Rolling back, or spun most of the way round: left alone.
	fx, fy = fx / flat, fy / flat
	local slide = math.atan2(vx * fy - vy * fx, vx * fx + vy * fy) -- to the right is more than 0
	local size = math.abs(slide)
	worst = math.max(worst, if size < 1.2 then size else 0)
	if size < 0.02 or size > 1.2 then
		return
	end
	local turn = slide * (1 - math.exp(-math.clamp(SETTINGS.catch, 0, 8) * k * dt))
	-- never more than 2.5 g of it
	local most = 2.5 * 9.81 / speed * dt
	turn = math.clamp(turn, -most, most)
	local c, s = math.cos(turn), math.sin(turn)
	call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", car, vx * c - vy * s, vx * s + vy * c, vz)
end

vise.on_tick(function(dt)
	if not vise.native.available() then
		return
	end
	if not ready then
		ready = true
		call("MISC::SET_TIME_SCALE", "f32->", 1.0)
	end
	local okc, c = pcall(vise.time.clock)
	c = if okc and type(c) == "number" then c else real + dt
	local step = if last_real ~= nil then math.clamp(c - last_real, 0, 0.25) else 0
	last_real, real = c, c
	look_in -= step
	if look_in <= 0 or on then
		look_in = 0.25
		local v = find_car()
		if v ~= car then
			car = v
			class = if v ~= nil then num("VEHICLE::GET_VEHICLE_CLASS", "h->u32", v) else nil
		end
		driving = car ~= nil and not NOT_ROAD[class or 14]
		if not driving then
			stop("not driving")
		end
	end
	said_no = math.max(0, said_no - step)
	local ms = num("MISC::GET_GAME_TIMER", "->i32")
	local gdt = if ms ~= nil and game_ms ~= nil then (ms - game_ms) / 1000 else 0
	game_ms = ms
	local paused = gdt <= 0 or gdt > 0.25

	if driving then
		local now = pressed()
		if now and not held then
			if on then
				stop("you stopped it")
			elseif left > 0.1 then
				on, on_for, worst, base_seen = true, 0, 0, false
				log(string.format("on, %.0f s in the bar, class %s", left * SETTINGS.seconds, tostring(class)))
			else
				said_no = 1.2
			end
		end
		held = now
	else
		held = false
	end

	if on then
		on_for += step
		if not paused then
			left -= step / SETTINGS.seconds
			if left <= 0 then
				left = 0
				stop("the bar ran out")
			end
		end
		-- Once the game's own focus has run out, the press that stops this one must not start that one again.
		if on and car ~= nil then
			local ok, me = call("PLAYER::PLAYER_PED_ID", "->h")
			local base = ok and yes("PLAYER::IS_SPECIAL_ABILITY_ACTIVE", "h,i32->b", me, 0)
			base_seen = base_seen or base
			if base_seen and not base then
				call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, ABILITY, false)
			end
		end
		if on and car ~= nil and not paused then
			hold_road(gdt)
		end
	elseif driving and left < 1 and not paused then
		local v = num("ENTITY::GET_ENTITY_SPEED", "h->f32", car) or 0
		left = math.min(1, left + step / (if v > FAST then SETTINGS.refill_fast_s else SETTINGS.refill_s))
	end

	-- In and out of slow time over about a third of a second.
	local want = if on then math.clamp(SETTINGS.slow, 0.2, 1) else 1
	if math.abs(scale - want) > 0.001 then
		local move = step * 2
		clock(if scale > want then math.max(want, scale - move) else math.min(want, scale + move))
	elseif not on and slowed then
		clock(1)
	end
end)

vise.ui.on_hud(function()
	if not SETTINGS.bar or not (on or said_no > 0) then
		return
	end
	local sw, sh = vise.ui.viewport_size()
	if sw <= 0 or sh <= 0 then
		return
	end
	local k = sh / 1080
	local w, h = 220 * k, 6 * k
	local x, y = (sw - w) / 2, sh * 0.93
	vise.ui.draw_rect(x - 2 * k, y - 2 * k, w + 4 * k, h + 4 * k, 0, 0, 0, 0.55, 4 * k)
	if on then
		vise.ui.draw_rect(x, y, math.max(2 * k, w * left), h, 0.45, 0.86, 0.55, 0.95, 3 * k)
	else
		vise.ui.draw_rect(x, y, math.max(2 * k, w * left), h, 0.90, 0.30, 0.28, 0.95, 3 * k)
	end
end)

vise.on_unload(function()
	if slowed or on then
		call("MISC::SET_TIME_SCALE", "f32->", 1.0)
	end
end)

log("Franklin's Driving Ability 1.1 loaded")
