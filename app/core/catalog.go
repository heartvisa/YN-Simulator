package core

// Setting is one line of a mod's SETTINGS table, in words a player gets.
type Setting struct {
	Key   string  `json:"key"`
	Label string  `json:"label"`
	Help  string  `json:"help,omitempty"`
	Kind  string  `json:"kind"` // bool, num
	Min   float64 `json:"min,omitempty"`
	Max   float64 `json:"max,omitempty"`
	Step  float64 `json:"step,omitempty"`
	Scale float64 `json:"scale,omitempty"` // shown = stored * scale
	Pre   string  `json:"pre,omitempty"`
	Unit  string  `json:"unit,omitempty"`
	Test  bool    `json:"test,omitempty"` // only shown to somebody who tests
}

// Rule says where a file or folder of a download goes: by its own name, wherever it sits in the zip.
type Rule struct {
	Name string `json:"-"` // file or folder name (path.Match pattern)
	To   string `json:"-"` // folder beside vodka.exe, "" for that folder itself
	Dir  bool   `json:"-"`
	In   string `json:"-"` // only when it sits right in a folder of this name
	Keep bool   `json:"-"` // leave the one that is there (people's own settings)
}

type Mod struct {
	Folder   string    `json:"folder,omitempty"` // a folder of it people put things in
	ID       string    `json:"id"`
	Page     string    `json:"page"` // mine, setup
	Name     string    `json:"name"`
	By       string    `json:"by,omitempty"`
	Blurb    string    `json:"blurb"`
	Version  string    `json:"version,omitempty"`
	Needs    []string  `json:"needs,omitempty"`
	Better   string    `json:"better,omitempty"`
	URL      string    `json:"url,omitempty"`
	Own      bool      `json:"own,omitempty"`    // comes with its own installer
	Hidden   bool      `json:"hidden,omitempty"` // a helper, not on the lists
	How      string    `json:"how,omitempty"`
	Warn     string    `json:"warn,omitempty"`
	Settings []Setting `json:"settings,omitempty"`
	Main     string    `json:"-"`               // the file its settings are in; a mod that has one comes out of the app itself
	Group    string    `json:"group,omitempty"` // street, fight, money, cars, life
	Park     []string  `json:"-"`               // files set aside while it is on
	Skip     []string  `json:"-"`               // files of a download that stay out
	Files    []string  `json:"-"`               // payload files (mine), relative to vodka.exe's folder
	Switch   []string  `json:"-"`               // files that turn it on (setup): moved away to turn it off
	Rules    []Rule    `json:"-"`
	Get      *Get      `json:"-"` // where the app gets it
	Same     []Edit    `json:"-"` // what makes it act like in this setup
	SameText string    `json:"sameText,omitempty"`
	Look     []string  `json:"-"`              // download names to look for in Downloads (lower case)
	Want     string    `json:"want,omitempty"` // the version that works here, as it is in the download's name
	Bad      string    `json:"-"`              // a version that does not: its program's sha256
	BadText  string    `json:"-"`
}

func pct(k, l, h string) Setting {
	return Setting{Key: k, Label: l, Help: h, Kind: "num", Min: 0, Max: 100, Step: 5, Scale: 100, Unit: "%"}
}
func num(k, l, h string, lo, hi, step float64, unit string) Setting {
	return Setting{Key: k, Label: l, Help: h, Kind: "num", Min: lo, Max: hi, Step: step, Scale: 1, Unit: unit}
}
func yes(k, l, h string) Setting { return Setting{Key: k, Label: l, Help: h, Kind: "bool"} }

const S, L, P = "scripts/", "scripts/lib/", "plugins/"

