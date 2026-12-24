extends Node
## Monetization + retention: purchases, ads, speed boost, daily rewards, daily tasks, offline earnings.
## Saved separately from the village (user://thornholt_store.json) so purchases survive new campaigns.
##
## PROVIDERS: everything goes through show_rewarded(), show_interstitial() and purchase().
## Right now they run in TEST MODE (a fake 5-second ad screen and fake purchases).
## To go live, fill in the _real_* functions marked TODO (see README "Going live").

const PATH := "user://thornholt_store.json"
const BOOST_MINUTES := 30
const INTERSTITIAL_GAP := 8 * 60       # seconds between forced ads, at most
const INTERSTITIAL_GRACE := 10 * 60    # no forced ads in a player's first 10 minutes of play
const OFFLINE_CAP_H := 3.0

# Product catalogue. Use these same ids in App Store Connect / Google Play Console.
const PRODUCTS := {
	"hv_hourglass": {"title": "Royal Hourglass", "price": "$2.99", "desc": "Unlock 2x and 4x speed forever.", "kind": "perm"},
	"hv_noads": {"title": "No Ads", "price": "$3.99", "desc": "No more ad breaks, and every ad bonus is free without watching.", "kind": "perm"},
	"hv_starter": {"title": "Founder's Chest", "price": "$1.99", "desc": "300 gold, 100 food, 100 wood and 2 settlers. One time only.", "kind": "once"},
	"hv_gold_s": {"title": "Pouch of Gold", "price": "$0.99", "desc": "150 gold", "kind": "gold", "gold": 150},
	"hv_gold_m": {"title": "Chest of Gold", "price": "$4.99", "desc": "900 gold", "kind": "gold", "gold": 900},
	"hv_gold_l": {"title": "King's Treasury", "price": "$9.99", "desc": "2000 gold", "kind": "gold", "gold": 2000},
}

# 7-day login calendar. Missing a day resets the streak to day 1.
const DAILY := [
	{"gold": 20},
	{"food": 30, "wood": 20},
	{"boost": 30},
	{"gold": 40},
	{"wood": 50, "stone": 30},
	{"gold": 60, "food": 40},
	{"gold": 100, "settlers": 2},
]

# Daily tasks: [kind, amount, label]. Counted from lifetime counters (see count()).
const TASKS := [
	["wood", 40, "Gather %d wood"],
	["stone", 25, "Quarry %d stone"],
	["fish", 20, "Catch %d fish"],
	["food", 50, "Bring in %d food"],
	["harvest", 2, "Reap %d wheat fields"],
	["build", 2, "Finish %d buildings"],
	["plank", 10, "Saw %d planks"],
	["trade", 3, "Make %d trades"],
	["bury", 1, "Bury %d of the dead"],
	["birth", 1, "Welcome %d newborn"],
]

var game
var data := {}
var _ad_cb: Callable
var _ad_layer: CanvasLayer
var _ad_label: Label
var _ad_left := 0.0
var _session_play := 0.0

func _ready() -> void:
	load_data()

func now() -> float:
	return Time.get_unix_time_from_system()

func today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]

func load_data() -> void:
	data = {"owned": {}, "boost_until": 0.0, "last_daily": "", "streak": 0, "last_inter": 0.0, "played": 0.0,
		"life": {}, "tasks_day": "", "tasks": [], "first_seen": now()}
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(d) == TYPE_DICTIONARY:
				data.merge(d, true)

func save_data() -> void:
	if game != null and game.autotest:
		return
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH))

func owns(id: String) -> bool:
	return bool(data.owned.get(id, false))

func no_ads() -> bool:
	return owns("hv_noads")

# ------------------------------------------------ speed gate
func can_speed(s: int) -> bool:
	return s <= 1 or owns("hv_hourglass") or boost_left() > 0.0

func boost_left() -> float:
	return maxf(0.0, float(data.boost_until) - now())

func add_boost(minutes: int) -> void:
	data.boost_until = maxf(float(data.boost_until), now()) + minutes * 60.0
	save_data()

# ------------------------------------------------ ads
## Rewarded ad: the player chooses to watch; on_done(true) when they earned the reward.
func show_rewarded(placement: String, on_done: Callable) -> void:
	if no_ads():
		on_done.call(true)
		return
	if _has_real_ads():
		_real_rewarded(placement, on_done)
		return
	_test_ad("Rewarded ad (test mode)", on_done)

