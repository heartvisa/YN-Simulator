--!strict
-- Repair Bill 1.0: fixing your car costs real money.
--
-- Whenever the car you drive gets repaired (a mod shop, a mechanic, a trainer's
-- "fix vehicle"), you get a bill on top of whatever the game charged, based on
-- how much damage was fixed. It comes out of your cash first, then your bank.
-- Off in missions. Change a setting and save: VISE reloads the script at once.

local SETTINGS = {
	-- Dollars per point of damage fixed (each part goes from 0 to 1000 health).
	body_rate = 9,     -- bodywork: a fully wrecked body is about $9,000
	engine_rate = 16,  -- engine: a dead engine is about $16,000
	tank_rate = 5,     -- fuel tank: about $5,000
	-- Every repair costs at least this much, even a scratch.
	min_bill = 350,
	-- Multiply every bill (2 = twice as much).
	multiplier = 2.0,
	-- Damage fixed below this many points is ignored (small game corrections).
	ignore_below = 25,
	-- 1 = take from the bank when your cash runs short, 0 = cash only.
	use_bank = 1,
}

local TAG = "repair_bill: "
local WALLET = 0x96F2DE61
local BANK = 0x545AA73A
local POLL_S = 0.25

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
local function num(name: string, sig: string, ...: any): number?
	local ok, v = call(name, sig, ...)
	if ok and type(v) == "number" then
		return v
	end
	return nil
end
local function money(bucket: number, change: number): number
	local ok, v = call("VISE::_ADD_CASH", "u32,i64->i64", bucket, change)
	local n = if ok then tonumber(v) else nil
	return if n ~= nil then n else -1
end
local function dollars(n: number): string
	local s, more = string.format("%d", n), 1
	while more > 0 do
		s, more = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return "$" .. s
end
local function say(title: string, body: string)
	local shown = pcall(vise.gameui.notice :: any, "card", title, body, nil, 7)
	log(title .. ": " .. body .. (if shown then "" else " (could not be shown)"))
end

type Health = { body: number, engine: number, tank: number }

local car: any = nil
local last: Health? = nil
local since = 0.0

local function health_of(v: any): Health?
	local b = num("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", v)
	local e = num("VEHICLE::GET_VEHICLE_ENGINE_HEALTH", "h->f32", v)
	local t = num("VEHICLE::GET_VEHICLE_PETROL_TANK_HEALTH", "h->f32", v)
	if b == nil or e == nil or t == nil then
		return nil
	end
	return { body = math.clamp(b, 0, 1000), engine = math.clamp(e, 0, 1000), tank = math.clamp(t, 0, 1000) }
end

local function charge(bill: number)
	local cash = money(WALLET, 0)
	local from_cash = math.min(bill, math.max(cash, 0))
	if from_cash > 0 then
		money(WALLET, -from_cash)
	end
	local left = bill - from_cash
	local from_bank = 0
	if left > 0 and SETTINGS.use_bank == 1 then
		local bank = money(BANK, 0)
		from_bank = math.min(left, math.max(bank, 0))
		if from_bank > 0 then
			money(BANK, -from_bank)
		end
		left -= from_bank
	end
	local body = "Repairs cost " .. dollars(bill) .. "."
	if from_bank > 0 then
		body ..= " " .. dollars(from_cash) .. " cash, " .. dollars(from_bank) .. " from the bank."
	end
	if left > 0 then
		body ..= " You were " .. dollars(left) .. " short."
	end
	say("Mechanic bill", body)
end

vise.on_tick(function(dt: number)
	since += dt
	if since < POLL_S then
		return
	end
	since = 0
	if not vise.native.available() then
		return
	end
	local ok, me = call("PLAYER::PLAYER_PED_ID", "->h")
	if not ok or me == nil or not vise.native.handle_valid(me) then
		return
	end
	if not yes("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", me, false) then
		-- Keep watching the last car for a moment: some repairs happen as you get out.
		if car ~= nil and not vise.native.handle_valid(car) then
			car, last = nil, nil
		end
		if car == nil then
			return
		end
	else
		local okv, v = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", me, false)
		if not okv or v == nil or not vise.native.handle_valid(v) then
			return
		end
		local okd, driver = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1)
		if not okd or driver ~= me then
			car, last = nil, nil -- only the car you drive
			return
		end
		if v ~= car then
			car = v
			last = health_of(v)
			return
		end
	end
	local now = health_of(car)
	if now == nil then
		return
	end
	local was = last
	last = now
	if was == nil or yes("VISE::_IS_MISSION_ACTIVE", "->b") then
		return
	end
	local fb = math.max(now.body - was.body, 0)
	local fe = math.max(now.engine - was.engine, 0)
	local ft = math.max(now.tank - was.tank, 0)
	if fb + fe + ft < SETTINGS.ignore_below then
		return
	end
	local bill = fb * SETTINGS.body_rate + fe * SETTINGS.engine_rate + ft * SETTINGS.tank_rate
	bill = math.floor(math.max(bill, SETTINGS.min_bill) * SETTINGS.multiplier + 0.5)
	log(string.format("repaired: body +%d, engine +%d, tank +%d -> bill %d", fb, fe, ft, bill))
	charge(bill)
end)

log("1.0 ready")
