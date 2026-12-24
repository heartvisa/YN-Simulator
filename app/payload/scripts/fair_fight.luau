--!nocheck
-- Fair Fight 1.0, by Heartvisa: nobody who's shooting at you is bulletproof.
--
-- Some people the game makes "can't be damaged" (like the crew in a hideout robbery), and
-- sometimes the game puts that back on after another mod takes it off. Then a whole mag does
-- nothing. This fixes it, only for people in a fight with you:
--   * every half second, whoever you're shooting at loses the game's protection again,
--   * and if somebody takes a full beating (about a mag of rifle rounds landing on him) and is
--     still standing, he goes down.
-- Light on purpose: nothing runs while you're not shooting, and the checks are twice a second.
-- Agii's Euphoria still decides how people react and fall; this only steps in when a fight is broken.

local SETTINGS = {
	on = true,
	hits_to_drop = 18, -- rounds landing on one person (rifle/SMG/pistol = 1, shotgun = 3, sniper = 6)
	within_s = 12, -- ... within this many seconds
	in_missions = true, -- also in missions, but only on people fighting you
	unprotect = true, -- take the game's "can't be damaged" off them
	log = true,
}

-- In-game settings: VISE menu (F4 or Insert), window "Fair Fight". What you change there is kept.
require("heartvisa_settings").window(SETTINGS, "Fair Fight", {
	{ "on", "On" },
	{ "hits_to_drop", "Rounds landing on him before he drops anyway", 6, 60, int = true },
	{ "within_s", "... within this many seconds", 3, 30, int = true },
	{ "unprotect", "Take the game's protection off whoever you shoot" },
	{ "in_missions", "Also in missions (only people fighting you)" },
})

local ZERO = string.rep("\0", 16)
local GROUPS = {
	[0x33431399] = { w = 3, gap = 0.30 }, -- shotgun
	[0xB7BBD827] = { w = 6, gap = 0.50 }, -- sniper
	[0x18D5FA97] = { w = 1, gap = 0.12 }, -- pistol
	[0xC6E9A5C5] = { w = 1, gap = 0.06 }, -- smg
	[0x39D5C192] = { w = 1, gap = 0.07 }, -- rifle
	[0x451B04BC] = { w = 1, gap = 0.06 }, -- mg
}

local function call(name: string, sig: string, ...: any): (boolean, any)
	local ok, a = pcall(vise.native.call, name, sig, ...)
	if not ok then
		return false, nil
	end
	return true, a
end
local function yes(name: string, sig: string, ...: any): boolean
	local ok, v = call(name, sig, ...)
	return ok and v == true
end
local function log(s: string)
	if SETTINGS.log then
		vise.log("fair_fight: " .. s)
	end
end

local targets: { [string]: any } = {}
local aim_buf = buffer.create(16)
local next_shot = 0.0
local next_check = 0.0
local dropped = 0

local function unprotect(h: string): boolean
	local did = false
	local okd, can = call("ENTITY::GET_ENTITY_CAN_BE_DAMAGED", "h->b", h)
	if okd and can == false then
		did = call("ENTITY::SET_ENTITY_CAN_BE_DAMAGED", "h,b->", h, true) or did
	end
	call("ENTITY::SET_ENTITY_PROOFS", "h,i32,b->", h, 0, false)
	call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", h, false)
	return did
end

local function aimed_ped(pid: number): string?
	buffer.fill(aim_buf, 0, 0)
	if not yes("PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "i32,buf->b", pid, aim_buf) then
		return nil
	end
	local h = buffer.readstring(aim_buf, 0, 16)
	if h == ZERO or not vise.native.handle_valid(h) then
		return nil
	end
	if not yes("ENTITY::IS_ENTITY_A_PED", "h->b", h) or yes("PED::IS_PED_A_PLAYER", "h->b", h) then
		return nil
	end
	return h
end

vise.on_tick(function()
	if not SETTINGS.on or not vise.native.available() then
		return
	end
	local now = vise.time.clock()
	local okm, me = call("PLAYER::PLAYER_PED_ID", "->h")
	if not okm or me == nil or not vise.native.handle_valid(me) then
		return
	end
	local mission = yes("VISE::_IS_MISSION_ACTIVE", "->b")
	if mission and not SETTINGS.in_missions then
		return
	end

	-- Shots: only looked at while you're shooting.
	if now >= next_shot and yes("PED::IS_PED_SHOOTING", "h->b", me) then
		local okw, w = call("WEAPON::GET_SELECTED_PED_WEAPON", "h->u32", me)
		local okg, grp = call("WEAPON::GET_WEAPONTYPE_GROUP", "u32->u32", if okw then w else 0)
		local g = if okg then GROUPS[grp] else nil
		if g then
			next_shot = now + g.gap
			local okp, pid = call("PLAYER::PLAYER_ID", "->i32")
			local h = if okp then aimed_ped(pid) else nil
			if h and not yes("ENTITY::IS_ENTITY_DEAD", "h->b", h) then
				local t = targets[h]
				if t == nil or now - t.first > SETTINGS.within_s then
					t = { first = now, score = 0, hit = false, seen = now }
					targets[h] = t
				end
				t.score += g.w
				t.seen = now
			end
		end
	end

	-- Twice a second: protection off, and the ones who took a beating and are still up go down.
	if now < next_check then
		return
	end
	next_check = now + 0.5
	for h, t in targets do
		if not vise.native.handle_valid(h) or yes("ENTITY::IS_ENTITY_DEAD", "h->b", h) or now - t.seen > SETTINGS.within_s then
			targets[h] = nil
		else
			local fighting = yes("PED::IS_PED_IN_COMBAT", "h,h->b", h, me)
			if mission and not fighting then
				targets[h] = nil
			else
				if SETTINGS.unprotect and unprotect(h) then
					log("took the game's protection off someone you're shooting")
				end
				if yes("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, me, true, true) then
					t.hit = true
				end
				if t.hit and t.score >= SETTINGS.hits_to_drop and now - t.first <= SETTINGS.within_s then
					unprotect(h)
					call("ENTITY::SET_ENTITY_HEALTH", "h,i32,h,b,b->", h, 0, me, false, false)
					dropped += 1
					targets[h] = nil
					log(string.format("someone took %d rounds in %.1f s and was still up: dropped him (%d so far)", t.score, now - t.first, dropped))
				end
			end
		end
	end
end)

log("Fair Fight 1.0 loaded")
