--!nocheck
-- Heartvisa settings: an in-game settings window for a mod, in VISE's menu (F4 or Insert).
-- Each mod keeps its SETTINGS table at the top of its file. This puts the main ones in a window,
-- saves what you change (VISE keeps it per mod, so it survives updates of the file) and puts
-- it back the next time you play. "Reset" goes back to the file's own values.
--
-- local Settings = require("heartvisa_settings")
-- Settings.window(SETTINGS, "Robbery", {
--     { "every_hours", "Once in this many hours on foot", 0.5, 24 },   -- a number: min, max
--     { "takes_guns", "He takes your guns too" },                       -- true/false: a checkbox
--     { "accuracy", "His aim (0 to 100)", 0, 100, int = true },         -- a whole number
--     "A line of text",                                                 -- text between rows
-- })
local M = {}

local function copy(t: any): any
	local c = {}
	for k, v in t do
		c[k] = v
	end
	return c
end

function M.window(SETTINGS: any, title: string, rows: { any }, opts: any?)
	local defaults = copy(SETTINGS)
	local keys: { [string]: boolean } = {}
	for _, r in rows do
		if type(r) == "table" then
			keys[r[1]] = true
		end
	end
	-- What was saved last time, only for keys this window shows and with the same kind of value.
	local ok, saved = pcall(vise.storage.get, "hv_settings")
	if ok and type(saved) == "table" then
		for k, v in saved do
			if keys[k] and type(v) == type(defaults[k]) then
				SETTINGS[k] = v
			end
		end
	end
	local dirty_at: number? = nil
	local function save()
		local out = {}
		for k in keys do
			if SETTINGS[k] ~= defaults[k] then
				out[k] = SETTINGS[k]
			end
		end
		pcall(vise.storage.set, "hv_settings", out)
	end
	vise.on_tick(function()
		if dirty_at and vise.time.clock() - dirty_at > 1 then
			dirty_at = nil
			save()
		end
	end)
	local o = opts or {}
	vise.ui.on_menu(function()
		vise.ui.window(title, function()
			if o.intro then
				vise.ui.text(o.intro)
				vise.ui.separator()
			end
			for _, r in rows do
				if type(r) == "string" then
					vise.ui.text(r)
				else
					local k, label = r[1], r[2]
					local v = SETTINGS[k]
					local nv, changed
					if type(v) == "boolean" then
						nv, changed = vise.ui.checkbox(label, v)
					elseif r.int then
						nv, changed = vise.ui.slider_int(label, math.floor(v), r[3], r[4])
					elseif type(v) == "number" then
						nv, changed = vise.ui.slider_float(label, v, r[3], r[4])
					end
					if changed then
						SETTINGS[k] = nv
						dirty_at = vise.time.clock()
					end
				end
			end
			vise.ui.separator()
			if vise.ui.button("Reset to default") then
				for k in keys do
					SETTINGS[k] = defaults[k]
				end
				dirty_at = vise.time.clock()
			end
		end, { x = o.x or 860, y = o.y or 260, w = o.w or 420, h = o.h or 460 })
	end)
end

return M
