extends Node
## Game flow: title -> HQ -> briefing -> mission -> results -> gate home to HQ -> road stop -> next briefing.

const BattleScene := preload("res://scenes/battle.tscn")
const HudScript := preload("res://scripts/hud.gd")
const ShopScript := preload("res://scripts/shop.gd")
const DebriefScript := preload("res://scripts/debrief.gd")
const HqScript := preload("res://scripts/hq.gd")
const WarRoomScript := preload("res://scripts/war_room.gd")
const OperatorCall := preload("res://scripts/operator_call.gd")
const DraftScript := preload("res://scripts/draft.gd")
const Diary := preload("res://scripts/diary.gd")

var battle: Battle = null
var hud: CanvasLayer = null
var screen: Control = null
var ui_layer: CanvasLayer
var speed := 1.0
var shot_key: Node = null
var battle_t0 := 0  # H3: when this mission started, for the playtest diary

var call_layer: CanvasLayer = null
var pending_call: Array = []   # C4: radio lines waiting for the squad to hit the ground
var pending_intro = -1

func _ready() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	shot_key = Diary.ShotKey.new()  # H1: F12 screenshots
	add_child(shot_key)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--speed="):
			speed = float(a.substr(8))
	if args.has("--iatest"):
		return  # the test harness drives everything
	show_title()

func clear() -> void:
	Run.sway_mul = 1.0   # a biome's sway rule only lasts while its battle is up
	if screen != null:
		screen.queue_free()
		screen = null
	if battle != null:
		battle.queue_free()
		battle = null
	if hud != null:
		hud.queue_free()
		hud = null

const BACK_WORDS := ["BACK", "DONE", "CLOSE", "CANCEL", "STAY"]

func _input(ev: InputEvent) -> void:
	## Right-click is always cancel / back: outside battle (and over the battle's deck viewer or
	## a field Dossier) it does exactly what Esc does. In the field the battle keeps it for
	## cancelling an armed card.
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT):
		return
	if battle != null and is_instance_valid(battle) and not field_overlay():
		return
	get_viewport().set_input_as_handled()
	for down in [true, false]:
		var k := InputEventKey.new()
		k.keycode = KEY_ESCAPE
		k.physical_keycode = KEY_ESCAPE
		k.pressed = down
		Input.parse_input_event(k)

func field_overlay() -> bool:
	## The deck viewer or a read-only Dossier is open over the battle.
	if hud == null or not is_instance_valid(hud):
		return false
	if hud.deck_open:
		return true
	return hud.get_children().any(func(c): return c is Control and c.get("readonly") != null)

func _unhandled_input(ev: InputEvent) -> void:
	## Esc that no screen used goes back: it presses the screen's BACK / DONE / CLOSE / CANCEL
	## (or << ...) button, the topmost one that's showing.
	## With no way back (HQ itself, the debrief, the results) it opens the game menu instead.
	if not (ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE) or battle != null:
		return
	var bt = back_button(ui_layer)
	if bt != null:
		get_viewport().set_input_as_handled()
		Sfx.play("click")
		bt.pressed.emit()
	elif menu_ok():
		get_viewport().set_input_as_handled()
		open_menu()

var menu_layer: CanvasLayer = null

func menu_ok() -> bool:
	## The game menu opens over any screen but the title (which has its own buttons for all of it).
	if get_tree().paused or battle != null or screen == null or not is_instance_valid(screen):
		return false
	return not (screen is Screen and screen.mode == "title")

func open_menu() -> Control:
	## The game menu outside battle: save, settings, controls, report a bug, quit. It pauses the
	## screen underneath and sits over everything, the operator's tablet included.
	if not menu_ok():
		return null
	Sfx.play("click")
	if menu_layer == null:
		menu_layer = CanvasLayer.new()
		menu_layer.layer = 9
		add_child(menu_layer)
	var pm = HudScript.PauseMenu.new()
	pm.main = self
	menu_layer.add_child(pm)
	get_tree().paused = true
	pm.calls(false)
	return pm


func back_button(n: Node):
	## The last (topmost) visible, enabled back button under n.
	var found = null
	for c in n.get_children():
		if c is CanvasItem and not c.visible:
			continue
		var sub = back_button(c)
		if sub != null:
			found = sub
		elif c is Control and c.has_signal("pressed") and c.get("text") is String and not c.get("disabled"):
			var t: String = c.text
			if t.begins_with("<<") or BACK_WORDS.has(t):
				found = c
	return found

func _notification(what: int) -> void:
	## Closing the window between ops keeps the campaign; mid-op it rolls back to the last HQ save.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and Run.campaign() and battle == null:
		Run.save_campaign()

func call_in(lines: Array) -> void:
	## C4: someone calls in on the field tablet in the top-right corner. It sits on its own
	## layer, so it stays up while screens change underneath it.
	if lines.is_empty():
		return
	if call_layer == null:
		call_layer = CanvasLayer.new()
		call_layer.layer = 8
		add_child(call_layer)
	for c in call_layer.get_children():
		c.queue_free()
	var oc: Control = OperatorCall.new()
	oc.lines = lines
	call_layer.add_child(oc)

func show_title() -> void:
	clear()
	Music.play("title")
	Music.ambience("")
	if call_layer != null:
		for c in call_layer.get_children():
			c.queue_free()
	pending_call = []
	Run.leave_campaign()
	var s := Screen.new()
	s.mode = "title"
	# N4: each mode says what it is
	s.buttons = [["CAMPAIGN", func(): show_slots(), "5 ACTS  COMPANY OF %d  AUTOSAVES" % Data.COMPANY_MAX],
		["QUICK RUN", func(): quick_run(), "%d LEVELS AND A FINALE" % Data.LEVELS.size()],
		["TRAINING", func(): start_training(), "STEP BY STEP  ABOUT 10 MINUTES", Color("9aa2ae") if Run.meta.get("trained", false) else Color("ffb23e")]]
	if int(Run.meta.get("lesson_at", 0)) > 0:
		# H2: boot camp picks up at the lesson you reached (Esc > BACK TO LESSON 1 starts over)
		s.buttons[2][2] = "RESUME AT LESSON %d OF %d" % [int(Run.meta.lesson_at) + 1, Data.LESSONS.size()]
	s.nudge = not Run.meta.get("trained", false)  # H4
	s.corner = ["SPECIAL OPS", func(): show_ops()]  # D2 daily, V13 weekly and seeded runs
	var rh := Run.run_head()
	if rh.size():
		# R4: a quick run saved at HQ picks up where it left off
		var where := "FINALE NEXT" if int(rh.level) >= Data.LEVELS.size() else "LEVEL %d OF %d NEXT" % [int(rh.level) + 1, Data.LEVELS.size()]
		s.cont = ["CONTINUE RUN", func(): continue_run(), ("DAILY OP  " if str(rh.get("daily", "")) != "" else "") + where]
		s.buttons[1][2] = "NEW RUN  REPLACES THE SAVED ONE"  # starting over overwrites the save at the first HQ
	# R5: volumes, fullscreen, shake, tips and blood (V6) live in one settings panel
	s.corner2 = ["SETTINGS", func(): open_settings()]
	if not OS.has_feature("web"):
		s.corner3 = ["QUIT GAME", func(): get_tree().quit()]
	var tmax := mini(int(Run.meta.threat_max), Data.THREATS.size())
	if tmax > 0:
		# W5: every campaign win opens the next threat level
		s.buttons.append(["THREAT %d" % Run.threat, func():
			Run.threat = (Run.threat + 1) % (tmax + 1)
			Sfx.play("click")
			show_title()])
	open(s)

func quick_run() -> void:
	## X1: with more than four classes unlocked a run starts at the squad draft.
	if Run.class_keys().size() > 4:
		show_draft()
	else:
		start_run()

func open_settings() -> Control:
	Sfx.play("click")
	var p: Control = preload("res://scripts/settings.gd").new()
	ui_layer.add_child(p)
	return p

func continue_run() -> void:
	var resume: String = str(Run.run_head().get("resume", ""))
	if not Run.load_run():
		show_title()
		return
	Sfx.play("start")
	Diary.line("CONTINUE RUN at HQ before level %d" % (Run.history.size() + 1))
	# a save made on the run orders, the fork or the briefing comes back to that screen
	if Run.run_order_offer.size():
		show_orders()
	elif resume == "route" and Run.level.get("fork", []).size() >= 2:
		show_route()
	elif resume in ["route", "brief"] and not Run.level.is_empty():
		show_brief()
	else:
		show_hq(false)

func show_draft() -> void:
	## X1: more than four classes unlocked, so the run starts with picking the squad.
	clear()
	Music.play("title")
	Music.ambience("")
	var d: Control = DraftScript.new()
	d.go.connect(start_run)
	d.back.connect(show_title)
	open(d)

func start_run(code := "") -> void:
	Run.leave_campaign()
	Run.start_seeded(code)  # V13: every quick run has a seed code; a typed one replays its start
	Diary.line("NEW QUICK RUN  squad %s" % ", ".join(Run.soldiers.map(func(x): return x.def.name)))
	if not Run.meta.get("ran", false):
		Run.meta["ran"] = true  # P8: only the first quick run ever gets the plainer level 1
		Run.save_meta()
	if Run.run_order_offer.size():
		show_orders()
	else:
		show_hq(false)

func show_orders() -> void:
	## V9: pick 1 of 3 run orders before the squad reaches HQ.
	clear()
	Music.play("hq")
	var s := Screen.new()
	s.mode = "orders"
	for id in Run.run_order_offer:
		var oid: String = id
		s.buttons.append([Data.RUN_ORDERS[oid].name, func(): Sfx.play("start"); Run.take_run_order(oid); Diary.line("RUN ORDER " + oid); show_hq(false)])
	open(s)