## Interstitial: only at natural breaks, rate-limited, never for No Ads owners or brand-new players.
func maybe_interstitial(placement: String) -> void:
	if no_ads() or float(data.played) < INTERSTITIAL_GRACE:
		return
	if now() - float(data.last_inter) < INTERSTITIAL_GAP:
		return
	data.last_inter = now()
	save_data()
	if _has_real_ads():
		_real_interstitial(placement)
		return
	_test_ad("Ad break (test mode)", func(_ok): pass)

func _test_ad(title: String, on_done: Callable) -> void:
	_ad_cb = on_done
	_ad_left = 5.0 if not (game != null and game.autotest) else 0.0
	if _ad_layer == null:
		_ad_layer = CanvasLayer.new()
		_ad_layer.layer = 50
		add_child(_ad_layer)
		var bg := ColorRect.new()
		bg.color = Color(0.05, 0.05, 0.06, 0.96)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_STOP
		_ad_layer.add_child(bg)
		_ad_label = Label.new()
		_ad_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		_ad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_ad_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_ad_label.add_theme_font_size_override("font_size", 34)
		_ad_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
		_ad_layer.add_child(_ad_label)
	_ad_layer.visible = true
	_ad_label.text = "%s\n\n%d" % [title, int(ceil(_ad_left))]
	_ad_label.set_meta("title", title)
	if _ad_left <= 0.0:
		_finish_test_ad()

func _process(delta: float) -> void:
	if game != null and not game.modal and not game.S.is_empty():
		data.played = float(data.played) + delta
		_session_play += delta
		if _session_play > 30.0:
			_session_play = 0.0
			save_data()
	if _ad_layer != null and _ad_layer.visible:
		_ad_left -= delta
		_ad_label.text = "%s\n\n%d" % [_ad_label.get_meta("title", "Ad"), maxi(0, int(ceil(_ad_left)))]
		if _ad_left <= 0.0:
			_finish_test_ad()

func _finish_test_ad() -> void:
	_ad_layer.visible = false
	var cb := _ad_cb
	_ad_cb = Callable()
	if cb.is_valid():
		cb.call(true)

# ------------------------------------------------ purchases
## on_done(true) when the purchase went through and has been granted.
func purchase(id: String, on_done: Callable) -> void:
	if not PRODUCTS.has(id):
		on_done.call(false)
		return
	if PRODUCTS[id].kind == "once" and owns(id):
		on_done.call(false)
		return
	if _has_real_store():
		_real_purchase(id, on_done)
		return
	# TEST MODE: purchases always succeed.
	_grant(id)
	on_done.call(true)

func _grant(id: String) -> void:
	var p: Dictionary = PRODUCTS[id]
	match String(p.kind):
		"perm", "once":
			data.owned[id] = true
	if game != null and not game.S.is_empty():
		var S: Dictionary = game.S
		if p.kind == "gold":
			S.res.gold = int(S.res.gold) + int(p.gold)
		if id == "hv_starter":
			S.res.gold = int(S.res.gold) + 300
			S.res.food = int(S.res.food) + 100
			S.res.wood = int(S.res.wood) + 100
			game.grant_settlers(2)
		game.ui.update_hud(true)
	save_data()

func restore_purchases(on_done: Callable) -> void:
	if _has_real_store():
		_real_restore(on_done)
		return
	on_done.call(true)

# ------------------------------------------------ daily login reward
func daily_ready() -> bool:
	return String(data.last_daily) != today()

func daily_day() -> int:
	# which calendar day (0..6) the next claim is
	var yesterday := Time.get_date_string_from_unix_time(int(now()) - 86400)
	var st := int(data.streak)
	if String(data.last_daily) != yesterday and String(data.last_daily) != today():
		st = 0
	return st % 7

func claim_daily(doubled: bool) -> Dictionary:
	if not daily_ready():
		return {}
	var day := daily_day()
	var reward: Dictionary = DAILY[day].duplicate()
	if doubled:
		for k in reward:
			reward[k] = int(reward[k]) * 2
	data.streak = day + 1
	data.last_daily = today()
	_apply_reward(reward)
	save_data()
	return reward

