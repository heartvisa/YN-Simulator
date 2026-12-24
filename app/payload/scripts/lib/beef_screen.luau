--!nocheck
-- Beef: the app's picture on the glass of the phone in your hand. The game gives a surface to
-- draw on, it is put on the phone in place of the phone's own, and the phone's own is put back
-- after. (That this works is known from The Contractor, vise-trailer and Palmshift; none of their
-- code is here.) When it does not work the app is drawn beside the phone instead.
local B = require("beef_base")
local X = { on = false, where = "none", dead = false }
local ALLOC, FREE = "0x1C97BB4B57671734", "0xB349B42239365CDF"
local PUT, GET = "0x8322B5196D98C143", "0x05DB53CE80F94EE6"
local AIM, HUD = "0xD72A98A81AAF321E", "0x92C93F43E72CA7D7"
X.PW, X.PH = 690, 1206 -- the phone's own size in dots
local call = B.call
local surf, ent, own, put, frames, t, seen, back_t = nil, nil, nil, false, 0, 0.0, false, nil

local function handset()
	local ok, model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", B.me)
	if not ok or type(model) ~= "number" or model == 0 then
		return nil
	end
	for _, side in { "RIGHT", "LEFT" } do
		local ok2, e = call("ENTITY::_GET_ENTITY_ATTACHED_TO_PED_" .. side .. "_HAND", "h->h", B.me)
		if ok2 and B.exists(e) then
			local ok3, m = call("ENTITY::GET_ENTITY_MODEL", "h->u32", e)
			if ok3 and m == model then
				return e
			end
		end
	end
	return nil
end
local function shown(e)
	local ok, id = call(GET, "h,i32->i32", e, 0)
	return if ok and type(id) == "number" then id else -1
end
local function free()
	if surf ~= nil then
		call(FREE, "i32->", surf)
	end
	surf, ent, own, put, frames, seen, back_t = nil, nil, nil, false, 0, false, nil
end
local function give_up(why)
	X.dead = true
	B.log("the app can not be on the phone itself (" .. why .. "): beside it from now on")
	X.close()
	X.on, X.where = true, "beside"
end
function X.open(on_phone)
	if surf ~= nil and back_t ~= nil then
		-- Opened again before the last one was all put away.
		X.finish()
	end
	X.on, t = true, 0
	X.where = if on_phone and not X.dead then "phone" else "beside"
end
-- The phone's own picture back on it. Ours is only let go when that is so (or the phone is gone).
function X.close()
	X.on, X.where = false, "none"
	if surf == nil then
		return
	end
	if put and B.exists(ent) and own ~= nil then
		call(PUT, "h,i32,i32->i32", ent, 0, own)
		back_t = 0
	else
		free()
	end
end
function X.finish()
	free()
end
function X.tick(dt)
	if back_t ~= nil then
		back_t += dt
		if not B.exists(ent) or shown(ent) == own and back_t > 0.1 or back_t > 1.5 then
			free()
		end
	end
end
-- Inside the kit's frame. page(w, h) draws in 618 x 1080. Returns false when it has to go beside.
function X.draw(Draw, dt, page)
	if X.where ~= "phone" then
		return false
	end
	t += dt
	if ent == nil or not B.exists(ent) then
		if put then
			return true -- it went away: the app closes by itself
		end
		ent = handset()
		if ent == nil then
			if t > 1.5 then
				give_up("no phone found in your hand")
				return false
			end
			return true
		end
	end
	if surf == nil then
		local ok, id = call(ALLOC, "i32,i32,i32,b->i32", X.PW, X.PH, 28, false)
		if not ok or type(id) ~= "number" or id <= 0 then
			give_up("no surface: " .. tostring(id))
			return false
		end
		surf = id
	end
	local okh, hud = call(HUD, "->i32")
	if not okh or type(hud) ~= "number" or hud < 0 or hud == surf then
		give_up("no way back to the screen: " .. tostring(hud))
		return false
	end
	if frames >= 3 and not put then
		own = shown(ent)
		if own <= 0 or own == surf then
			give_up("the phone's own picture is " .. tostring(own))
			return false
		end
		put = true
		call(PUT, "h,i32,i32->i32", ent, 0, surf)
		B.log(string.format("the app is on the phone (surface %d, its own is %d)", surf, own))
	elseif put then
		local id = shown(ent)
		if id == surf then
			seen = true
		elseif seen and id ~= own then
			X.taken = true -- something else is on the phone now
			return true
		elseif seen and id == own then
			call(PUT, "h,i32,i32->i32", ent, 0, surf)
		end
	end
	local st = Draw.state
	local sw, sh = st.screen_w, st.screen_h
	if not call(AIM, "i32->", surf) then
		give_up("drawing can not be sent there")
		return false
	end
	Draw.set_screen(X.PW, X.PH)
	local ok, err = pcall(page, 1080 * X.PW / X.PH, 1080)
	Draw.clip(nil)
	Draw.set_screen(sw, sh)
	call(AIM, "i32->", hud)
	if not ok then
		error(err)
	end
	frames += 1
	return true
end
return X