func show_ops() -> void:
	## V13: Daily Op, Weekly Op and a seeded quick run.
	clear()
	Music.play("title")
	var s := Screen.new()
	s.mode = "ops"
	s.buttons = [["DAILY OP", func(): start_daily(), "ONE SEED A DAY"],
		["WEEKLY OP", func(): start_weekly(), "ORDERS SET  A RARE ON EVERY LEVEL"],
		["SEEDED RUN", func(): start_run(seed_box.text if seed_box != null else ""), "TYPE A CODE ABOVE"],
		["<< BACK", func(): show_title()]]
	open(s)
	seed_box = LineEdit.new()
	seed_box.placeholder_text = "SEED CODE"
	seed_box.max_length = 6
	seed_box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	seed_box.position = Vector2(380, 384)
	seed_box.size = Vector2(200, 36)
	seed_box.add_theme_font_size_override("font_size", 22)
	seed_box.text_changed.connect(func(tx: String):
		var c := Run.clean_seed(tx)
		if c != tx:
			seed_box.text = c
			seed_box.caret_column = c.length())
	s.add_child(seed_box)

var seed_box: LineEdit = null

func start_weekly() -> void:
	Run.leave_campaign()
	Run.start_weekly()
	Diary.line("NEW WEEKLY OP " + str(Run.daily))
	show_hq(false)

func start_daily() -> void:
	## D2: today's seed, today's squad. The best score of the day is kept.
	Run.leave_campaign()
	Run.start_daily()
	Diary.line("NEW DAILY OP " + str(Run.daily))
	show_hq(false)

# ---------------------------------------------------------------- campaign mode
func show_slots() -> void:
	clear()
	Music.play("title")
	Music.ambience("")
	var p: Control = WarRoomScript.SlotPicker.new()
	p.picked.connect(func(slot: int, fresh: bool):
		Sfx.play("start")
		if fresh or not Run.load_campaign(slot):
			Run.new_campaign(slot)
		if Run.camp.get("done", false):
			show_ending()
		else:
			show_hq(false)
			if not Run.camp.get("landfall", false) and int(Run.camp.get("ops", 0)) == 0:
				Run.camp["landfall"] = true
				call_in(Run.landfall_radio()))
	p.back.connect(show_title)
	open(p)

func show_war_room() -> void:
	clear()
	Music.play("hq")
	Music.ambience("camp")
	Run.save_campaign()
	var w: Control = WarRoomScript.new()
	w.attack.connect(func(sc: Dictionary, patrol: bool):
		var intro_was = Run.camp.get("intro", -1)
		Run.start_op(sc, patrol)
		# C4: Command's word comes in on the tablet once the squad is on the ground
		pending_call = Run.radio_before()
		pending_intro = intro_was
		show_brief())
	w.back.connect(func(): show_hq(false))
	w.quit.connect(show_title)
	open(w)

func show_ending() -> void:
	## S5: the war is over. Service records, the Memorial, and a Second Tour.
	clear()
	Music.play("ending")
	Music.ambience("")
	var e: Control = WarRoomScript.EndingScreen.new()
	e.tour.connect(func(vet: Dictionary):
		Run.second_tour(vet)
		show_hq(false))
	e.title.connect(show_title)
	open(e)

func show_radio(lines: Array, then: Callable) -> void:
	## S2: radio chatter, then on to whatever comes next.
	clear()
	var r: Control = WarRoomScript.RadioScreen.new()
	r.lines = lines
	r.done.connect(then)
	open(r)

func campaign_home(st := {}) -> void:
	## After an op: the radio, held sectors pay, the squad is patched up, promotions and training
	## are picked, then HQ with the news.
	var talk := Run.radio_after(st) if st.has("won") else []
	var inc := Run.after_op(st)
	var news: Array = []
	for k in ["deserter", "engineer", "bonus"]:
		if inc[k] != "":
			news.append(inc[k])
	news.append_array(inc.challenges)
	if inc.nemesis != "":
		news.append(inc.nemesis)
	if inc.varga != "":
		news.append(inc.varga)
	news.append_array(inc.orders)
	news.append_array(inc.bonds)
	news.append_array(inc.promos)
	for m in inc.medals:
		news.append("Medal for " + m + ".")
	if int(inc.bench) > 0 and Run.bench().size():
		news.append("The bench trained: +%d XP each." % inc.bench)
	var parts: Array = []
	for k in ["scrip", "salvage"]:
		if int(inc[k]) > 0:
			parts.append("+%d %s" % [inc[k], k])
	if parts.size():
		news.append("Held sectors paid " + ", ".join(parts) + ".")
	news.append("Everyone is patched up and has their dog tags back.")
	if inc.rookies.size():
		news.append("Command sent replacements: %s." % ", ".join(inc.rookies))
	# W2: a stronghold that ends an act gets its own ceremony, and the act's MVP a field promotion
	var cleared := -1
	if st.get("op", {}).has("act_done") and not Run.camp.get("done", false):
		cleared = int(Run.camp.act) - 1
	var mvp := {}
	if cleared >= 0:
		mvp = Run.act_mvp(cleared)
		if not mvp.is_empty():
			mvp.promo = int(mvp.get("promo", 0)) + 1
			mvp["field"] = int(mvp.get("field", 0)) + 1
			news.append("%s was the MVP of Act %s: a field promotion pick." % [mvp.def.name, Run.act(cleared).roman])
	var home := func():
		if Run.camp.get("done", false):
			Run.save_campaign()
			show_ending()
		elif Run.pending_picks().size():
			show_picks(func(): show_hq(true); screen.news = news)
		else:
			show_hq(true)
			screen.news = news
	if cleared >= 0:
		# the act's radio waits for HQ, so it doesn't cover the next front on the ceremony
		show_act_end(cleared, mvp, func(): home.call(); call_in(talk))
		return
	home.call()
	call_in(talk)  # C4: Command's word comes in on the tablet over HQ

func show_act_end(a: int, mvp: Dictionary, then: Callable) -> void:
	## W2: the act's ceremony: what it took, its MVP, and the next front rolling out.
	clear()
	var e: Control = WarRoomScript.ActEndScreen.new()
	e.act_i = a
	e.mvp = mvp
	e.done.connect(then)
	open(e)

func show_picks(then: Callable) -> void:
	## C3/C4: promotions and the bench's training levels, one pick each.
	clear()
	var p: Control = WarRoomScript.PickQueue.new()
	p.done.connect(then)
	open(p)

func show_hq(arrived: bool) -> void:
	## Home base between missions. The gate dials straight into mission 1 at the start of a run,
	## and onto the road east after that.
	clear()
	Music.play("hq")
	Music.ambience("camp")
	if not Run.campaign():
		Run.mission = Run.history.size()  # the next level, so the Quartermaster restocks for it
		Run.save_run()  # R4
	var h: Control = HqScript.new()
	h.arrived = arrived
	h.dial.connect(show_war_room if Run.campaign() else dial_gate)
	screen = h
	ui_layer.add_child(h)

func dial_gate() -> void:
	## The gate dial: two biomes for the next level, pick one and the other is burned.
	## After the third level the gate only dials one place, the harbor finale.
	Run.mission = Run.history.size()
	Run.discount = 0.0
	if Run.mission >= Data.LEVELS.size():
		Run.start_finale()
		show_brief()
		return
	if Run.dial.is_empty():
		Run.roll_dial()
	clear()
	var s := Screen.new()
	s.mode = "dial"
	for b in Run.dial:
		var id: String = b
		s.buttons.append([Data.BIOMES[id].name, func(): Sfx.play("start"); Run.pick_biome(id); show_route()])
	s.buttons.append(["<< BACK TO HQ", func(): show_hq(false)])
	if (Run.hq("gate") >= 2 or Run.run_order == "widedial") and not Run.dial_rerolled:
		s.buttons.append(["REROLL THE DIAL", func(): Sfx.play("click"); Run.reroll_dial(); dial_gate()])
	open(s)

func show_route() -> void:
	## V4: two roads for the level's second stretch, or straight to the briefing when there's no fork.
	var f: Array = Run.level.get("fork", [])
	if f.size() < 2:
		show_brief()
		return
	clear()
	Music.play("hq")
	var s := Screen.new()
	s.mode = "route"
	for i in f.size():
		var k: int = i
		s.buttons.append([Data.ROADS[f[i].road].name, func(): Sfx.play("start"); Run.pick_road(k); show_brief()])
	open(s)

func show_brief() -> void:
	clear()
	Music.play("hq")
	Music.ambience("camp")
	Run.side = ""
	Run.roll_intel()
	var s := Screen.new()
	s.mode = "brief"
	s.buttons = [["DEPLOY", func(): start_battle(Run.mission, Run.current_mission())]]
	if Run.campaign():
		s.buttons = [["DEPLOY", func(): start_battle(int(Run.act().tier), Run.current_mission())], ["<< WAR ROOM", func():
			# backing out un-hears the call, so an act's opening still plays on the next attack
			Run.camp["intro"] = pending_intro
			pending_call = []
			Run.level = {}
			show_war_room()]]
	open(s)

func start_battle(idx: int, custom := {}) -> Battle:
	clear()
	battle = BattleScene.instantiate()
	add_child(battle)
	battle.speed = speed
	battle.setup(idx, custom)
	Music.for_battle(battle)
	battle.get_node("Backdrop").setup(battle.theme)
	hud = HudScript.new()
	add_child(hud)
	hud.setup(battle)
	battle.mission_over.connect(_on_mission_over)
	battle.begin()
	battle_t0 = Time.get_ticks_msec()
	if not (battle.in_lesson() or battle.practice() or battle.tutorial()):
		Diary.line("START " + Diary.where(battle))
	if pending_call.size():
		call_in(pending_call)
		pending_call = []
	return battle