func _apply_reward(r: Dictionary) -> void:
	if game == null or game.S.is_empty():
		return
	var S: Dictionary = game.S
	for k in r:
		if k == "boost":
			add_boost(int(r[k]))
		elif k == "settlers":
			game.grant_settlers(int(r[k]))
		elif S.res.has(k):
			S.res[k] = int(S.res[k]) + int(r[k])
	game.ui.update_hud(true)

static func reward_text(r: Dictionary) -> String:
	var parts: Array = []
	for k in r:
		if k == "boost":
			parts.append("%d min fast speed" % int(r[k]))
		elif k == "settlers":
			parts.append("%d settlers" % int(r[k]))
		else:
			parts.append("%d %s" % [int(r[k]), k])
	return ", ".join(parts)

# ------------------------------------------------ daily tasks
func count(kind: String, n: int = 1) -> void:
	data.life[kind] = int(data.life.get(kind, 0)) + n

func ensure_tasks() -> void:
	if String(data.tasks_day) == today() and not data.tasks.is_empty():
		return
	data.tasks_day = today()
	var pool := TASKS.duplicate()
	pool.shuffle()
	var tasks: Array = []
	for t in pool.slice(0, 3):
		tasks.append({"kind": t[0], "need": int(t[1]), "label": String(t[2]) % int(t[1]),
			"base": int(data.life.get(t[0], 0)), "gold": 10 + int(t[1]) % 5 * 2, "done": false})
	data.tasks = tasks
	save_data()

func task_progress(t: Dictionary) -> int:
	return mini(int(t.need), int(data.life.get(t.kind, 0)) - int(t.base))

## Pays out finished tasks; returns the list of labels completed this call.
func check_tasks() -> Array:
	var done: Array = []
	for t in data.tasks:
		if not t.done and task_progress(t) >= int(t.need):
			t.done = true
			if game != null and not game.S.is_empty():
				game.S.res.gold = int(game.S.res.gold) + int(t.gold)
			done.append("%s (+%d gold)" % [t.label, int(t.gold)])
	if not done.is_empty():
		save_data()
	return done

# ------------------------------------------------ offline earnings
## Rough haul per worker per minute while the app is closed (a quarter of live pace).
const OFFLINE_RATE := {"wood": ["wood", 2.0], "stone": ["stone", 1.5], "berry": ["food", 1.5], "fish": ["food", 1.5], "farm": ["food", 2.0]}

func offline_earnings(seconds: float) -> Dictionary:
	if game == null or game.S.is_empty() or seconds < 120.0:
		return {}
	var mins := minf(seconds, OFFLINE_CAP_H * 3600.0) / 60.0
	var out := {}
	for v in game.S.villagers:
		var j: String = v.job.t
		if OFFLINE_RATE.has(j):
			var r: Array = OFFLINE_RATE[j]
			out[r[0]] = int(out.get(r[0], 0)) + int(r[1] * mins)
	return out

# ------------------------------------------------ real SDK hooks (TODO when going live)
func _has_real_ads() -> bool:
	# TODO: return true once an AdMob plugin is installed and initialised, e.g.
	# return Engine.has_singleton("PoingGodotAdMob") (Android) / ClassDB.class_exists("MobileAds")
	return false

func _real_rewarded(_placement: String, on_done: Callable) -> void:
	# TODO: load + show a rewarded ad with your AdMob rewarded unit id, call on_done(true) in the
	# "user earned reward" callback and on_done(false) if it fails to load or is dismissed early.
	on_done.call(false)

func _real_interstitial(_placement: String) -> void:
	# TODO: show a preloaded AdMob interstitial, then preload the next one.
	pass

func _has_real_store() -> bool:
	# TODO: return Engine.has_singleton("GodotGooglePlayBilling") on Android,
	# or Engine.has_singleton("InAppStore") on iOS, once the plugin is set up.
	return false

func _real_purchase(id: String, on_done: Callable) -> void:
	# TODO: start the store purchase for `id`; on a verified successful purchase call _grant(id)
	# then on_done(true); acknowledge/consume gold packs so they can be bought again.
	on_done.call(false)

func _real_restore(on_done: Callable) -> void:
	# TODO: query owned non-consumables (hv_hourglass, hv_noads, hv_starter) and set data.owned.
	on_done.call(false)
