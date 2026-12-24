--!strict
-- Speed limit sign: shows the limit of the road you're on and how fast you're
-- going, only while you're driving. It asks the game for the same limit that
-- Sorry Officer tickets you for, so the two always agree. Uses no buttons.
--
-- The number under the sign is white when you're fine, yellow when you're over
-- the limit, and red once you're over by enough to get pulled over.
--
-- Change a setting and save the file: VISE reloads the script at once.

local SETTINGS = {
	-- Where the sign's bottom-left corner sits, as a part of the screen
	-- (0 = left/top, 1 = right/bottom), and how big it is (1 = normal).
	left = 0.020,
	bottom = 0.66,
	size = 1.0,
	-- Your own speed under the sign. false: only the speed limit.
	show_my_speed = true,
	-- Red from this many mph over. Keep it the same as speed_slack_mph in
	-- sorryofficer.luau.
	ticket_over_mph = 10,
	-- Faster limits than the game's own: base + scale x the game's limit, to the
	-- nearest 5 (30 -> 65, 45 -> 75, 65 -> 85). 0 and 1 for the game's own.
	-- Keep both the same as in sorryofficer.luau.
	limit_base_mph = 50,
	limit_scale = 0.55,
	-- Hide after sitting still for this many seconds (0: never hide).
	hide_when_stopped_s = 6,
	-- true: only show for show_s seconds after D-pad Down, like the map.
	only_on_dpad_down = false,
	show_s = 8,
}

local MPH = 2.236936292
local FONT = "speed_limit_sign/Roboto-Bold.ttf"
local POLL_S = 0.2

local function call(name: string, sig: string, ...: any): (boolean, any)
	return pcall(vise.native.call :: any, name, sig, ...)
end

local function valid(h: any): boolean
	return h ~= nil and vise.native.handle_valid(h)
end

-- Written on tick, read when drawing.
local driving = false
local mph = 0
local limit: number? = nil -- mph, nil where the game has none (water, dirt, air)
local seen_at = -100.0 -- last poll, so nothing stale is drawn while the game is paused
local still_for = 0.0
local no_limit_for = 0.0
local asked_at = -100.0
local since = 0.0
local said = false

local function poll(dt: number)
	local was = driving
	driving = false
	local ok_me, me = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok_me or not valid(me) then
		return
	end
	local ok_car, car = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", me, false)
	if not ok_car or not valid(car) then
		return
	end
	local ok_d, who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", car, -1)
	if not ok_d or who ~= me then
		return
	end
	local ok_v, v = call("ENTITY::GET_ENTITY_SPEED", "h->f32", car)
	if not ok_v or type(v) ~= "number" or v ~= v then
		return
	end
	if not was then
		still_for, no_limit_for, limit = 0, 0, nil
	end
	driving = true
	mph = v * MPH
	still_for = if v < 0.5 then still_for + dt else 0

	local ok_l, l = call("VEHICLE::_GET_SEGMENT_SPEED_LIMIT_FOR_VEHICLE", "h,b->f32", car, false)
	if ok_l and type(l) == "number" and l >= 2 and l <= 60 then
		limit = math.round((SETTINGS.limit_base_mph + SETTINGS.limit_scale * l * MPH) / 5) * 5
		no_limit_for = 0
		if not said then
			said = true
			vise.log(string.format("speed_limit_sign: working, this road is %.1f mph in the game, %d on the sign", l * MPH, limit :: number))
		end
	else
		-- Junctions can have none for a moment: keep the last one briefly.
		no_limit_for += dt
		if no_limit_for > 2 then
			limit = nil
		end
	end
end

vise.on_tick(function(dt: number)
	if SETTINGS.only_on_dpad_down and vise.input.pad_just_pressed("DPAD_DOWN") then
		asked_at = vise.time.clock()
	end
	since += dt
	if since < POLL_S or not vise.native.available() then
		return
	end
	local step = since
	since = 0
	poll(step)
	seen_at = vise.time.clock()
end)

local function centred(text: string, cx: number, y: number, r: number, g: number, b: number, font: number?)
	local w = vise.ui.measure_text(text, font)
	vise.ui.draw_text(cx - w / 2, y, text, r, g, b, 1, font)
end

vise.ui.on_hud(function()
	if not driving then
		return
	end
	local now = vise.time.clock()
	if now - seen_at > 1 then
		return
	end
	if SETTINGS.only_on_dpad_down and now - asked_at > SETTINGS.show_s then
		return
	end
	if SETTINGS.hide_when_stopped_s > 0 and still_for > SETTINGS.hide_when_stopped_s then
		return
	end
	local sw, sh = vise.ui.viewport_size()
	if sw <= 0 or sh <= 0 then
		return
	end
	local k = sh / 1080 * SETTINGS.size
	local w, h = 66 * k, 84 * k
	local x, y = sw * SETTINGS.left, sh * SETTINGS.bottom - h
	local small = vise.ui.load_font(FONT, math.clamp(math.round(13 * k), 6, 128))
	local big = vise.ui.load_font(FONT, math.clamp(math.round(40 * k), 6, 128))
	local mid = vise.ui.load_font(FONT, math.clamp(math.round(24 * k), 6, 128))

	local lim = limit
	if lim ~= nil then
		vise.ui.draw_rect(x, y, w, h, 0.96, 0.96, 0.94, 0.95, 7 * k)
		vise.ui.draw_rect_outline(x + 3 * k, y + 3 * k, w - 6 * k, h - 6 * k, 0.08, 0.08, 0.08, 1, 5 * k, 2 * k)
		centred("SPEED", x + w / 2, y + 9 * k, 0.08, 0.08, 0.08, small)
		centred("LIMIT", x + w / 2, y + 22 * k, 0.08, 0.08, 0.08, small)
		centred(tostring(lim), x + w / 2, y + 36 * k, 0.08, 0.08, 0.08, big)
	end

	if SETTINGS.show_my_speed then
		local r, g, b = 1.0, 1.0, 1.0
		if lim ~= nil then
			if mph - lim > SETTINGS.ticket_over_mph then
				r, g, b = 1.0, 0.30, 0.25
			elseif mph - lim > 1 then
				r, g, b = 1.0, 0.82, 0.25
			end
		end
		local text = tostring(math.floor(mph + 0.5)) .. " mph"
		local tw = vise.ui.measure_text(text, mid)
		local tx, ty = x + w / 2 - tw / 2, y + h + 5 * k
		if tx < x then
			tx = x
		end
		vise.ui.draw_text(tx + 1.5 * k, ty + 1.5 * k, text, 0, 0, 0, 0.8, mid)
		vise.ui.draw_text(tx, ty, text, r, g, b, 1, mid)
	end
end)

vise.log("speed_limit_sign: loaded")