var tut_snap := {}  # the run as it was when the tutorial started: every lesson try starts from it
var tut_tries := 0  # failed tries on the current lesson

func start_training(from := -1) -> void:
	## The step-by-step tutorial: one short lesson per screen, the sergeant on the tablet, and
	## nothing carries over. A failed lesson starts again on the spot with the same kit.
	## H2: it starts at the lesson reached last time unless from says otherwise.
	if from < 0:
		from = clampi(int(Run.meta.get("lesson_at", 0)), 0, Data.LESSONS.size() - 1)
	Diary.line("BOOT CAMP from lesson %d" % (from + 1))
	Run.new_run()
	# always the four original classes, whatever squad the player drafts for quick runs
	Run.soldiers.clear()
	for k in Data.BASE_CLASSES:
		Run.soldiers.append(Run.make_soldier(Run.class_def(k)))
	tut_snap = Run.snapshot()
	start_lesson(from)

func start_lesson(i: int, retry := "") -> void:
	Run.set_state(tut_snap.duplicate(true))
	if retry == "" and call_layer != null:
		for c in call_layer.get_children():
			c.queue_free()  # the last lesson's radio is over: this one calls in fresh
	tut_tries = tut_tries + 1 if retry != "" else 0
	if retry == "" and int(Run.meta.get("lesson_at", -1)) != i:
		Run.meta["lesson_at"] = i  # H2
		Run.save_meta()
	var L: Dictionary = Data.LESSONS[i]
	var m: Dictionary = Data.LESSON_BASE.duplicate(true)
	m["segments"] = [L.seg]
	m["lesson"] = L.duplicate(true)
	m["lesson_i"] = i
	m["retry"] = retry
	m["tries"] = tut_tries
	m["name"] = L.title
	m["banner"] = "LESSON %d OF %d" % [i + 1, Data.LESSONS.size()]
	if L.get("live", false):
		m["hp_mul"] = 0.7
	else:
		m["only"] = Run.soldiers[0].key
	var b := start_battle(0, m)
	b.mission_over.disconnect(_on_mission_over)
	b.lesson_done.connect(func(res: String): lesson_done(i, res))

func lesson_done(i: int, res: String) -> void:
	var L: Dictionary = Data.LESSONS[i]
	if res.begins_with("fail"):
		Diary.line("  lesson %d %s: try %d failed (%s)" % [i + 1, str(L.title).to_upper(), tut_tries + 1, res.substr(5)])
	else:
		Diary.line("  lesson %d %s: %s on try %d, %s" % [i + 1, str(L.title).to_upper(), "SKIPPED" if res == "skip" else "passed", tut_tries + 1, Diary.minutes(Time.get_ticks_msec() - battle_t0)])
	if res.begins_with("fail"):
		start_lesson(i, res.substr(5))
	elif i + 1 < Data.LESSONS.size():
		start_lesson(i + 1)
	else:
		if res == "pass":
			Run.meta["trained"] = true
		Run.meta.erase("lesson_at")  # H2: finished, so TRAINING starts from lesson 1 again
		Run.save_meta()
		Diary.line("BOOT CAMP finished")
		Run.new_run()
		show_title()
		call_in(Data.TUT_DONE_LINES.map(func(l): return Run.radio_line("sarge", l, [])))

func start_practice(i: int) -> void:
	## D5: one soldier, their deck as it stands, dummies that never shoot back. Everything the
	## range touches (HP, scrip, cards, XP) is put back when you leave.
	var snap := Run.snapshot()
	var s: Dictionary = Run.soldiers[i]
	var lv := {"name": "PRACTICE RANGE", "theme": "dusk", "segments": ["start", "range"], "boss_hp": 1, "plate": 0,
		"hp_mul": 1.0, "brief": "", "rules": {"pads": 0}, "practice": true, "only": s.key}
	var b := start_battle(0, lv)
	b.mission_over.disconnect(_on_mission_over)
	b.mission_over.connect(func(_w): end_practice(snap, i))

func end_practice(snap: Dictionary, i: int) -> void:
	Run.restore(snap)
	show_hq(false)
	screen.open_dossier(i)

func _on_mission_over(won: bool) -> void:
	Music.sting("victory" if won else "defeat")
	# a field call nobody closed is stale once the fight ends; it shouldn't sit over the results
	if call_layer != null:
		for c in call_layer.get_children():
			c.queue_free()
	var st: Dictionary = battle.stats.duplicate()
	st["score"] = battle.score
	st["won"] = won
	# H3: one diary line per mission (logged before history grows, so the level number is right)
	var downs_txt: String = "; ".join(battle.stats.get("down_log", []))
	Diary.line("%s %s: %s in %d rounds, %s. Downs: %s" % ["END", Diary.where(battle), "WON" if won else "LOST", battle.round_n,
		Diary.minutes(Time.get_ticks_msec() - battle_t0), downs_txt if downs_txt != "" else "none"])
	var xp := {}
	var kills := {}
	var downs := {}
	var by := {}
	for u in battle.squad():
		if u.s.has("guest"):
			st["varga_alive"] = not (u.dead and not u.downed)  # W13: still standing (or only down) when it ends
			continue
		xp[u.def.key] = u.xp_gain
		kills[u.def.key] = u.kills
		downs[u.def.key] = u.downed or u.dead
		if Run.campaign() and Run.roster.has(u.s):
			by[str(Run.roster.find(u.s))] = {"xp": u.xp_gain, "k": u.kills, "down": u.downed or u.dead}  # W9: two of a class on the pincer
	st["xp"] = xp
	if by.size():
		st["by"] = by
	st["kills_by"] = kills
	for u in battle.units:
		# W3: a named officer still standing when the op ends gets away
		if u.fl.has("quarry") and not u.dead and Run.campaign():
			st["nemesis_escaped"] = {"name": u.fl.get("nemesis", u.fl.quarry), "type": u.type, "elite": u.elite}
	st["downed_by"] = downs
	if won:
		st["bounties"] = Run.pay_bounties(st)  # R5; O1: campaign ops pay them into the company's scrip too
	Run.history.append(st)
	clear()
	var s := Screen.new()
	s.stats = st
	if Run.campaign():
		# P5: a lost op only sends the squad home; the sector stays open
		var res := Run.op_over(won and Run.alive_count() > 0)
		st["op"] = res
		s.mode = "op_won" if won and Run.alive_count() > 0 else "op_lost"
		if s.mode == "op_won":
			s.buttons = [["OPEN SUPPLY CRATES", func(): show_debrief(st)]]
		else:
			s.buttons = [["BACK TO HQ", func(): campaign_home(st)]]
		open(s)
		return
	if Run.side == "outpost" and Run.alive_count() > 0:
		# W1: an outpost loss only costs the wounded; a win pays an Epic crate and a Boar part
		s.mode = "won" if won else "outpost_lost"
		s.buttons = [["OPEN THE SPOILS", func(): show_spoils([3], true)]] if won else [["NEXT MISSION", func(): next_mission()]]
		open(s)
		return
	if not won or Run.alive_count() == 0 or Run.is_final_mission():
		Run.daily_over()
		Run.log_run(won and Run.alive_count() > 0)  # P2
		Run.clear_run()  # R4: a finished run can't be continued
	if not won or Run.alive_count() == 0:
		Diary.line("RUN LOST")
		s.mode = "lost"
		s.buttons = [["NEW RUN", func(): quick_run()], ["TITLE", func(): show_title()]]
	elif Run.is_final_mission():
		Diary.line("RUN WON")
		s.mode = "final"
		s.buttons = [["NEW RUN", func(): quick_run()], ["TITLE", func(): show_title()]]
		Run.meta.wins = int(Run.meta.wins) + 1
		Run.meta.threat_max = maxi(int(Run.meta.threat_max), mini(Run.threat + 1, Data.THREATS.size()))
		Run.save_meta()
		s.unlock = Run.feat("winrun")
	else:
		s.mode = "won"
		s.buttons = [["OPEN SUPPLY CRATES", func(): show_debrief(st)]]
	open(s)

func show_debrief(st: Dictionary) -> void:
	clear()
	Music.play("hq")
	Music.ambience("camp")
	var d: Control = DebriefScript.new()
	d.medals = Run.medals(st)
	d.done.connect(func(): campaign_home(st) if Run.campaign() else show_hq(true))
	screen = d
	ui_layer.add_child(d)

func show_spoils(tiers: Array, trophy: bool) -> void:
	## Crates from a side stop (outpost, POW camp), then straight on to the next mission.
	clear()
	if trophy:
		for part in Data.TROPHIES:
			if not Run.trophies.has(part):
				Run.trophies.append(part)
				break
	var d: Control = DebriefScript.new()
	d.fixed_tiers = tiers
	d.no_command = true
	d.done.connect(next_mission)
	screen = d
	ui_layer.add_child(d)

func next_mission() -> void:
	show_hq(false)

func show_shop() -> void:
	clear()
	Music.play("hq")
	Music.ambience("camp")
	var s: Control = ShopScript.new()
	s.done.connect(next_mission)
	screen = s
	ui_layer.add_child(s)

func open(s: Control) -> void:
	screen = s
	ui_layer.add_child(s)