var Catalog = []Mod{
	{ID: "beef", Group: "street", Page: "mine", Name: "Opps", Needs: []string{"vise"}, Version: "1.1", Main: S + "beef.luau",
		Blurb: "Cross a gang member and he becomes your opp. He remembers, he levels up, and he comes back for you. Runs from an app on your in-game phone.",

		Files: []string{S + "beef.luau", L + "beef_app.luau", L + "beef_base.luau", L + "beef_book.luau", L + "beef_clothes.luau", L + "beef_drop.luau",
			L + "beef_jobs.luau", L + "beef_ride.luau", L + "beef_scene.luau", L + "beef_screen.luau", L + "beef_war.luau", L + "beef_zoe.luau", L + "zoe_notes.luau",
			L + "beef_art.png", L + "beef_faces.png", L + "beef_icon.png"},
		Settings: []Setting{
			num("max_opps", "Most opps at once", "", 1, 4, 1, ""),
			num("rob_hours", "Hours between robberies", "About this long on foot. Higher means it happens less.", 0.5, 12, 0.5, "h"),
			num("slide_hours", "Hours between slides", "How long each opp waits before he comes for you.", 0.5, 12, 0.5, "h"),
			num("thief_hours", "Hours between car thefts", "", 1, 24, 1, "h"),
			pct("dies", "Chance a shot opp dies in the hospital", "If he dies, he's gone for good."),
			num("find_after", "Seconds until he's on your map", "Counted once you're close to him on a slide.", 0, 300, 15, "s"),
			yes("ps_buttons", "PlayStation buttons in the app", "Off shows A and B."),
			{Key: "testing", Label: "Test page", Help: "A page in the phone app that makes things happen right away.", Kind: "bool", Test: true},
		}},
	{ID: "hurt", Group: "fight", Page: "mine", Name: "I'm Bleeding", Needs: []string{"vise"}, Version: "0.6", Main: S + "hurt.luau", Files: []string{S + "hurt.luau"},
		Blurb: "Getting shot stays with you. A bad one leaves you bleeding, Zombix patches you up, and sleep does the rest.",
		Settings: []Setting{
			num("bleed_out_s", "Seconds until you bleed out", "", 30, 600, 10, "s"),
			pct("heal_to", "How far healing gets you", "The rest comes back when you sleep."),
			pct("free_healing", "Health that comes back for free", "0% is none. 100% is the game's normal healing."),
			pct("bad_hit", "How hard a hit has to be to make you bleed", "Part of your full health, lost in 4 seconds."),
			pct("punch_bleed", "Bleeding from punches", "0% turns it off."),
		}},
	{ID: "broke", Group: "money", Page: "mine", Name: "Real Consequences", Needs: []string{"vise"}, Version: "0.5", Main: S + "broke_mode.luau", Files: []string{S + "broke_mode.luau", L + "zoe_notes.luau"},
		Blurb: "Dying and getting locked up cost you cash, guns and a hospital bill.",
		Settings: []Setting{
			pct("lose_when_dead", "Pocket cash you lose when you die", ""),
			pct("lose_when_arrested", "Pocket cash you lose when you're arrested", ""),
			{Key: "always_keep", Label: "Cash you always keep", Kind: "num", Min: 0, Max: 5000, Step: 50, Scale: 1, Pre: "$"},
			yes("lose_dirty", "Lose your dirty money too", "The dirty money ZoeLife keeps. What's in your safe stays."),
			yes("lose_guns", "Lose the guns on you", ""),
			{Key: "bill_base", Label: "Hospital bill", Kind: "num", Min: 0, Max: 100000, Step: 1000, Scale: 1, Pre: "$"},
			{Key: "bill_bank_share", Label: "Plus this much of your bank", Kind: "num", Min: 0, Max: 100, Step: 1, Scale: 100, Unit: "%"},
		}},
	{ID: "robbery", Group: "street", Page: "mine", Name: "Robbery", Needs: []string{"vise"}, Version: "1.2", Main: S + "robbery.luau", Files: []string{S + "robbery.luau", L + "zoe_notes.luau"},
		Blurb: "Somebody can run up on you any time, with no warning. Give it up, run, or fight.",
		Settings: []Setting{
			num("every_hours", "Hours between robberies", "About this long on foot. Higher means it happens less.", 0.5, 24, 0.5, "h"),
			num("rest_hours", "Real hours of peace after one", "", 0, 72, 1, "h"),
			pct("shoots_anyway", "Chance he shoots even if you give it up", ""),
			yes("takes_guns", "He takes your guns too", ""),
			num("time_to_choose", "Seconds you get to decide", "", 2, 15, 1, "s"),
			num("accuracy", "How good his aim is", "", 0, 100, 5, ""),
		}},
	{ID: "defense", Group: "fight", Page: "mine", Name: "Self Defense", Version: "0.2", Main: S + "self_defense.luau", Files: []string{S + "self_defense.luau"}, Needs: []string{"hurt", "vise"},
		Blurb: "Somebody swings on you first, you can fight back without catching stars.",
		Settings: []Setting{
			num("covered_s", "Seconds you're covered after each hit", "", 5, 120, 5, "s"),
			num("most_stars", "Most stars it can clear", "", 0, 5, 1, ""),
		}},
	{ID: "sign", Group: "cars", Page: "mine", Name: "Speed Limit Sign", Needs: []string{"vise"}, Version: "1.0", Main: S + "speed_limit_sign.luau",
		Files:  []string{S + "speed_limit_sign.luau", S + "speed_limit_sign/Roboto-Bold.ttf"},
		Blurb:  "The speed limit and your speed on screen, so you know when you're pushing it.",
		Better: "Made to match Sorry Officer, which pulls you over for speeding.",
		Settings: []Setting{
			yes("show_my_speed", "Show your own speed", ""),
			num("size", "Size", "", 0.5, 2, 0.1, "x"),
			num("ticket_over_mph", "Turns red this far over the limit", "", 0, 40, 1, "mph"),
			num("limit_base_mph", "Added to every limit", "0 here and 1 below gives you the game's own limits.", 0, 80, 5, "mph"),
			num("limit_scale", "Then times this much of the game's limit", "", 0.1, 2, 0.05, "x"),
			yes("only_on_dpad_down", "Only show it on D-pad Down", "Like the minimap."),
		}},

	{ID: "safe", Group: "money", Page: "mine", Name: "House Safe", Needs: []string{"homestead", "vise"}, Version: "1.2", Main: S + "safe.luau", Files: []string{S + "safe.luau", L + "zoe_notes.luau"},
		Blurb:  "The safe in your Homestead house holds clean cash and dirty money. Nobody can touch what's in it.",
		Better: "ZoeLife set up like mine, with Dirty Money on, for the dirty money half.",
		Settings: []Setting{
			{Key: "small_holds", Label: "Small safe holds", Kind: "num", Min: 10000, Max: 1000000, Step: 10000, Scale: 1, Pre: "$"},
			{Key: "big_holds", Label: "Big safe holds", Kind: "num", Min: 100000, Max: 10000000, Step: 100000, Scale: 1, Pre: "$"},
			num("hold_s", "How long you hold the button to open it", "", 0.1, 1.5, 0.05, "s"),
		}},
	{ID: "repair", Group: "money", Page: "mine", Name: "Repair Bill", Needs: []string{"vise"}, Version: "1.0", Main: S + "repair_bill.luau", Files: []string{S + "repair_bill.luau"},
		Blurb: "Fixing a wrecked car costs real money. The worse it is, the more you pay.",
		Settings: []Setting{
			num("multiplier", "How expensive repairs are", "2 is twice as much.", 0.5, 5, 0.25, "x"),
			{Key: "min_bill", Label: "Smallest bill", Kind: "num", Min: 0, Max: 5000, Step: 50, Scale: 1, Pre: "$"},
			{Key: "body_rate", Label: "Bodywork, for each point of damage", Help: "A fully wrecked body is 1,000 points.", Kind: "num", Min: 0, Max: 50, Step: 1, Scale: 1, Pre: "$"},
			{Key: "engine_rate", Label: "Engine, for each point of damage", Kind: "num", Min: 0, Max: 50, Step: 1, Scale: 1, Pre: "$"},
		}},
	{ID: "focus", Group: "cars", Page: "mine", Name: "Franklin's Driving Ability", Needs: []string{"vise"}, Version: "1.1", Main: S + "drive_focus.luau", Files: []string{S + "drive_focus.luau"},
		Blurb: "Time slows down and the car sticks to the road, like Franklin's ability in GTA 5.",
		Settings: []Setting{
			pct("slow", "How fast time goes", "100% is normal."),
			num("seconds", "How long a full bar lasts", "", 5, 60, 1, "s"),
			num("refill_s", "Seconds to fill it back up", "", 5, 120, 5, "s"),
			num("refill_fast_s", "Same, but over 60 mph", "", 5, 120, 5, "s"),
			num("grip", "How hard the tires grip", "1 is the car's own.", 1, 4, 0.1, "x"),
			num("catch", "How fast a slide gets caught", "0 never, 8 right away.", 0, 8, 0.5, ""),
			yes("bar", "Show the bar", ""),
		}},
	{ID: "fair", Group: "fight", Page: "mine", Name: "Fair Fight", Needs: []string{"vise"}, Version: "1.0", Main: S + "fair_fight.luau", Files: []string{S + "fair_fight.luau", L + "heartvisa_settings.luau"},
		Blurb: "Nobody shooting at you is bulletproof. Some people in the game can't be hurt, and this takes that off them.",
		Settings: []Setting{
			num("hits_to_drop", "Rounds until anybody drops", "A shotgun hit counts as 3 and a sniper hit as 6.", 4, 60, 1, ""),
			num("within_s", "In this many seconds", "", 3, 60, 1, "s"),
			yes("in_missions", "In missions too", "Only on people who are fighting you."),
		}},
	{ID: "painstart", Group: "fight", Page: "mine", Name: "Total Pain Fix", Needs: []string{"pain"}, Version: "1.0", Main: "mods/total-pain-late.dll", Files: []string{"mods/total-pain-late.dll"}, Park: []string{"mods/TotalPain.dll"},
		SameText: "Dives stay in slow motion longer. Settings you already changed stay.", Same: []Edit{{File: "Total Pain R61/runtime/pcport_slowmo/total_pain_settings.json", Whole: "same/pain.json", Seed: true, Near: "Total Pain R61/manifest.json"}},
		Blurb: "Makes Total Pain load with Extended Shops and everything else on. It waits until the game is ready, then starts it.",
		How:   "Install Total Pain first. If you update Total Pain later, open this app once before you play. It puts the fix back by itself."},

	{ID: "vise", Get: gh("letilav0/VISE", "v0.9.8", "VISE-Runner-Bundle-0.9.8-windows-x64.zip", "5d1e76c053630d163497635390da769f77dca5f99097079c472ed06bf4919f35", 17525573), SameText: "Room for more mods at once, and what they show on screen stays up with frame generation on.", Same: []Edit{
		{File: "vise.ini", Sect: "vise", Set: map[string]string{"enable_overlay": "true", "frame_gen_compat": "off"}},
		{File: "vise.ini", Find: "", Put: "\n[luau]\nmax_scripts = 64\n", Was: []string{"\n[luau]\nmax_scripts = 32\n"}}},
		Page: "setup", Name: "VISE", By: "letilav0", URL: "https://github.com/letilav0/VISE/releases",
		Blurb: "Runs most of these mods. The app puts it in by itself.", Switch: []string{P + "vise-luau.asi", "vise_core.dll"},
		How:  "Get the one with Runner-Bundle and windows in the name.",
		Warn: "Most of the other mods stop working without it.",
		Skip: []string{P + "vise-textures.asi"},
		Look: []string{"vise-runner-bundle"},
		Rules: []Rule{{Name: "xinput1_4.dll"}, {Name: "vise_core.dll"}, {Name: "vise-bundle.json"}, {Name: "vise.ini", Keep: true},
			{Name: "plugins", Dir: true}, {Name: "scripts", Dir: true}, {Name: "profiles", Dir: true}}},
	{ID: "zoelife", Group: "street", Get: gh("kingsupreme89/ZoeLife", "build13", "ZoeLife-Build13.zip", "7ee7344f3b837808e05e1b5aac6329ed075e53dd1d6a7befa31338ab7e2badad", 2788776), SameText: "The trap phone is on R3 and L1, the plain D-pad goes back to the game, and your steps and directions only show while you hold D-pad Down. Dirty Money is on, so what you make on the corner is dirty until Yaz washes it. It goes with you when you die or get robbed, and opps can take your drugs.", Same: []Edit{
		{File: "shvi/plugins/zoelife_life.ini", Set: map[string]string{"dirty_on": "1"}, Whole: "same/zoelife_life.ini"},
		{File: "shvi/plugins/zoelife.ini", Set: map[string]string{"game_help_box": "0", "dirty_threshold": "2000000000"}},
		{File: "shvi/plugins/zoelife.asi", Patch: "same/zoelife.json"}},
		Page: "setup", Name: "ZoeLife", By: "kingsupreme89", URL: "https://github.com/kingsupreme89/ZoeLife/releases",
		Blurb: "The whole drug game: corners, clients, a trap phone, turf, a crew, trap houses and car meets.", Switch: []string{"shvi/plugins/zoelife.asi"},
		Look:  []string{"zoelife"},
		Rules: []Rule{{Name: "zoelife.ini", To: "shvi/plugins", Keep: true}, {Name: "shvi", Dir: true}, {Name: "xinput1_4.dll"}}},
	{ID: "euphoria", Group: "fight", Get: gh("Agnaren/agiis-euphoria", "v7.5.4", "Agiis-Euphoria-v7.5.4.zip", "a38faf80c2338ae4e7913e86ef214533843de76b1077a496f01c393eb450c18b", 261248), URL: "https://github.com/Agnaren/agiis-euphoria/releases", SameText: "My damage settings: head shots drop people quick, more people fall, more blood, nobody gets revived, and no slow motion when you get knocked out. Its menu opens with F12. Settings you already changed stay.", Same: []Edit{
		{File: "scripts/.data/agiis_euphoria.json", Whole: "same/euphoria.json", Seed: true}},
		Page: "setup", Name: "Agii's Euphoria", By: "Agnar", Needs: []string{"vise"},
		Blurb: "People stagger, crawl, beg and fight back like real people.", Switch: []string{S + "agiis_euphoria.luau", P + "AgiisCompatibility.asi"},
		Look: []string{"euphoria"}, Rules: []Rule{{Name: "agiis_euphoria.luau", To: "scripts"}, {Name: "agiis_euphoria_*.luau", To: "scripts/lib"}, {Name: "AgiisCompatibility.asi", To: "plugins"}}},
	{ID: "officer", Group: "cars", Get: gh("keiranross/SorryOfficer", "v1.3.1", "sorryofficer.luau", "5334f9b63d0ef4ef11836b89ca18b7af01ec395c2a5c3ca2df00a394530708a6", 180028), SameText: "Higher speed limits, the same as the Speed Limit Sign, no extra cop cars, and one speed sign instead of two.", Same: []Edit{
		{File: "scripts/sorryofficer.luau", Find: "\tspeed_slack_mph = 8,", Put: "\tspeed_slack_mph = 10,\n\t-- Local change: faster limits than the game's own: base + scale x the game's\n\t-- limit, to the nearest 5 (30 -> 65, 45 -> 75, 65 -> 85). 0 and 1 for the\n\t-- game's own. Keep both the same as in speed_limit_sign.luau.\n\tlimit_base_mph = 50,\n\tlimit_scale = 0.55,"},
		{File: "scripts/sorryofficer.luau", Find: "\textra_patrols = 4,", Put: "\textra_patrols = 0,"},
		{File: "scripts/sorryofficer.luau", Find: "\tspeed_sign = true,", Put: "\tspeed_sign = false,"},
		{File: "scripts/sorryofficer.luau", Find: "local SLACK = num(\"speed_slack_mph\", 8, 0, 50) / MPH -- m/s\n", Put: "local SLACK = num(\"speed_slack_mph\", 8, 0, 50) / MPH -- m/s\nlocal LIMIT_BASE = num(\"limit_base_mph\", 0, 0, 150)\nlocal LIMIT_SCALE = num(\"limit_scale\", 1, 0, 3)\n"},
		{File: "scripts/sorryofficer.luau", Find: "\tend\n\tlocal v = speed(mine)\n\tlocal over = v - limit", Put: "\tend\n\tlimit = math.round((LIMIT_BASE + LIMIT_SCALE * limit * MPH) / 5) * 5 / MPH\n\tlocal v = speed(mine)\n\tlocal over = v - limit"}},
		Page: "setup", Name: "Sorry Officer", By: "keiranross", URL: "https://github.com/keiranross/SorryOfficer/releases", Needs: []string{"vise"},
		Blurb: "Cops pull you over for speeding and running red lights. Take the ticket or take off.", Switch: []string{S + "sorryofficer.luau"},
		Look: []string{"sorryofficer", "sorry-officer"}, Rules: []Rule{{Name: "sorryofficer.luau", To: "scripts"}}},
	{ID: "contractor", Group: "street", Get: gh("ZazaTsar/the-contractor", "v2.0-beta.9", "The-Contractor-by-ZazaTsar-v2.0-beta.9.zip", "29354866943513df5f3ff27ebed1ba3980028e9074696e004863f73c8d92d337", 4116138), SameText: "Disguises, the whistle and the coin moved to L2 and the D-pad, so they stay out of ZoeLife's way. Its own laying down is off, since Prone Firing does that.", Same: []Edit{
		{File: "scripts/contractor_cover.luau", Find: "\tpad = { 0xD1, 0xD2 },", Put: "\tpad = { 0xC9, 0xCE },"},
		{File: "scripts/contractor_cover.luau", Find: "\ttap = { 0xC6 },", Put: "\ttap = {},"},
		{File: "scripts/contractor_moves.luau", Find: "\twhistle_pad = { 0xD2, 0xCD },", Put: "\twhistle_pad = { 0xC9, 0xCD },"},
		{File: "scripts/contractor_moves.luau", Find: "\tcoin_pad = { 0xD2, 0xCE },", Put: "\tcoin_pad = { 0xC9, 0xCC },"},
		{File: "scripts/contractor_moves.luau", Find: "\tprone = true,", Put: "\tprone = false,"},
		{File: "scripts/lib/contractor_keys.luau", Find: "dis_pad = { 0xD1, 0xD2 }, dis_key = { 0x42 }, tap_pad = { 0xC6 }", Put: "dis_pad = { 0xC9, 0xCE }, dis_key = { 0x42 }, tap_pad = {}"}},
		Page: "setup", Name: "The Contractor", By: "ZazaTsar", URL: "https://github.com/ZazaTsar/the-contractor/releases", Needs: []string{"vise"},
		Blurb:  "Hit contracts on your phone, plus disguises off anybody you drop.",
		Switch: []string{S + "contractor.luau", S + "contractor_cover.luau", S + "contractor_moves.luau", P + "contractor-dress.asi", P + "contractor-pay.asi"},
		Look:   []string{"contractor"},
		Rules: []Rule{{Name: "contractor_*", In: "lib", To: "scripts/lib"}, {Name: "disguise", To: "scripts/lib/disguise", Dir: true}, {Name: "contractor*.luau", In: "scripts", To: "scripts"}, {Name: "contractor-dress.asi", To: "plugins"}, {Name: "contractor-pay.asi", To: "plugins"}, {Name: "contractor-helper.bin", To: "plugins"},
			{Name: "contractor.readme.txt", To: "scripts"}}},
	// The small plugin the Opps app reads controllers through. It comes inside The Contractor's download.
	{ID: "pad", Hidden: true, Get: gh("ZazaTsar/the-contractor", "v2.0-beta.5", "The-Contractor-by-ZazaTsar-v2.0-beta.5.zip", "5e0ec6d2d33a2226386e89160a4371ac59ea35b51328ccc2c0341b89786ea841", 2753040),
		Page: "setup", Name: "Controller helper", By: "Drug Dealer mod", URL: "https://github.com/ZazaTsar/the-contractor/releases", Needs: []string{"vise"},
		Blurb: "Lets the Opps app read your controller.", Switch: []string{P + "drug-inv.asi"},
		Rules: []Rule{{Name: "drug-inv.asi", To: "plugins"}}},
	{ID: "homestead", Group: "life", Page: "setup", Name: "Homestead", By: "seven", Own: true, URL: "https://git.gtahub.st/seven/homestead",
		Blurb: "Buy houses and garages, furnish them, park your cars and adopt a pet.", Switch: []string{"mods/homestead.dll"}, How: "Homestead has its own installer. Run it, press Install next to your game, and keep this app open. It puts House Safe in by itself a few seconds after.",
		Look: []string{"homestead"}, Rules: []Rule{{Name: "homestead.dll", To: "mods"}, {Name: "Homestead", To: "mods/Homestead", Dir: true}}},
	{ID: "shops", Group: "life", Get: gh("iMex6K/ExtendedShops", "v1.3.0", "ExtendedShops-1.3.0.zip", "e8d62cec274294463e55f9bc1a8611d6abde62c007d1c57a90ad78000c4bc234", 19168927), SameText: "Every shop has every style, and the setup questions are already answered. Its warning about VISE and ViceHook stays off, since here the two run together fine. Settings you already have stay.", Same: []Edit{{File: "plugins/ExtendedShops/ExtendedShops.ini", Whole: "same/shops.ini", Seed: true}, {File: "plugins/ExtendedShops/data/install_check_seen.txt", Exact: true, Whole: "same/shops_seen.txt"}},
		Look: []string{"extendedshops-"}, Rules: []Rule{{Name: "ExtendedShops.ini", To: "plugins/ExtendedShops", Keep: true}, {Name: "plugins", Dir: true}, {Name: "scripts", Dir: true}},
		Page: "setup", Name: "Extended Shops", By: "iMex6K", URL: "https://github.com/iMex6K/ExtendedShops/releases", Needs: []string{"vise"},
		Blurb: "More haircuts, tattoos, grills and nails in the game's own shops, and the clothes people wear on the street.", Switch: []string{P + "ExtendedShops.asi"}},
	{ID: "modmee", Group: "life", Get: gh("Modmee/modmee-character-editor", "v0.42.3", "ModmeeCharacterEditor-0.42.3-Universal.zip", "3d6f472f3e3835e077ae96d71bffb284e203d87ecf0c2feb2ddcbd83f8f0f4de", 20886770),
		SameText: "The settings that keep your hair and outfits from getting reset. Yours stay if you already have some.", Same: []Edit{{File: "plugins/modmee.ini", Whole: "same/modmee.ini", Seed: true}},
		Page: "setup", Name: "ModMee", By: "Modmee", URL: "https://github.com/Modmee/modmee-character-editor/releases", Needs: []string{"vise"},
		Blurb: "A full character editor. Change your face, body, hair, tattoos and clothes anywhere.", Switch: []string{P + "modmee.asi"}, Look: []string{"modmee"},
		Rules: []Rule{{Name: "modmee.ini", To: "plugins", Keep: true}, {Name: "modmee_core", To: "plugins/modmee_core", Dir: true}, {Name: "modmee*.asi", In: "plugins", To: "plugins"}, {Name: "modmee*.txt", In: "plugins", To: "plugins", Keep: true}, {Name: "modmee*.tsv", In: "plugins", To: "plugins"}}},
	{ID: "money", Group: "money", Get: gh("Neocromicon/BetterMoneyTransfer", "v0.2.2", "BetterMoneyTransfer-v0.2.2.zip", "5db4f952b9e970888e057a87959892e412b7e4f1ce8fb5f933deafdb2078e393", 139381),
		Page: "setup", Name: "Better Money Transfer", By: "Neocromicon", URL: "https://github.com/Neocromicon/BetterMoneyTransfer/releases",
		Blurb: "Type the exact amount at the ATM.", Switch: []string{"mods/BetterMoneyTransfer.dll"}, Look: []string{"bettermoneytransfer"},
		Rules: []Rule{{Name: "BetterMoneyTransfer.dll", To: "mods"}}},
	{ID: "vibrant", Group: "cars", Get: gh("properrrr/VIbrant", "v0.14.2", "VIbrant-v0.14.2.zip", "f01e01182592916453d56f5bc1dbe9ad24aaaa9603a6a0f4475e75ffe1eec9b1", 256057), SameText: "Its menu hides by itself, and End and Page Down don't change your lights by accident.", Same: []Edit{
		{File: "plugins/VIbrant.ini", Find: "EndFactoryCycle=1", Put: "EndFactoryCycle=0"},
		{File: "plugins/VIbrant.ini", Find: "PageDownFactoryPrevious=1", Put: "PageDownFactoryPrevious=0"},
		{File: "plugins/VIbrant.ini", Find: "AutoHideSeconds=0", Put: "AutoHideSeconds=5"}},
		Page: "setup", Name: "VIbrant", By: "properrrr", URL: "https://github.com/properrrr/VIbrant/releases", Needs: []string{"vise"},
		Blurb: "Up to 15 police light patterns you switch while you drive a cop car.", Switch: []string{P + "VIbrant.asi"}, Look: []string{"vibrant"},
		Rules: []Rule{{Name: "VIbrant.asi", To: "plugins"}, {Name: "VIbrant.ini", To: "plugins", Keep: true}}},
	{ID: "weather", Group: "life", Page: "setup", Name: "VarIable Weather", By: "Adstar123", URL: "https://github.com/Adstar123/VarIable-Weather-Everywhere/releases",
		Get:   gh("Adstar123/VarIable-Weather-Everywhere", "v0.2.2", "VarIable-Weather-Everywhere-0.2.2.zip", "227399be54e886dd4c35cc80538c72b5fa0945bb59bdd7e61a9931d707eb2a80", 199926),
		Blurb: "Storms, fog, thunder and hurricanes instead of sun every day.", Switch: []string{"mods/VarIableWeather.dll"}, Look: []string{"variableweather"},
		Rules: []Rule{{Name: "VarIableWeather.dll", To: "mods"}, {Name: "VarIableWeather.ini", To: "mods", Keep: true}}},
	{ID: "radio", Group: "life", Page: "setup", Name: "Our Radio", By: "Salutatorian", URL: "https://github.com/Salutatorian/our-radio/releases", Needs: []string{"vise"},
		Get:      gh("Salutatorian/our-radio", "v0.2.0", "our-radio.asi", "aee32de6d9623a5d93b7508a1eef138c4caef1e3273005374a17f9173cc356e7", 2167296),
		SameText: "It checks the radio less often, so it's easier on your FPS.", Same: []Edit{{File: "mods/our-radio.asi", Patch: "same/radio.json"}},
		Folder: "mods/our-radio/music", Blurb: "Your own music on the car radio, on your own station.", Switch: []string{"mods/our-radio.asi"}, Look: []string{"our-radio", "ourradio"},
		Rules: []Rule{{Name: "our-radio.asi", To: "mods"}, {Name: "our-radio", To: "mods/our-radio", Dir: true}}},
	{ID: "prone", Group: "fight", Get: gh("Zyder99/worldsmith-prone-firing", "vise-0.1.0", "prone-firing-vise-0.1.0.zip", "b7b6012caf8930959303dc8a8f18ee7afe5fa51481f61c508681445797b75361", 247640), SameText: "You lay down with the mute button on a PS5 controller, or Delete on a keyboard, since Total Pain uses F3. Plus a fix so it still works when another mod got to the game first.", Same: []Edit{
		{File: "plugins/prone-firing.ini", Set: map[string]string{"key": "2E", "pad": "5"}, Whole: "same/prone-firing.ini"},
		{File: "plugins/prone-firing.asi", Patch: "same/prone.json"}},
		Page: "setup", Name: "Prone Firing", By: "Zyder", URL: "https://github.com/Zyder99/worldsmith-prone-firing/releases", How: "Get the small one with vise in the name.", Needs: []string{"vise"}, Blurb: "Lay down and shoot from the ground.", Switch: []string{P + "prone-firing.asi"}, Look: []string{"prone"},
		Rules: []Rule{{Name: "prone-firing.asi", To: "plugins"}, {Name: "prone-firing.ini", To: "plugins", Keep: true}}},
	{ID: "arms", Group: "street", Page: "setup", Name: "Underground Arms Dealer", By: "sylvester", URL: "https://libertycity.net/files/gta-6/250607-underground-arms-dealer-illegal-weapon.html", Needs: []string{"vise"},
		SameText: "You buy guns with clean cash only, buyers pay you in dirty money you can lose, and its phone safe is gone, so your house safe is the only one. Its phone is on R1 and the D-pad.", Same: []Edit{{File: "scripts/vente_armes.luau", Patch: "same/arms.json"}},
		Blurb: "Buy guns from a supplier, sell them around the city, supply gangs and rob gun stores.", Switch: []string{S + "vente_armes.luau"}, Look: []string{"underground-arms-dealer", "vente_armes"},
		Rules: []Rule{{Name: "vente_armes.luau", To: "scripts"}, {Name: "vente_armes", To: "scripts/vente_armes", Dir: true}}},
	{ID: "bounty", Group: "street", Page: "setup", Name: "Bounty Hunters", By: "Vadim Pavliukevich", URL: "https://libertycity.net/files/gta-6/250958-bounty-hunters.html", Needs: []string{"vise"},
		Blurb: "Getting away from the cops isn't the end of it. Your bounty stays, and hunters come for it.", Switch: []string{S + "bounty-hunters.luau"}, Look: []string{"bounty-hunters", "bounty_hunters"},
		Rules: []Rule{{Name: "bounty-hunters.luau", To: "scripts"}, {Name: "bh_*.wav", To: "scripts/lib"}}},
	{ID: "pain", Group: "fight", Page: "setup", Name: "Total Pain", By: "Reality Overlay", Own: true, URL: "https://github.com/realityoverlaystudio/GTA-VI-Total-Pain-MOD/releases/tag/r61-beta", Better: "Total Pain Fix",
		Blurb: "Max Payne dives in slow motion, combat rolls and a pistol in each hand.", Switch: []string{"Total Pain R61/TotalPain.component"},
		How: "Total Pain has its own installer. Run it, pick your VODKA folder and press Install. Keep this app open. It puts Total Pain Fix in by itself a few seconds after."},
	{ID: "slide", Group: "fight", Page: "setup", Name: "Slide", By: "undefined20m", URL: "https://libertycity.net/files/gta-6/250750-slide-mod.html", Needs: []string{"vise"}, Version: "0.36.0", Main: S + "slide.luau",
		Files: []string{S + "slide.luau", S + "slide/LICENSE.txt", S + "slide/README.txt"},
		Blurb: "Slide along the ground while you run, and shoot while you do it. This copy is changed to work with a PS5 controller."},
	{ID: "selector", Group: "fight", Page: "setup", Name: "Selector", By: "eyedeuh", URL: "https://github.com/eyedeuh/SELECTOR/releases", How: "Its maker wants you to get it from his page. Download the zip and come back.",
		Blurb: "Full auto, three-round burst or single shots on any automatic.", Switch: []string{"mods/Selector.asi"}, Look: []string{"selector"}, Needs: []string{"vise"},
		Rules: []Rule{{Name: "Selector.asi", To: "mods"}, {Name: "selector.ini", To: "mods/Selector", Keep: true}, {Name: "Selector", To: "mods/Selector", Dir: true}}},
	{ID: "gunecho", Group: "fight", Page: "setup", Name: "GunEcho", By: "AndrewFathMods", URL: "https://libertycity.net/files/gta-6/250357-gunshot-sound-improvements-gsi-enhanced.html", Needs: []string{"vise"},
		SameText: "A little quieter, so shots don't sound doubled.", Same: []Edit{{File: "mods/GunEcho.ini", Set: map[string]string{"volume": "0.5", "shot_boost": "0.7", "body": "0.25"}, Whole: "same/gunecho.ini"}},
		Blurb: "Gunshots hit harder, echo off the walls around you, and bullets whiz past.", Switch: []string{"mods/GunEcho.asi"}, Look: []string{"gunshot-sound", "gunecho"},
		Rules: []Rule{{Name: "GunEcho.asi", To: "mods"}, {Name: "GunEcho.ini", To: "mods", Keep: true}}},
	{ID: "damage", Group: "cars", Page: "setup", Name: "Realistic Damage", By: "Loronso", URL: "https://libertycity.net/files/gta-6/250711-realistic-damage-realistic-vehicle.html", Needs: []string{"vise"},
		Blurb: "Cars crumple for real, and a messed up engine keeps getting worse until it dies.", Switch: []string{P + "RealisticDamage.asi"}, Look: []string{"realistic-damage", "realisticdamage"},
		Rules: []Rule{{Name: "RealisticDamage.asi", To: "plugins"}, {Name: "RealisticDamage.ini", To: "plugins/RealisticDamage", Keep: true}}},
	{ID: "logos", Group: "cars", Page: "setup", Name: "Real Car Logos", By: "robin00795", Own: true, URL: "https://github.com/robin00795/gta6-real-car-logos/releases",
		Blurb: "Real brands, badges and names on the cars.", Switch: []string{"mods/carswap.dll"}, How: "It has its own installer. Unzip the download and run Installer.bat. It needs about 3 GB of space."},
	{ID: "bags", Group: "cars", Page: "setup", Name: "Back Seat Bags", By: "reDragX", URL: "https://libertycity.net/files/gta-6/250296-put-stash-bags-in-the-back-seat.html", Needs: []string{"vise"}, Version: "1.0.0", Main: S + "back_seat_bags.luau",
		Files: []string{S + "back_seat_bags.luau", L + "back_seat_bags_config.luau"},
		Blurb: "Put stash bags on the back seats, not just in the trunk."},
	{ID: "backpack", Group: "life", Page: "setup", Name: "Kingy's Functional Backpack", By: "Kingy420", URL: "https://libertycity.net/files/gta-6/251015-kingys-functional-backpack-wearable.html", Needs: []string{"vise"},
		SameText: "It opens with Del on the number pad, since other mods use F2.", Same: []Edit{{File: "mods/Backpack.ini", Set: map[string]string{"MenuKey": "110"}, Whole: "same/backpack.ini"}},
		Blurb: "A real backpack for guns, vests, ammo and outfits. Drop it and it stays there.", Switch: []string{"mods/Backpack.asi"}, Look: []string{"functional-backpack", "backpack"},
		Rules: []Rule{{Name: "Backpack.asi", To: "mods"}, {Name: "Backpack.ini", To: "mods", Keep: true}, {Name: "Backpack", To: "mods/Backpack", Dir: true}}},
	{ID: "tamed", Group: "life", Page: "setup", Name: "TAMED", By: "eyedeuh", URL: "https://github.com/eyedeuh/TAMED/releases/tag/0.7.44-beta", How: "Its maker wants you to get it from his page. The button takes you to 0.7.44, the one that works with this setup. Download that zip and come back.", Want: "0.7.44", Bad: "0d678279d54c8a1364759e526977c77fecda6997cd12aa34e52a59eeaf7f262a", BadText: "You have TAMED 0.7.51. Its PETS tab doesn't show up with the rest of this setup. Open its page, download 0.7.44, and put that one in. Your pet stays.", Needs: []string{"vise"},
		Blurb: "A dog, or one of dozens of other animals, that rides with you and does what you say.", Switch: []string{"mods/TAMED.asi"}, Look: []string{"tamed"},
		Rules: []Rule{{Name: "TAMED.asi", To: "mods"}, {Name: "settings.ini", In: "TAMED", To: "mods/TAMED", Keep: true}, {Name: "TAMED", To: "mods/TAMED", Dir: true}}},
	{ID: "saved", Group: "life", Page: "setup", Name: "Load Where Saved", By: "utachiwana", URL: "https://github.com/utachiwana/gta6-load-where-saved/releases", Needs: []string{"vise"},
		Get:   gh("utachiwana/gta6-load-where-saved", "v1.1.0", "load-where-saved-v1.1.0.zip", "7e2cf6e1d6f5a8e0a69c0f4dcd9adeb023851e25cf9257de5090bd72ee26a9a7", 92507),
		Blurb: "Load in right where you saved, with your cars where you left them.", Switch: []string{P + "load-where-saved.asi"}, Look: []string{"load-where-saved"},
		Rules: []Rule{{Name: "load-where-saved.asi", To: "plugins"}, {Name: "load-where-saved.ini", To: "plugins", Keep: true}}},
}

func Find(id string) *Mod {
	for i := range Catalog {
		if Catalog[i].ID == id {
			return &Catalog[i]
		}
	}
	return nil
}