# ================================================================ simple full-screen panels
class Screen extends Control:
	var mode := "title"
	var guest := {}  # T5: Colonel Varga as the brief's line-up shows him
	var stats := {}
	var buttons: Array = []
	var unlock := ""
	var corner: Array = []  # a small extra button in the top-left corner: [label, callable]
	var corner2: Array = []  # and one in the top-right corner
	var corner3: Array = []  # and one in the bottom-left corner (the title's QUIT GAME)
	var cont: Array = []  # R4: the title's CONTINUE RUN [label, callable, sub], above QUICK RUN
	var nudge := false  # H4: "NEW HERE?" over TRAINING until boot camp is done once
	var train_rect := Rect2()
	var t := 0
	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if corner.size():
			var cb = load("res://scripts/hud.gd").PixButton.new()
			cb.text = corner[0]
			cb.small = true
			cb.color = Color("53d4e2")
			cb.size = Vector2(170, 28)
			cb.position = Vector2(20, 18)
			cb.pressed.connect(corner[1])
			add_child(cb)
		if corner2.size():
			var cb2 = load("res://scripts/hud.gd").PixButton.new()
			cb2.text = corner2[0]
			cb2.small = true
			cb2.color = Color("9aa2ae")
			cb2.size = Vector2(170, 28)
			cb2.position = Vector2(770, 18)
			cb2.pressed.connect(corner2[1])
			add_child(cb2)
		if corner3.size():
			var cb3 = load("res://scripts/hud.gd").PixButton.new()
			cb3.text = corner3[0]
			cb3.small = true
			cb3.color = Color("6c7480")
			cb3.size = Vector2(110, 20)
			cb3.position = Vector2(16, 514)
			cb3.pressed.connect(corner3[1])
			add_child(cb3)
		var n := buttons.size()
		var widths: Array = []
		var total := 0.0
		for i in n:
			var bw := maxf(250.0 if i == 0 or (mode in ["dial", "title"] and i < 2) else 140.0, Art.text_width(buttons[i][0], 16) + 40)
			if buttons[i].size() > 2:
				bw = maxf(bw, Art.text_width(buttons[i][2], 8) + 24)
			widths.append(bw)
			total += bw + (10 if i > 0 else 0)
		var x := 480 - total / 2
		for i in n:
			var bt = load("res://scripts/hud.gd").PixButton.new()
			bt.text = buttons[i][0]
			if buttons[i].size() > 2:
				bt.sub = buttons[i][2]
			var nd := Run.dial.size()
			bt.color = Color("ff4d3d") if i == 0 or (mode == "dial" and i < nd) or (mode == "title" and i == 1) else Color("9aa2ae")
			if buttons[i].size() > 3:
				bt.color = buttons[i][3]
			bt.size = Vector2(widths[i], 40)
			bt.position = Vector2(x, 470)
			if mode == "route":  # one button under each road card
				var rc := route_card(i)
				bt.size = Vector2(minf(250, rc.size.x - 30), 40)
				bt.position = Vector2(rc.position.x + (rc.size.x - bt.size.x) / 2, 470)
				bt.color = Color("ff4d3d")
			if mode == "orders":  # one button under each order card
				var oc := order_card(i)
				bt.size = Vector2(minf(250, oc.size.x - 30), 40)
				bt.position = Vector2(oc.position.x + (oc.size.x - bt.size.x) / 2, 470)
				bt.color = Color("ff4d3d")
			if mode == "dial":  # one button under each biome card, then a small way back and the reroll
				if i < nd:
					var cr := dial_card(i)
					bt.size = Vector2(minf(250, cr.size.x - 30), 40)
					bt.position = Vector2(cr.position.x + (cr.size.x - bt.size.x) / 2, 470)
				else:
					bt.small = true
					bt.size = Vector2(170, 28)
					bt.position = Vector2(20, 18) if i == nd else Vector2(770, 18)
			if mode == "title" and i == 2:
				train_rect = Rect2(x, 470, widths[i], 40)
			if mode == "title" and i == 1 and cont.size():
				var cb = load("res://scripts/hud.gd").PixButton.new()
				cb.text = cont[0]
				cb.sub = cont[2]
				cb.color = Color("62d26f")
				cb.size = Vector2(widths[i], 40)
				cb.position = Vector2(x, 422)
				cb.pressed.connect(cont[1])
				add_child(cb)
			x += widths[i] + 10
			bt.pressed.connect(buttons[i][1])
			add_child(bt)
		if mode != "title" and mode != "dial" and corner2.is_empty():
			# the game menu, added last so the screen's own buttons come first
			add_child(load("res://scripts/hud.gd").menu_button(Vector2(830, 18)))
		if mode == "title":
			Sfx.play("start")
	var held := {}  # textures must stay referenced until the frame renders
	func bg(n: String) -> Texture2D:
		if not held.has(n):
			held[n] = load("res://assets/bg/%s.png" % n)
		return held[n]
	var order_tip = null  # K7: keyword bubbles beside the hovered ORDERS FROM HQ card
	var order_tip_i := -1
	func _process(_d: float) -> void:
		t += 1
		queue_redraw()
		var hi := -1
		if mode == "orders" and Run.meta.get("settings", {}).get("keywords", true):
			var mp := get_local_mouse_position()
			for i in Run.run_order_offer.size():
				if order_card(i).has_point(mp):
					hi = i
		if hi != order_tip_i:
			if order_tip != null:
				order_tip.queue_free()
				order_tip = null
			order_tip_i = hi
			if hi >= 0:
				var keys: Array = Data.run_terms_in(Run.run_order_text(Run.run_order_offer[hi]))
				if keys.size():
					order_tip = CardView.CardTip.new()
					order_tip.keys = keys.slice(0, 6)
					add_child(order_tip)
					# in the card's empty lower half, so it covers neither neighbour
					var cr := order_card(hi)
					order_tip.position = Vector2(cr.position.x + (cr.size.x - order_tip.size.x) / 2.0, cr.end.y - order_tip.size.y - 10)
	func _draw() -> void:
		var theme := "dusk"
		if mode == "brief":
			theme = Run.current_mission().theme
		var sky: Texture2D = bg("%s_sky" % theme)
		draw_texture_rect(sky, Rect2(0, 0, 960, 540), false)
		var off := t * 0.4
		for L in [["far", 0.3, 400.0], ["mid", 0.6, 440.0], ["near", 1.0, 480.0]]:
			var tx: Texture2D = bg("%s_%s" % [theme, L[0]])
			var w := tx.get_width() * 2.0
			var x := -fmod(off * L[1], w)
			while x < 960:
				draw_texture_rect(tx, Rect2(x, L[2] - tx.get_height() * 2, w, tx.get_height() * 2), false)
				x += w
		if mode == "title":
			draw_title_stage()
		else:
			draw_rect(Rect2(0, 480, 960, 60), Color(0.05, 0.035, 0.03, 0.85))
		match mode:
			"title": draw_title()
			"brief": draw_brief()
			"won", "final", "lost", "outpost_lost", "op_won", "op_lost": draw_result()
			"dial": draw_dial()
			"orders": draw_orders()
			"ops": draw_ops()
			"route": draw_route()
			"hospital":
				Art.text(self, "FIELD HOSPITAL", Vector2(480, 110), 32, Color("62d26f"), HORIZONTAL_ALIGNMENT_CENTER, 3)
				Art.text(self, "Everyone is patched up and gets one dog tag back. The dead stay dead.", Vector2(480, 150), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
				squad_line(370, "cheer")
	func squad_line(y: float, anim: String, line := [], cx := 480.0, gap := 0.0, sc := 2.0, col := Color.WHITE) -> void:
		var i := 0
		if line.is_empty():
			line = Run.soldiers if Run.soldiers.size() else Data.SQUAD_DEFS.filter(func(d): return Data.BASE_CLASSES.has(d.key)).map(func(d): return {"key": d.key, "alive": true, "def": d, "lvl": 1})
		if gap <= 0.0:
			gap = 100.0 if line.size() <= 4 else 72.0  # a fifth soldier squeezes in between the briefing's side panels
		for s in line:
			var x := cx - (line.size() - 1) * gap / 2.0 + i * gap
			var a := anim if s.alive else "die"
			Art.draw_char(self, Art.look_sheet(s), a, (t / 6) % 8 if a == "run" else ((t / 12 + i) % 4 if a == "idle" else (t / 10) % 2 if a == "cheer" else 5), Vector2(x, y), 1, false, 0, 1.0, 0, a != "cheer" and a != "die", sc)
			Art.text(self, s.def.name, Vector2(x, y + 18), 8, (col if not s.has("guest") else Color("ff7a3d")) if s.alive else Color("8a7a7a"), HORIZONTAL_ALIGNMENT_CENTER)
			if s.has("lvl"):
				Art.text(self, ("COL LV%d" if s.has("guest") else "LV%d") % s.lvl, Vector2(x, y + 30), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			if s.has("tags") and s.alive:
				Art.draw_tags(self, Vector2(x - 9, y + 36), s.tags)
			i += 1
	func brief_line_up(m: Dictionary) -> void:
		## T5: the brief shows everyone going in: Colonel Varga on his ops, and squad B on the pincer.
		var sq: Array = Run.soldiers.duplicate()
		if Run.campaign() and (m.get("story", "") == "varga" or m.get("guest", "") == "varga"):
			if guest.is_empty():
				guest = Run.make_guest("varga")
			sq.append(guest)
		var wb: Array = Run.wing_b() if m.get("pincer", false) else []
		if wb.is_empty():
			squad_line(382, "idle", sq)  # feet low enough that heads clear the SPECIALIST POW line
			return
		# two squads of four, each its own group, B in the PINCER line's blue
		squad_line(384, "idle", sq, 380, 46, 1.5)
		squad_line(384, "idle", wb, 580, 46, 1.5, Color("53d4e2"))
		Art.text(self, "SQUAD A", Vector2(380, 300), 8, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER)
		Art.text(self, "SQUAD B", Vector2(580, 300), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
	const HEROES := [  # key, x, feet y, scale, face, gun angle: a pyramid on the rubble, Rook on top
		["hex", 314, 408, 2.5, -1, -0.15], ["moss", 392, 388, 2.75, -1, -0.35],
		["vee", 574, 388, 2.75, 1, -0.3], ["rook", 480, 372, 3.0, 1, -0.55]]
	func draw_title_stage() -> void:
		## Key art: the backdrop sinks into dusk, the sun flares up behind the mound, and the
		## squad stands on top as near-black silhouettes rimmed in hot light.
		draw_rect(Rect2(0, 0, 960, 540), Color(0.07, 0.03, 0.09, 0.62))
		for i in 8:  # darker toward the edges and the top
			var a := 0.05 * (8 - i) / 8.0
			draw_rect(Rect2(0, i * 12, 960, 12), Color(0.02, 0.01, 0.03, a * 3))
			draw_rect(Rect2(i * 14, 0, 14, 540), Color(0.02, 0.01, 0.03, a * 2.5))
			draw_rect(Rect2(946 - i * 14, 0, 14, 540), Color(0.02, 0.01, 0.03, a * 2.5))
		var c := Vector2(480, 330)
		var pulse := 1.0 + sin(t / 50.0) * 0.04
		for r in [[300, 0.06], [220, 0.08], [150, 0.12], [96, 0.18], [60, 0.28]]:
			draw_circle(c, r[0] * pulse, Color(1, 0.55, 0.25, r[1]))
		draw_circle(c, 40, Color(1, 0.85, 0.55, 0.55))
		for i in 9:  # god rays fanning up from behind the squad
			var a := -PI / 2 + (i - 4) * 0.2 + sin(t / 240.0 + i) * 0.03
			var w := 0.035 + 0.02 * (i % 2)
			var L := 620.0
			draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a - w), sin(a - w)) * L, c + Vector2(cos(a + w), sin(a + w)) * L]), Color(1, 0.75, 0.45, 0.07))
		for i in 26:  # embers and ash rising through the light
			var age := fposmod(t * (0.6 + Terrain.hash2(i, 1) * 0.6) + Terrain.hash2(i, 2) * 540, 540.0)
			var x := fposmod(Terrain.hash2(i, 3) * 960 + sin(age / 40.0 + i) * 20 + age * 0.15, 960.0)
			var y := 540 - age
			var col := Color(1, 0.6 + Terrain.hash2(i, 4) * 0.3, 0.3, 0.9 * (1 - age / 540.0)) if i % 3 else Color(0.5, 0.45, 0.5, 0.5)
			draw_rect(Rect2(roundf(x), roundf(y), 2 if i % 4 else 4, 2 if i % 4 else 4), col)
		var stage: Texture2D = bg("title_stage")
		draw_texture_rect(stage, Rect2(0, 0, 960, 540), false)
		draw_banner(Vector2(518, 372))
		for h in HEROES:
			var pos := Vector2(h[1], h[2])
			var fr := (t / 14 + int(h[1])) % 4
			# rim light: the flash sprite, warm, nudged toward the sun, then the body darkened over it
			for o in [Vector2(0, -2), Vector2(-2 * h[4], -1), Vector2(2 * h[4], -1)]:
				Art.draw_char(self, "sq_" + h[0], "idle", fr, pos + o, h[4], true, 0, 0.9, h[5], true, h[3], Color(1, 0.72, 0.42))
			Art.draw_char(self, "sq_" + h[0], "idle", fr, pos, h[4], false, 0, 1.0, h[5], true, h[3], Color(0.94, 0.88, 0.9))
		draw_rect(Rect2(0, 456, 960, 84), Color(0.03, 0.015, 0.03, 0.35))
	func draw_banner(base: Vector2) -> void:
		## The squad's flag planted on the peak, snapping in the wind.
		draw_rect(Rect2(base.x - 1, base.y - 150, 4, 150), Color("120a10"))
		draw_rect(Rect2(base.x, base.y - 150, 2, 150), Color("6a5a5a"))
		for col in 26:
			var k := col / 26.0
			var wave := roundf(sin(t / 6.0 - col * 0.45) * 4 * k / 2) * 2
			var x := base.x + 3 + col * 3
			var y := base.y - 148 + wave + k * 4
			var hgt := 40.0 - k * 6
			draw_rect(Rect2(x, y, 3, hgt), Color("4c5c20") if col % 13 != 0 else Color("3c4818"))
			draw_rect(Rect2(x, y, 3, 3), Color("f08a4a"))
			if col >= 9 and col <= 15:
				var sy := 14.0 - absf(col - 12) * 2
				draw_rect(Rect2(x, y + hgt / 2 - sy / 2, 3, sy), Color("ffd23a"))
	func draw_title() -> void:
		var bob := sin(t / 20.0) * 2
		Art.text(self, "IRON ADVANCE", Vector2(486, 98 + bob), 48, Color("1a0a08"), HORIZONTAL_ALIGNMENT_CENTER, 6)
		Art.text(self, "IRON ADVANCE", Vector2(483, 95 + bob), 48, Color("b8401c"), HORIZONTAL_ALIGNMENT_CENTER, 5)
		Art.text(self, "IRON ADVANCE", Vector2(480, 92 + bob), 48, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 4)
		draw_rect(Rect2(300, 112 + bob, 360, 3), Color("ffd23a"))
		draw_rect(Rect2(300, 115 + bob, 360, 2), Color("b8401c"))
		Art.text(self, "TURN-BASED RUN AND GUN", Vector2(480, 140), 16, Color("ffb070"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		if corner.size():
			var best := Run.daily_best()
			Art.text(self, ("TODAY'S BEST %d" % best) if best > 0 else "DAILY  WEEKLY  SEEDS", Vector2(105, 60), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
		if nudge and train_rect.size.x > 0:
			# H4: point a first-timer at boot camp
			var cx := train_rect.position.x + train_rect.size.x / 2
			var ny := train_rect.position.y - 14 + sin(t / 8.0) * 2
			Art.text(self, "NEW HERE? START WITH TRAINING", Vector2(cx, ny - 6), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 6, ny), Vector2(cx + 6, ny), Vector2(cx, ny + 7)]), Color("ffd23a"))
		var ver := FileAccess.get_file_as_string("res://version.txt").strip_edges()
		Art.text(self, "BUILD " + (ver if ver != "" else "DEV"), Vector2(950, 530), 8, Color("6c7480"), HORIZONTAL_ALIGNMENT_RIGHT)
		if t % 60 < 40:
			Art.text(self, "4 SOLDIERS  A WAR FULL OF BOSSES", Vector2(480, 528), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER)
	func draw_brief() -> void:
		var m: Dictionary = Run.current_mission()
		var head := "FINALE" if m.get("finale", false) else ("LEVEL %d OF %d" % [Run.mission + 1, Data.LEVELS.size()] if m.has("biome") else "MISSION %d" % (Run.mission + 1))
		if Run.campaign():
			head = "ACT %s  %s" % [Run.act().roman, m.banner]
		Art.text(self, head, Vector2(480, 90), 16, Color("ff7a3d"), HORIZONTAL_ALIGNMENT_CENTER, 2)
		Art.text(self, m.name, Vector2(480, 130), 32, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		var y := 170.0
		var jb: String = m.get("job", "push")
		var txt: String = m.brief if jb == "push" else Run.job_text(jb)
		if m.get("story", "") == "varga":
			txt = Data.VARGA_STAND_BRIEF  # W13: the prisoners are his garrison, not ours
		brief_plate(m, CardView.wrap_text(txt, 620, 16).size())
		for line in CardView.wrap_text(txt, 620, 16):
			Art.text(self, line, Vector2(480, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
			y += 16
		y += 4  # room between the last line of the brief and the GOOD FOR / ROUGH ON line
		var first := first_brief()
		if first:
			# L4: the very first briefing keeps to what a new player can use: who the boss is and the pay
			var bk0: Dictionary = Data.BOAR_KITS.get(m.get("boar_kit", ""), Data.BOAR_KITS.standard)
			var ln := ("BOSS: %s, %s" % [bk0.name, bk0.short]) if jb == "push" else "%s: %s   PAYS +%d SCRIP" % [Data.JOBS[jb].name, Data.JOBS[jb].goal, Data.JOB_PAY]
			Art.text(self, ln, Vector2(480, y + 14), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
		elif jb == "push":
			var bk: Dictionary = Data.BOAR_KITS.get(m.get("boar_kit", ""), Data.BOAR_KITS.standard)
			if m.get("boar_kit", "standard") in ["standard", ""]:
				Art.text(self, "%s HP %d   ARMOR %d   JACKALS +%d%% HP" % [bk.name, m.boss_hp, m.plate, roundi((m.hp_mul - 1) * 100)], Vector2(480, y + 14), 8, Color("9fb4c9"), HORIZONTAL_ALIGNMENT_CENTER)
			else:
				# V5: the Boar's loadout rides on its own stat line, so it costs no row under the intel
				Art.text(self, "%s: %s.   HP %d  ARMOR %d   JACKALS +%d%%" % [bk.name, bk.short, m.boss_hp, m.plate, roundi((m.hp_mul - 1) * 100)], Vector2(480, y + 14), 8, Color("ff9a5d"), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			Art.text(self, "%s: %s   JACKALS +%d%% HP   PAYS +%d SCRIP" % [Data.JOBS[jb].name, Data.JOBS[jb].goal, roundi((m.hp_mul - 1) * 100), Data.JOB_PAY], Vector2(480, y + 14), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
		if m.has("biome"):
			var bm: Dictionary = Data.BIOMES[m.biome]
			Art.text(self, "GOOD FOR %s   ROUGH ON %s" % [Data.STYLES[bm.favor], Data.STYLES[bm.rough]], Vector2(480, y - 2), 8, Color("ffb23e"), HORIZONTAL_ALIGNMENT_CENTER)
		# a long brief (3+ lines) closes up the rows under it, so the last one still clears the squad's heads
		var tight := y > 210.0
		var sy := y + (32.0 if tight else 40.0)
		var iy := sy + (14.0 if tight else 18.0)
		var crowded := brief_rows(m) >= 2
		if crowded:
			iy = sy  # a busy level: the scrip moves to the left end of the intel row, freeing a row for the rest
		var it: Dictionary = Data.INTEL[Run.intel] if Data.INTEL.has(Run.intel) else Data.INTEL.clear
		Art.text(self, "INTEL: %s  %s" % [it.name, it.text.to_upper()], Vector2(480, iy), 8, Color("53d4e2") if Run.intel != "clear" else Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER)
		if Run.campaign() and Run.hq("comms") >= 1:
			var ros: Array = CardView.wrap_text("COMMS: " + Run.op_roster(m), 900, 16)
			for k in mini(2, ros.size()):
				Art.text(self, ros[k], Vector2(480, 440 + k * 15), 16, Color("62d26f"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
		var ny := iy + 14
		if Run.threat > 0:
			Art.text(self, "THREAT %d: %s" % [Run.threat, ", ".join(Data.THREATS.slice(0, Run.threat).map(func(x): return x.name))], Vector2(480, ny), 8, Color("ff7a3d"), HORIZONTAL_ALIGNMENT_CENTER)
		if m.get("nemesis", {}).size():
			# W3: an officer who got away before is waiting
			Art.text(self, "NEMESIS: %s IS HERE. KILL THEM FOR THEIR SIGNATURE GEAR." % Run.nemesis_name(m.nemesis), Vector2(480, ny + (14 if Run.threat > 0 else 0)), 8, Color("ff4d3d") if t % 50 < 34 else Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			ny += 14
		if m.get("pincer", false):
			# W9: the two-squad assault
			Art.text(self, "PINCER: SQUAD B (%s) LANDS ON THE FAR SIDE. G JUMPS BETWEEN THEM." % ", ".join(Run.wing_b().map(func(s): return s.def.name)), Vector2(480, ny + (14 if Run.threat > 0 else 0)), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
			ny += 14
		if m.get("story", "") == "varga":
			# W13: the colonel's last stand
			Art.text(self, "LAST STAND: BRING COLONEL VARGA OUT ALIVE AND HE JOINS THE COMPANY.", Vector2(480, ny + (14 if Run.threat > 0 else 0)), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			ny += 14
		if m.get("garrison", "regular") != "regular" or m.get("rare", "") != "":
			# V2: the level's Jackal garrison; V11: a rare encounter on the same line
			var parts: Array = []
			if m.get("garrison", "regular") != "regular" and not first:
				var gd: Dictionary = Run.garrison_of(m)
				parts.append("GARRISON: %s, %s." % [gd.name, gd.short])
			if m.get("rare", "") != "":
				parts.append("RARE: %s!" % Data.RARES[m.rare].name)
			if parts.is_empty():
				parts.append("")
			Art.text(self, "   ".join(parts), Vector2(480, ny + (14 if Run.threat > 0 else 0)), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			ny += 14
		if m.get("specialist", "") != "":
			# X2: a specialist is held somewhere in this level
			var D: Dictionary = Run.class_def(m.specialist)
			Art.text(self, "SPECIALIST POW: %s THE %s IS HELD HERE. FREE THEM TO UNLOCK THE CLASS." % [D.name, D.cls.to_upper()], Vector2(480, ny + (14 if Run.threat > 0 else 0)), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
		var cx := 140.0 if crowded else 410.0
		draw_texture_rect(Art.tex.ic8_coin, Rect2(cx, sy - 10, 10, 10), false)
		Art.text(self, "%d SCRIP" % Run.scrip, Vector2(cx + 16, sy), 8, Color("ffd23a"))
		brief_line_up(m)
		draw_extras(m)  # over the squad, so no rifle pokes through the boards
	func first_brief() -> bool:
		## L4: Act I's first op, before anything has been fought.
		return Run.campaign() and Run.history.is_empty()
	func brief_rows(m: Dictionary) -> int:
		## How many of the small rows under the intel this level needs (threat, W3/W9/W13, V2+V11, X2).
		var r := 0
		if Run.threat > 0:
			r += 1
		r += int(m.get("nemesis", {}).size() > 0) + int(m.get("pincer", false)) + int(m.get("story", "") == "varga")
		if (m.get("garrison", "regular") != "regular" and not first_brief()) or m.get("rare", "") != "":
			r += 1
		if m.get("specialist", "") != "":
			r += 1
		return r
	func brief_plate(m: Dictionary, n: int) -> void:
		## A dark plate under the brief's text, so the small lines read even over the dusk sun.
		## Mirrors draw_brief's row math: brief lines, GOOD FOR, intel, threat and specialist.
		var y := 170.0 + n * 16 + 4
		var sy := y + (32.0 if y > 210.0 else 40.0)
		var last := sy + (14.0 if y > 210.0 else 18.0)
		if brief_rows(m) >= 2:
			last = sy
		if Run.threat > 0:
			last += 14
		if m.get("specialist", "") != "":
			last += 14
		for k in ["nemesis", "pincer", "story"]:
			if m.get(k, false):
				last += 14  # W3/W9/W13 lines under the intel
		if m.get("garrison", "regular") != "regular" or m.get("rare", "") != "":
			last += 14  # V2, V11
		draw_rect(Rect2(122, 154, 716, last - 148), Color(0.05, 0.035, 0.03, 0.55))
	func draw_extras(m: Dictionary) -> void:
		## R2-R5: the level's event on the left, its bounty board on the right. D2: the daily tag.
		if Run.daily != "":
			Art.text(self, ("WEEKLY OP  %s" if Run.is_weekly() else "DAILY OP  %s") % Run.daily, Vector2(480, 62), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
		elif Run.seed_code != "" and not Run.campaign():
			Art.text(self, "SEED %s" % Run.seed_code, Vector2(480, 62), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
		if Data.EVENTS.has(m.get("event", "")):
			var ev: Dictionary = Data.EVENTS[m.event]
			var evl: Array = CardView.wrap_text(ev.text, 246, 16)
			# 270 wide, so the panel stops short of Moss on the left of the squad line; as tall as its text
			# (full height beside a bounty board, so the two match)
			var eh := 150.0 if m.get("bounties", []).size() else minf(150.0, 54.0 + evl.size() * 16)
			draw_rect(Rect2(16, 296, 270, eh), Color(0.05, 0.035, 0.03, 0.94))  # solid enough that a rifle tip never shows through
			draw_rect(Rect2(16, 296, 270, eh), Color("ffb23e"), false, 1)
			Art.text(self, "EVENT: " + ev.name, Vector2(28, 316), 8, Color("ffb23e"))
			var y := 336.0
			for line in evl:
				Art.text(self, line, Vector2(28, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 2, true)
				y += 16
		var bs: Array = m.get("bounties", [])
		if bs.size():
			draw_rect(Rect2(674, 296, 270, 150), Color(0.05, 0.035, 0.03, 0.94))
			draw_rect(Rect2(674, 296, 270, 150), Color("ffd23a"), false, 1)
			Art.text(self, "BOUNTY BOARD", Vector2(686, 316), 8, Color("ffd23a"))
			var y := 334.0
			for id in bs:
				var bt: Dictionary = Run.bounty(id)
				Art.text(self, bt.name, Vector2(686, y), 8, Color.WHITE)
				Art.text(self, "+%d$" % bt.pay, Vector2(932, y), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_RIGHT)
				Art.text(self, bt.text, Vector2(686, y + 15), 16, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
				y += 36
	func draw_ops() -> void:
		## V13: the special ops screen.
		Art.text(self, "SPECIAL OPS", Vector2(480, 70), 32, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		draw_rect(Rect2(150, 100, 660, 300), Color(0.05, 0.035, 0.03, 0.7))
		var lines := [
			["DAILY OP", "Today's seed and squad, the same for everyone. Best today: %d" % Run.daily_best()],
			["WEEKLY OP", "%s: a set run order and a rare encounter on every level. Best this week: %d" % [Run.weekly_key(), Run.weekly_best()]],
			["SEEDED RUN", "Every quick run shows its seed code on the briefing. Type one below to play the same start as a friend."]]
		var y := 130.0
		for l in lines:
			Art.text(self, l[0], Vector2(480, y), 16, Color("ffb23e"), HORIZONTAL_ALIGNMENT_CENTER, 2)
			y += 24
			for line in CardView.wrap_text(l[1], 640, 16):
				Art.text(self, line, Vector2(480, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
				y += 18
			y += 14
	func route_card(i: int) -> Rect2:
		return Rect2(110 + i * 390, 150, 350, 260)
	func draw_route() -> void:
		## V4: the fork in the road.
		var m: Dictionary = Run.level
		Art.text(self, "FORK IN THE ROAD", Vector2(480, 58), 32, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		Art.text(self, "%s: past the camp the road splits. Pick the way the squad goes." % m.get("name", ""), Vector2(480, 96), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
		var f: Array = m.get("fork", [])
		for i in f.size():
			var cr := route_card(i)
			var cx := cr.position.x + cr.size.x / 2
			draw_rect(cr, Color(0.06, 0.05, 0.04, 0.9))
			draw_rect(cr, Color("ffb23e"), false, 2)
			Art.text(self, Data.ROADS[f[i].road].name, Vector2(cx, cr.position.y + 40), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
			draw_rect(Rect2(cr.position.x + 24, cr.position.y + 58, cr.size.x - 48, 2), Color("ffb23e"))
			Art.text(self, "THROUGH " + str(Data.SEGMENT_NAMES.get(f[i].seg, "the " + str(f[i].seg))).to_upper(), Vector2(cx, cr.position.y + 86), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
			var feats: Array = Run.seg_features(f[i].seg)
			var y := cr.position.y + 112
			for line in CardView.wrap_text(Run.road_text(f[i].road), cr.size.x - 40, 16):
				Art.text(self, line, Vector2(cx, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
				y += 20
			y += 10
			for line in CardView.wrap_text(", ".join(feats), cr.size.x - 40, 16):
				Art.text(self, line, Vector2(cx, y), 16, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
				y += 18
	func order_card(i: int) -> Rect2:
		var n := maxi(1, Run.run_order_offer.size())
		var cw := 280.0
		var gap := 24.0
		var x0 := (960.0 - n * cw - (n - 1) * gap) / 2.0
		return Rect2(x0 + i * (cw + gap), 170, cw, 230)
	func draw_orders() -> void:
		## V9: the run orders on offer.
		Art.text(self, "ORDERS FROM HQ", Vector2(480, 58), 32, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		Art.text(self, "Pick one. It holds for the whole run.", Vector2(480, 96), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
		for i in Run.run_order_offer.size():
			var id: String = Run.run_order_offer[i]
			var cr := order_card(i)
			draw_rect(cr, Color(0.06, 0.05, 0.04, 0.9))
			draw_rect(cr, Color("ffb23e"), false, 2)
			var cx := cr.position.x + cr.size.x / 2
			Art.text(self, Data.RUN_ORDERS[id].name, Vector2(cx, cr.position.y + 44), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
			draw_rect(Rect2(cr.position.x + 24, cr.position.y + 62, cr.size.x - 48, 2), Color("ffb23e"))
			var y := cr.position.y + 100
			for line in CardView.wrap_text(Run.run_order_text(id), cr.size.x - 40, 16):
				Art.text(self, line, Vector2(cx, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
				y += 20
	func dial_card(i: int) -> Rect2:
		## Where biome card i sits: two wide cards, or three narrower ones with Gate Control.
		var n := Run.dial.size()
		var cw := 380.0 if n <= 2 else 296.0
		var gap := 40.0 if n <= 2 else 14.0
		var x0 := (960.0 - n * cw - (n - 1) * gap) / 2.0
		return Rect2(x0 + i * (cw + gap), 108, cw, 352)
	func draw_dial() -> void:
		Art.text(self, "DIAL THE GATE", Vector2(480, 58), 32, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		Art.text(self, "Level %d of %d. Pick one biome. The others are burned for this run." % [Run.mission + 1, Data.LEVELS.size()], Vector2(480, 90), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
		var al: Array = Run.soldiers.filter(func(so): return so.alive)
		for i in Run.dial.size():
			var id: String = Run.dial[i]
			var bm: Dictionary = Data.BIOMES[id]
			var cr := dial_card(i)
			var x := cr.position.x
			var cw := cr.size.x
			var cx := x + cw / 2
			draw_rect(cr, Color(0.06, 0.05, 0.04, 0.88))
			draw_rect(cr, Color("ffb23e"), false, 2)
			# a window onto the biome: its sky and far hills, tinted by its look
			var sky_mod: Color = bm.look.get("sky", Color.WHITE)
			draw_texture_rect_region(bg("%s_sky" % bm.theme), Rect2(x + 8, 116, cw - 16, 74), Rect2(300, 120, cw - 16, 74), sky_mod)
			var far: Texture2D = bg("%s_far" % bm.theme)
			draw_texture_rect_region(far, Rect2(x + 8, 150, cw - 16, 40), Rect2(0, far.get_height() - 20, (cw - 16) / 2, 20), sky_mod)
			draw_rect(Rect2(x + 8, 186, cw - 16, 4), bm.look.get("grass", Data.THEMES[bm.theme].grass))
			Art.text(self, bm.name, Vector2(cx, 150), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
			if Run.dial_breach.get(id, false):
				Art.text(self, "BREACH: VHARR AND JACKALS AT WAR", Vector2(cx, 178), 8, Color("9df25c"), HORIZONTAL_ALIGNMENT_CENTER, 2)
			var y := 210.0
			for line in CardView.wrap_text(bm.text, cw - 28, 16):
				Art.text(self, line, Vector2(cx, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
				y += 16
			y = maxf(y + 6, 272)
			Art.text(self, "GOOD FOR " + Data.STYLES[bm.favor], Vector2(cx, y), 8, Color("62d26f"), HORIZONTAL_ALIGNMENT_CENTER)
			Art.text(self, "ROUGH ON " + Data.STYLES[bm.rough] + (": " + bm.why if bm.has("why") else ""), Vector2(cx, y + 14), 8, Color("ff7a5a"), HORIZONTAL_ALIGNMENT_CENTER)
			if Run.hq("gate") >= 3 and Run.dial_levels.has(id):
				# Gate Control 3: the address shows what is on the other side
				var lv: Dictionary = Run.dial_levels[id]
				var segs: Array = lv.segments.filter(func(sg): return not sg in ["start", "camp", "yard", "arena", "pier", "railyard", "throne"])
				Art.text(self, " ".join(segs.map(func(sg): return sg.to_upper())), Vector2(cx, 438), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
				if lv.get("boss", "") not in ["", "boar", "hiveship"] and Data.ETYPES.has(lv.boss):
					Art.text(self, "%s HP %d" % [Data.ETYPES[lv.boss].name.to_upper(), lv.boss_hp], Vector2(cx, 452), 8, Color("ff9a5d"), HORIZONTAL_ALIGNMENT_CENTER)
				elif lv.get("boss", "") == "hiveship":
					Art.text(self, "HIVE SHIP HP %d   2 HULL PLATES" % lv.boss_hp, Vector2(cx, 452), 8, Color("c47bff"), HORIZONTAL_ALIGNMENT_CENTER)
				else:
					Art.text(self, "BOSS HP %d   ARMOR %d" % [lv.boss_hp, lv.plate], Vector2(cx, 452), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
			# V2: who holds it
			var gk: String = Run.dial_levels[id].get("garrison", "") if Run.dial_levels.has(id) else ""
			if gk != "" and gk != "regular":
				var gd: Dictionary = Data.GARRISONS[gk]
				Art.text(self, "GARRISON: %s" % gd.name, Vector2(cx, y + 28), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
				y += 14
			# P1: the boss, when it isn't the plain Iron Boar
			var bk: String = Run.dial_levels[id].get("boar_kit", "") if Run.dial_levels.has(id) else ""
			var bl: Dictionary = Run.dial_levels.get(id, {})
			var bn := ""
			if bl.get("boss", "") not in ["", "boar"] and Data.ETYPES.has(bl.boss):
				bn = Data.ETYPES[bl.boss].name.to_upper()
			elif bk != "" and bk != "standard" and Data.BOAR_KITS.has(bk):
				bn = Data.BOAR_KITS[bk].name
			if bn != "":
				Art.text(self, "BOSS: %s" % bn, Vector2(cx, y + 28), 8, Color("ff9a5d"), HORIZONTAL_ALIGNMENT_CENTER)
				y += 14
			var rk: String = Run.dial_levels[id].get("rare", "") if Run.dial_levels.has(id) else ""
			if rk != "":
				Art.text(self, "RARE: %s" % Data.RARES[rk].name, Vector2(cx, y + 28), 8, Color("9df25c") if t % 50 < 34 else Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
				y += 14
			# how each soldier's deck fits this biome
			y += 38
			# five soldiers still fit inside the card; the bottom is free unless Gate Control 3 prints there
			var bottom := 430.0 if Run.hq("gate") >= 3 and Run.dial_levels.has(id) else 456.0
			var step := minf(30.0, (bottom - y) / maxf(1, al.size()))
			for j in al.size():
				var so: Dictionary = al[j]
				var f := Run.fit(so, id)
				var fc: Color = {"great": Color("62d26f"), "ok": Color("e8dcc2"), "rough": Color("ff7a5a")}[f]
				var row := y + j * step
				Art.draw_char(self, Art.look_sheet(so), "idle", (t / 12 + j) % 4, Vector2(x + 32, row + 14), 1, false, 0, 1.0, 0, true, 0.8)
				Art.text(self, so.def.name, Vector2(x + 60, row + 8), 8, Color.WHITE)
				Art.text(self, f.to_upper(), Vector2(x + cw - 20, row + 8), 8, fc, HORIZONTAL_ALIGNMENT_RIGHT)
				var sh := Run.styles(so)
				var bw := cw - 260 if cw > 300 else cw - 196
				var bx := x + 150 if cw > 300 else x + 116
				var k := 0
				for st in ["long", "close", "arc"]:
					var w := int(round(sh[st] * bw))
					draw_rect(Rect2(bx + k, row + 1, w, 7), {"long": Color("53d4e2"), "close": Color("ffb23e"), "arc": Color("ff4d3d")}[st])
					k += w
				draw_rect(Rect2(bx, row + 1, bw, 7), Color("6c7480"), false, 1)
				if step >= 26:  # too tight for a second line: the bar already says it
					Art.text(self, loadout_line(so), Vector2(x + 60, row + 21), 16, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
		var lx := 330.0
		for lg in [["DECK BAR:", Color("9aa2ae")], ["LONG GUNS", Color("53d4e2")], ["CLOSE", Color("ffb23e")], ["EXPLOSIVES", Color("ff4d3d")]]:
			Art.text(self, lg[0], Vector2(lx, 528), 8, lg[1])
			lx += Art.text_width(lg[0], 8) + 18
	func loadout_line(so: Dictionary) -> String:
		## H5: what this soldier brings, in a few words: "8 AIM cards, Scoped Rifle".
		var types := {}
		for c in so.deck:
			var ty: String = Data.card(c).type
			types[ty] = types.get(ty, 0) + 1
		var top := ""
		for ty in types:
			if top == "" or types[ty] > types[top]:
				top = ty
		var out := "%d %s cards of %d" % [types.get(top, 0), top, so.deck.size()]
		var wp = so.equip.get("weapon")
		if wp != null:
			out += ", " + Data.item_name(wp)
		return out
	func draw_result() -> void:
		if mode in ["op_won", "op_lost"]:
			draw_op_result()
			return
		var title := "MISSION COMPLETE!" if mode == "won" else ("THE JACKALS GO HOME" if mode == "final" else ("OUTPOST HOLDS" if mode == "outpost_lost" else "MISSION FAILED"))
		var col := Color("62d26f") if mode != "lost" else Color("ff4d3d")
		Art.text(self, title, Vector2(480, 96), 32, col, HORIZONTAL_ALIGNMENT_CENTER, 3)
		if mode == "final":
			Art.text(self, "RUN WON. THE ROAD EAST IS OPEN.", Vector2(480, 124), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			if Run.threat < Data.THREATS.size() and int(Run.meta.threat_max) > Run.threat:
				Art.text(self, "THREAT %d UNLOCKED: %s" % [Run.threat + 1, Data.THREATS[Run.threat].name], Vector2(480, 140), 8, Color("ff7a3d"), HORIZONTAL_ALIGNMENT_CENTER)
			if unlock != "":
				Art.text(self, "ARMORY UNLOCK: " + unlock.to_upper(), Vector2(480, 152), 8, Color("b48cff"), HORIZONTAL_ALIGNMENT_CENTER)
		elif mode == "lost":
			# N3: what ended it, and what the next run keeps
			var why := "SQUAD WIPED. LAST DOWN: %s." % stats.last_down if stats.has("last_down") else "SQUAD WIPED."
			Art.text(self, why, Vector2(480, 124), 8, Color("ff9a80"), HORIZONTAL_ALIGNMENT_CENTER)
			Art.text(self, "THIS RUN IS OVER. SALVAGE, HQ UPGRADES AND UNLOCKS CARRY TO THE NEXT ONE.", Vector2(480, 140), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER)
		if mode in ["won", "lost", "final"] and not Run.campaign():
			# P2: the seed to share, on the screen you see when the level or run ends
			if Run.daily != "":
				Art.text(self, ("WEEKLY OP  %s" if Run.is_weekly() else "DAILY OP  %s") % Run.daily, Vector2(480, 50), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
			elif Run.seed_code != "":
				Art.text(self, "SEED %s" % Run.seed_code, Vector2(480, 50), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
		var rows := [["SCORE", str(stats.get("score", 0))], ["KILLS", str(stats.get("kills", 0))], ["CRUSHES", str(stats.get("crushes", 0))], ["POWS FREED", str(stats.get("pows", 0))], ["PUSHES", str(stats.get("pushes", 0))], ["ROUNDS", str(stats.get("rounds", 0))], ["SCRIP EARNED", str(stats.get("scrip", 0))]]
		if int(stats.get("salvage", 0)) > 0:
			rows.append(["SALVAGE FOR HQ", str(stats.salvage)])
		if stats.get("fallen", []).size():
			rows.append(["KILLED IN ACTION", ", ".join(stats.fallen)])
		var hurt := int(stats.get("hurt_enemy", 0)) + int(stats.get("hurt_own", 0)) + int(stats.get("hurt_terrain", 0))
		if hurt > 0:
			# X2: where the squad's wounds came from
			rows.append(["DAMAGE TAKEN", "FOES %d  OWN FIRE %d  TERRAIN %d" % [int(stats.get("hurt_enemy", 0)), int(stats.get("hurt_own", 0)), int(stats.get("hurt_terrain", 0))]])
		for bt in stats.get("bounties", []):
			rows.append(["BOUNTY " + bt[0], ("+%d$" % bt[1]) if bt[2] else "MISSED"])
		if not Run.campaign():
			rows.append(["RUN TIME", Run.clock(Run.run_secs)])  # P2
		if mode == "final" or mode == "lost":
			rows.append(["RUN SCORE", str(Run.total_score)])
			draw_run_log()
		draw_rows(rows, 172.0 if mode == "final" else 160.0)
		squad_line(420, "cheer" if mode != "lost" else "idle")
	func draw_run_log() -> void:
		## P2: the last few runs, newest first, beside the stat table
		var rl: Array = Run.meta.get("run_log", [])
		if rl.size() < 2:
			return
		draw_rect(Rect2(690, 150, 250, 18 + 14 * mini(rl.size(), 6)), Color(0.05, 0.035, 0.03, 0.55))
		Art.text(self, "RUN HISTORY", Vector2(815, 162), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
		for i in mini(rl.size(), 6):
			var r: Dictionary = rl[i]
			var res: String = "WON" if r.get("won", false) else ("FINALE" if int(r.get("level", 1)) > Data.LEVELS.size() else "LEVEL %d" % int(r.get("level", 1)))
			var y := 178.0 + i * 14
			Art.text(self, ("> " if i == 0 else "") + res, Vector2(700, y), 8, Color("62d26f") if r.get("won", false) else Color("e8dcc2"))
			Art.text(self, Run.clock(float(r.get("secs", 0.0))), Vector2(850, y), 8, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
			Art.text(self, str(int(r.get("score", 0))), Vector2(932, y), 8, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_RIGHT)
	func draw_rows(rows: Array, top: float) -> void:
		## The stat table squeezes its rows together so the last one stays clear of the squad's heads.
		var step := minf(20.0, (332.0 - top) / maxf(1, rows.size()))  # cheering arms reach up to ~335
		# a dark plate under the table, so the numbers read even over the dusk sun
		draw_rect(Rect2(286, top - 13, 388, (rows.size() - 1) * step + 20), Color(0.05, 0.035, 0.03, 0.55))
		for i in rows.size():
			Art.text(self, rows[i][0], Vector2(300, top + i * step), 8, Color("e8dcc2"))
			Art.text(self, rows[i][1], Vector2(660, top + i * step), 8, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	func draw_op_result() -> void:
		var op: Dictionary = stats.get("op", {})
		var title := "OP FAILED"
		var line := "THE SQUAD IS CARRIED HOME. THE SECTOR STAYS OPEN. TRY AGAIN WITH ANYONE."
		if mode == "op_won":
			title = "PATROL COMPLETE" if Run.level.get("patrol", false) else "SECTOR TAKEN!"
			line = "HALF PAY. THE SECTOR WAS ALREADY YOURS." if Run.level.get("patrol", false) else ""
			if op.has("act_done"):
				title = "ACT %s CLEARED!" % Data.ACTS[maxi(0, Run.act_index(op.act_done))].roman
				line = "THE WAR IS WON." if Run.camp.get("done", false) else "THE FRONT MOVES ON: ACT %s, %s." % [Run.act().roman, Run.act().name]
			elif op.has("bonus"):
				title = "BONUS OP DONE!"
				line = "%s: %s" % [op.bonus, {"salvage": "+%d SALVAGE FOR HQ." % Data.BONUS_SALVAGE, "defector": "A JACKAL DEFECTOR JOINS THE COMPANY.", "crash": "ALIEN KILLS COUNT DOUBLE AT THE LAB."}.get(op.get("pay", ""), "EPIC GEAR IN THE STASH.")]
			elif op.has("perk"):
				line = "%s: %s" % [Data.SECTOR_PERKS[op.perk].name, Data.SECTOR_PERKS[op.perk].text.to_upper()]
			elif Run.level.get("story", "") == "varga" and not Run.level.get("patrol", false):
				# W13: the last stand's payoff, not just another sector
				line = "COLONEL VARGA MADE IT OUT. HE JOINS IRON COMPANY." if stats.get("varga_alive", false) else "COLONEL VARGA FELL COVERING HIS MEN."
			elif op.has("took"):
				line = "%s IS YOURS. IT PAYS AFTER EVERY OP FROM NOW ON." % op.took
		Art.text(self, title, Vector2(480, 96), 32, Color("62d26f") if mode == "op_won" else Color("ff4d3d"), HORIZONTAL_ALIGNMENT_CENTER, 3)
		Art.text(self, line, Vector2(480, 124), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
		if mode == "op_won" and stats.has("job_note"):
			Art.text(self, "JOB DONE: +%d SCRIP. %s" % [int(stats.get("job_pay", 0)), str(stats.job_note).to_upper()], Vector2(480, 140), 8, Color("62d26f"), HORIZONTAL_ALIGNMENT_CENTER)
		var rows := [["SCORE", str(stats.get("score", 0))], ["KILLS", str(stats.get("kills", 0))], ["POWS FREED", str(stats.get("pows", 0))], ["ROUNDS", str(stats.get("rounds", 0))], ["SCRIP EARNED", str(stats.get("scrip", 0))]]
		if int(stats.get("salvage", 0)) > 0:
			rows.append(["SALVAGE FOR HQ", str(stats.salvage)])
		if stats.get("fallen", []).size():
			rows.append(["KILLED IN ACTION", ", ".join(stats.fallen)])
		for bt in stats.get("bounties", []):
			rows.append(["BOUNTY " + bt[0], ("+%d$" % bt[1]) if bt[2] else "MISSED"])
		rows.append(["OPS FOUGHT", str(Run.camp.get("ops", 0))])
		draw_rows(rows, 160.0)
		squad_line(420, "cheer" if mode == "op_won" else "idle")
