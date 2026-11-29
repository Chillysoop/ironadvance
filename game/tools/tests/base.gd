extends Node
## Shared state and helpers for the scripted tests (shots, waits, checks, the autoplayer bot).
## The scenarios live in t01..t08 beside this file; see README.md here for how the chain works.
## Headless-ish test harness. Does nothing unless the game is launched with
##   godot --path . -- --iatest --scenario=<name> --out=<dir> [--speed=N]
## Scenarios: fx, title, start, aim, ghost, arc, bot, shop, picker, level, topple, campaign, alive, levels, hazards, tags, gate, camp, aliens, aliens2, soldat, drill,
## draft (X1/X2 squad draft and specialist POWs), bolt (N2 Combat Engineer), track (N7 K9 Handler), vehicles (N3 Gears, R1 hijack, E6 Jackal Walker), branches5 (B1-B4 fifth branches),
## gear (click a slot to see what fits, drag and drop, deck changes, a fifth soldier at HQ),
## warmap, company, ops, story, lab (campaign mode), clicks (screens take real mouse clicks), pause (Esc menu), uiclarity (class-card offers, power-up panel, Hop/Drill X, grenade aim, sentry callouts, card tips, right-click back), operator (tablet call-ins), training or lessons (the step-by-step boot camp, --start=N skips to lesson N),
## playtest (whole runs: --seed=N --runs=K --start=L skips to level L), pinball (a blast beside a bunched squad), tuning,
## sfvfx (Sprite Fusion pixel effects: blasts, strikes, muzzle flashes, timing), sfvfx2 (burning, stun crackle, Tesla arcs, PUMPED burst), sfvfx3 (dome, dash, blink, black hole, energy bolts and beams), sfvfx4 (blood, slash, acid, gas, toxic, heal, pickup, ice, beacon, bubbles), sfvfx5 (biome weather and Smoke Can fog), bakefog (rewrites the fog PNGs),
## crumble (falling structures tip, spin, splinter and crush), detours2 (Doc's field tent, Strange Signal, the Lab's rank 3 surgeries),
## newplayer3 (fixes from the 2026-10-29 combined-build new-player playtest), newplayer4 (fixes from the playtest after #94), polish1 (overnight polish round 1: log wrap, label overlaps, dial rows), polish2 (round 2: card titles, shelf text, memorial, boss bar), polish3 (round 3: campaign War Room and brief), dcalls (D1-D12 from the full-build playtest page), fieldfix (bounty board on the field, big hands, vehicle cards on foot, push zone lock and fall in),
## clarity (DROWN/LAVA strip over the hand, terrain ink, dimmed backdrop), survey (a screenshot of three screens of each biome; --biome=a,b picks some), movingtrain (the train level rides a moving train: thin deck, wheels, falling off is under the wheels),
## gearpick (the mid-level gear panel: who gets a find, what it swaps, class auto-equip, the belt column),
## keywords (keyword bubbles beside hovered cards, highlighted terms, cut-off hand text, belt/stash tips),
## trailer (--clip=NAME stages one cinematic shot for the movie writer, see trailer.gd).
## --mission=N picks the mission for bot.

const SettingsScript := preload("res://scripts/settings.gd")
const Services := preload("res://scripts/services.gd")
const HubUI := preload("res://scripts/hub_ui.gd")
const HudScript := preload("res://scripts/hud.gd")
const ArmoryScript := preload("res://scripts/armory.gd")
const WarRoomScriptRef := preload("res://scripts/war_room.gd")

var out_dir := "user://shots"
var scenario := ""
var main: Node
var frames := 0
var mission_arg := 0
var seed_arg := 1
var weekly_arg := false  # playtest: play this week's Weekly Op instead of a fresh quick run
var runs_arg := 1
var playtest_debug := false
var start_arg := 0
var clip_arg := ""
var biome_arg := ""   # --biome=X: playtest plays only level --start in biome X
var boss_arg := ""    # --boss=a,b: bossbot fights these bosses (default: every epic boss)

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("[shot] ", name)

func frames_wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func until(cond: Callable, max_frames := 6000) -> bool:
	var n := 0
	while not cond.call():
		await get_tree().process_frame
		n += 1
		if playtest_debug and n % 3000 == 0 and is_instance_valid(cur_b):
			dump_unsettled(cur_b, n)
		if n > max_frames:
			if playtest_debug:
				print("[timeout] until gave up after %d frames" % max_frames)
			return false
	return true

var cur_b: Battle = null

func dump_unsettled(b: Battle, n: int) -> void:
	## A long wait: say what is keeping the battle from settling.
	var why: Array = []
	if b.projs.size():
		why.append("projs %s" % [b.projs.map(func(p): return "%s@%d,%d v%.1f,%.1f" % [p.kind, int(p.x), int(p.y), p.vx, p.vy])])
	if b.booms.size():
		why.append("booms %d" % b.booms.size())
	if b.T.chunks.size():
		why.append("chunks %d" % b.T.chunks.size())
	if absf(b.cam_x - b.cam_tx) >= 0.5:
		why.append("cam %d->%d" % [int(b.cam_x), int(b.cam_tx)])
	for u in b.units:
		if u.sunk or u.gone:
			continue
		if u.walk != null or u.zip != null or u.drill != null or u.slide != 0 or u.air or u.hang or u.para:
			why.append("hang %s para %s jumping %s" % [u.hang, u.para, u.jumping])
			why.append("%s %s%s@%d,%d walk %s zip %s drill %s slide %s air %s v%.2f,%.2f dead %s" % [u.team, u.def.key if u.team == "squad" else u.type, u.kind, int(u.x), int(u.y), u.walk != null, u.zip != null, u.drill != null, u.slide, u.air, u.vx, u.vy, u.dead])
	for u in b.squad():
		why.append("SQ %s@%.1f,%.1f air %s dead %s gone %s sunk %s hang %s para %s walk %s v%.2f,%.2f" % [u.def.key, u.x, u.y, u.air, u.dead, u.gone, u.sunk, u.hang, u.para, u.walk != null, u.vx, u.vy])
	print("[unsettled r%d] %d frames tick %d state %s busy %s sel %s: %s" % [b.round_n, n, b.t, b.state, b.busy, b.sel.def.key if b.sel != null else "-", why])
	if n == 3000:
		shot("unsettled_r%d" % b.round_n)

func cam_on(b: Battle, x: float) -> void:
	b.cam_x = clampf(x - Battle.W / 2.0, 0, b.world_w - Battle.W); b.cam_tx = b.cam_x
	b.camp_ops.activate_enemies()

func find_struct(b: Battle, t: String) -> Dictionary:
	for s in b.T.structs:
		if s.t == t:
			return s
	return {}

func modal_title(b: Battle) -> String:
	for c in b.hud.modal.get_children():
		if c is HudScript.ModalBG and not c.is_queued_for_deletion():
			return c.title
	return ""

func warp(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	ev.global_position = p
	get_viewport().push_input(ev, true)

func drag_to(from: Vector2, to: Vector2, hold := false, release_only := false) -> void:
	## Press on from, move in steps to to, and let go (unless hold).
	if not release_only:
		warp(from)
		await frames_wait(1)
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = from
		ev.global_position = from
		get_viewport().push_input(ev, true)
		await frames_wait(2)
		for k in range(1, 7):
			var mv := InputEventMouseMotion.new()
			mv.position = from.lerp(to, k / 6.0)
			mv.global_position = mv.position
			mv.button_mask = MOUSE_BUTTON_MASK_LEFT
			get_viewport().push_input(mv, true)
			await frames_wait(1)
	if hold:
		await frames_wait(4)
		return
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = to
	up.global_position = to
	get_viewport().push_input(up, true)
	await frames_wait(4)

func click_at(p: Vector2) -> void:
	## A real left click pushed through the viewport, so it has to land on a control's rect like a mouse would.
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		get_viewport().push_input(ev, true)
		await frames_wait(2)

func press_key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.pressed = down
		get_viewport().push_input(ev, true)
	await frames_wait(3)

func right_click(p := Vector2(480, 300)) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await frames_wait(3)

var lesson_res := ""  # how the watched lesson ended: "pass", "fail:why", "skip", or "" while it runs

func lesson_battle(i: int) -> Battle:
	## Waits for tutorial lesson i to be up and the player's turn to start, then returns its battle.
	await until(func(): return main.battle != null and is_instance_valid(main.battle) and main.battle.in_lesson() \
		and int(main.battle.mission.lesson_i) == i and main.battle.state == "player" and not main.battle.busy, 1200)
	await frames_wait(4)
	lesson_res = ""
	main.battle.lesson_done.connect(func(r): lesson_res = r)
	return main.battle

func lesson_left(_b = null) -> String:
	## Waits for the watched lesson to end; "" on a timeout.
	await until(func(): return lesson_res != "", 2400)
	return lesson_res

func px(b) -> String:
	return "%d,%d" % [b.sel.x, b.sel.y] if is_instance_valid(b) and b.sel != null else "gone"

func gone(b) -> bool:
	return not is_instance_valid(b) or b.lesson_over

func walk(b: Battle, x: float) -> void:
	var u: Unit = b.sel
	b.world_click(Vector2(x, u.y - 10))
	await until(func(): return gone(b) or (not b.busy and u.walk == null and not u.air), 900)
	await frames_wait(4)

func aim_card(b: Battle, i: int, p: Vector2) -> void:
	if gone(b):
		return
	b.select_card(i)
	b.mouse = p
	await frames_wait(3)
	b.world_click(p)
	await frames_wait(2)
	await until(func(): return gone(b) or (not b.busy and b.settled()), 1500)
	await frames_wait(6)

func hover_at(p: Vector2) -> void:
	## Rest the mouse on a 960x540 point, for Tip boxes.
	var vp := get_viewport()
	var k: float = vp.get_visible_rect().size.x / 960.0
	vp.warp_mouse(p * k)
	var mv := InputEventMouseMotion.new(); mv.position = p * k; mv.global_position = p * k
	Input.parse_input_event(mv)
	await frames_wait(8)

func check(ok: bool, what: String) -> void:
	print("[hazard] ", "PASS " if ok else "FAIL ", what)

func alien_field(b: Battle, x: float) -> Unit:
	## Clear the field and stand one soldier at x for an alien test.
	for e in b.units:
		if e.team == "enemy" or e.is_prop() or e.is_pickup() or e.kind == "pow":
			e.dead = true; e.gone = true
	var s: Unit = b.squad()[0]
	s.st.clear()
	if s.mech != null:
		b.vehicle_ops.dismount(s, false)  # a soldier who walked into a parked vehicle would let it take the hits
	for o in b.squad():
		if o != s:
			o.x = x - 200; o.y = b.T.stand_y(o.x, 0); o.air = false
	s.x = x; s.y = b.T.stand_y(x, 0); s.air = false; s.hp = s.max_hp
	cam_on(b, x + 120)
	return s

func flat_open(b: Battle, x: float, w: float) -> bool:
	## Flat ground with open sky over it from x to x + w.
	var y0 = b.T.stand_y(x, 0)
	if y0 == null:
		return false
	for k in range(0, int(w), 8):
		var y = b.T.stand_y(x + k, 0)
		if y == null or absf(y - y0) > 4:
			return false
	return true

func flat_strip(b: Battle, x: float, w: float) -> void:
	## Level a strip of open ground from x to x + w for a duel test.
	var y0: float = Data.WATER_Y - 96
	b.T.fill_r(x, 0, w, y0, 0)
	b.T.fill_r(x, y0, w, Data.WATER_Y - y0 + 8, 1)
	b.T.flush()

func spawn_alien(b: Battle, type: String, x: float) -> Unit:
	var e := b.mk_enemy(type, x, b.T.stand_y(x, 0))
	e.active = true
	b.units.append(e)
	b.place_alien(e)
	return e

func enc_battle(id: String) -> Battle:
	Run.new_run()
	Run.level = Run.make_level("jungle", 1)
	Run.level.encounter = id
	var b: Battle = main.start_battle(1, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	return b

func play_drill(b: Battle, u: Unit, p: Vector2, stop_after := -1.0) -> void:
	b.state = "player"; b.busy = false
	b.select_unit(u)
	var i := force_card(u, "drill")
	b.select_card(i)
	b.commit_aim(p)
	if stop_after >= 0:
		var x0 := u.x
		await until(func(): return absf(u.x - x0) >= stop_after or not b.busy, 1200)
		b.stop_drill()
	await until(func(): return not b.busy, 1200)
	await frames_wait(4)

func soldat2_moves(b: Battle, s: Unit) -> void:
	## J3 Combat Roll, J4 mid-air shots, J5 Jet Jackals.
	for o in b.units:
		if o.team == "enemy" or o.team == "neutral" and o.kind != "pad":
			o.gone = true; o.dead = true
	b.projs.clear()
	b.sel = s
	ground_unit(b, s, 300)
	cam_on(b, 420)
	await until(func(): return b.settled(), 300)
	# --- J3 roll: through a crawl-height gap that walking can't pass
	var gy: float = s.y
	b.T.fill_r(280, gy - 80, 300, 80, 0)  # a flat yard so the slab's gap is exactly crawl height
	b.T.fill_r(280, gy, 300, 40, 1)
	b.T.fill_r(380, gy - 30, 40, 12, 2)
	b.T.flush()
	var walk := b.phys.sim_walk(s, s.x + 150, 150)
	check(walk.x < 380, "walking can't get under the low slab (stopped at %d)" % walk.x)
	s.energy = 5
	var ri := force_card(s, "roll")
	var rc := Data.card(s.hand[ri])
	var rp := b.roll_path(s, rc, Vector2(s.x + 200, s.y))
	check(rp.x > 420, "a Combat Roll goes under it (ends at %d)" % rp.x)
	var mv0 := s.move_left
	await b.resolve(func(): await b._act_roll(s, ri, rc, Vector2(s.x + 200, s.y)))
	check(absf(s.x - rp.x) < 3 and s.move_left == mv0 and s.h == 34, "the roll lands where the preview said, costs no movement, and stands back up (x %d vs %d)" % [s.x, rp.x])
	check(s.has_st("roll"), "the roller is ROLLING")
	await shot("soldat2_roll")
	var j := b.mk_enemy("grunt", s.x + 180, b.T.stand_y(s.x + 180, 0)); j.active = true
	b.units.append(j)
	var hp0 := s.hp
	await b.foe_ai.enemy_shoot(j, s, {"dmg": [4, 4], "shots": 1, "range": 460})
	await until(func(): return b.settled(), 300)
	check(s.hp == hp0 and not s.has_st("roll"), "the next Jackal shot goes over the roller's head (hp %d -> %d)" % [hp0, s.hp])
	j.dead = true; j.gone = true
	# --- J4 mid-air shot from the top of a jump
	ground_unit(b, s, 300)
	await until(func(): return b.settled(), 300)
	s.energy = 6
	s.adr = 0
	var t2 := b.mk_enemy("grunt", s.x + 150, b.T.stand_y(s.x + 150, 0)); t2.active = true; t2.hp = 1; t2.max_hp = 1
	b.units.append(t2)
	var ai := force_card(s, "rifle")
	var ji := force_card(s, "jumppack")
	await b.resolve(func(): await b._act_jump(s, ji, Vector2(s.x + 40, s.y - 200)))
	check(s.hang and s.air and not b.busy, "a Jump Pack stops at the top of its arc for a shot (hang %s air %s)" % [s.hang, s.air])
	var y_top := s.y
	await frames_wait(20)
	check(absf(s.y - y_top) < 1, "and stays up there while you aim")
	await shot("soldat2_topgun")
	ai = force_card(s, "rifle")
	b.aim_hold = true
	var tp := Vector2(t2.x, t2.y - t2.h / 2.0)
	await b.resolve(func(): await b._act_aim(s, ai, Data.card(s.hand[ai]), tp, false))
	b.aim_hold = false
	check(not s.hang and not s.air, "after the shot the soldier drops and lands")
	check(t2.dead and b.feed.size() and b.feed[-1].stamp.contains("TOP GUN"), "a mid-air kill is a TOP GUN (%s, %s)" % [t2.dead, b.feed[-1].stamp if b.feed.size() else ""])
	await b.resolve(func(): await b._act_jump(s, force_card(s, "jumppack"), Vector2(s.x + 40, s.y - 200)))
	check(s.hang, "hanging again")
	b.world_click(Vector2(s.x + 100, s.y + 160))
	await until(func(): return not s.air, 300)
	check(not s.hang and not s.air, "clicking the ground lets go and drops")
	# --- J5 Jet Jackals
	var tw := find_struct(b, "tower")
	cam_on(b, tw.x)
	ground_unit(b, s, tw.x - 260)
	var g0: float = b.T.ground_at(tw.x - 120)
	var jt := b.mk_enemy("jetter", tw.x - 120, b.T.stand_y(tw.x - 120, 0)); jt.active = true
	b.units.append(jt)
	var r = b.foe_ai.jet_roost(jt)
	check(r != null and r.y < g0 - 20, "a Jet Jackal picks a roof above the ground (%s, ground %d)" % [str(r), g0])
	s.overwatch = 0
	await b.foe_ai.jetter_act(jt)
	await until(func(): return b.settled(), 600)
	check(not jt.dead and jt.y < g0 - 20, "it jets up onto it (y %d, ground %d)" % [jt.y, g0])
	await shot("soldat2_jetter")
	var jt2 := b.mk_enemy("jetter", tw.x - 120, b.T.stand_y(tw.x - 120, 0)); jt2.active = true; jt2.hp = 30; jt2.max_hp = 30
	b.units.append(jt2)
	var roost = b.foe_ai.jet_roost(jt2)
	jt.dead = true; jt.gone = true
	b.foe_ai.jet_fly(jt2, roost)
	await until(func(): return jt2.y < roost.y - 20 or not jt2.jetting, 300)
	var hp1 := jt2.hp
	b.damage(jt2, 1, s)
	check(jt2.crash and not jt2.jetting, "a hit in flight knocks its pack out")
	await until(func(): return not jt2.air, 400)
	check(jt2.hp < hp1 - 1, "and it crashes (hp %d -> %d)" % [hp1, jt2.hp])

func peak_after_bounce(pts: Array, gy: float) -> float:
	## Highest point (smallest y) a grenade reaches after it first touches the ground.
	var hit := false
	var best := gy
	for p in pts:
		if not hit and p.y > gy - 8:
			hit = true
		elif hit:
			best = minf(best, p.y)
	return best

func ground_unit(b: Battle, u: Unit, x: float, from_y := 0.0) -> void:
	var gy = b.T.stand_y(x, from_y)
	if gy == null:
		gy = b.T.stand_y(x, 0)  # ground above from_y (a hill or a roof): stand on the top of it instead
	u.x = x; u.y = gy if gy != null else u.y; u.air = false; u.vx = 0; u.vy = 0; u.walk = null

func detour_battle(id: String) -> Battle:
	## A desert level whose mid camp offers only this detour; walks a soldier into camp and takes it.
	Run.level = Run.make_level("desert", 0)
	Run.level.detours = [id]
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var c: Dictionary = b.T.camps[0]
	for e in b.units.filter(func(e): return e.team == "enemy" and e.x < c.x1 + 200):
		e.dead = true
		e.gone = true
	var u: Unit = b.squad()[0]
	u.x = c.fire + 20
	u.y = b.T.stand_y(u.x, 0)
	b.autopick = 0
	await b.camp_ops.check_camp(u)
	cam_on(b, b.T.yard[0] + 200)
	await frames_wait(30)
	await shot("detour_" + id)
	check(b.detour.get("id") == id, "the mid camp starts the %s detour" % id)
	return b

func signal_battle(ev: String) -> Battle:
	## A desert level with only the Strange Signal detour, set to this kind.
	var b: Battle = null
	Run.level = Run.make_level("desert", 0)
	Run.level.detours = ["signal"]
	Run.level.signal = ev
	b = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var c: Dictionary = b.T.camps[0]
	for e in b.units.filter(func(e): return e.team == "enemy" and e.x < c.x1 + 200):
		e.dead = true
		e.gone = true
	var u: Unit = b.squad()[0]
	u.x = c.fire + 20
	u.y = b.T.stand_y(u.x, 0)
	b.autopick = 0
	await b.camp_ops.check_camp(u)
	cam_on(b, b.T.yard[0] + 200)
	await frames_wait(30)
	await shot("detours2_signal_" + ev)
	check(b.detour.get("id") == "signal", "the mid camp starts the Strange Signal (%s)" % ev)
	return b

var hop_sank: Array = []   # playtest bot: hop spots that sank a soldier this mission

func hop_to(b: Battle, u: Unit, tx: float) -> void:
	## play the built-in Hop sized to land at tx
	u.energy = 3; u.move_left = 100
	b.state = "player"; b.busy = false
	b.select_unit(u)
	if not u.hand.any(func(h): return h.key == "hop"):
		u.hand.append({"id": -4, "key": "hop", "tier": 0, "temp": true})
	var aim := hop_aim(b, u, tx)
	await play_hop(b, u, aim.v)

func hop_aim(b: Battle, u: Unit, tx: float) -> Dictionary:
	## search launch angle and power with the same stepping the body physics uses
	var c := Data.card({"key": "hop", "tier": 0})
	var best := Vector2.ZERO
	var best_e := 1e9
	var pmax: float = 10.5 * c.jpow
	for a in range(20, 81, 2):
		var p := 3.0
		while p <= pmax:
			var vx := cos(deg_to_rad(a)) * p * signf(tx - u.x)
			var vy := -sin(deg_to_rad(a)) * p
			var v0 := Vector2(vx, vy)
			var x := u.x
			var y := u.y
			for k in 400:
				vy = minf(vy + Battle.GRAV, 10.0)
				if b.T.solid(x + vx, y - u.h * 0.5) or b.T.solid(x + vx, y - 6):
					vx *= -0.25
				else:
					x += vx
				if vy > 0 and b.T.solid(x, y + vy):
					break
				y += vy
				if y > Battle.WATER_Y:
					break
			if y < Battle.WATER_Y and absf(x - tx) < best_e:
				best_e = absf(x - tx)
				best = v0
			p += 0.25
	return {"v": best, "e": best_e}

func play_hop(b: Battle, u: Unit, v: Vector2) -> void:
	var idx := -1
	for i in u.hand.size():
		if u.hand[i].key == "hop":
			idx = i
	if idx < 0 or v == Vector2.ZERO:
		if playtest_debug:
			print("[nohop r%d] %s has no Hop in hand" % [b.round_n, u.def.key])
		return
	var c := Data.card(u.hand[idx])
	var x0 := u.x
	var reach: float = 240.0 * c.jpow
	var d: float = v.length() / (10.5 * c.jpow) * reach
	b.select_card(idx)
	b.commit_aim(b.hand_pos(u) + v.normalized() * d)
	await until(func(): return not is_instance_valid(b) or not b.busy, 600)
	await until(func(): return not is_instance_valid(u) or not u.air, 600)
	await frames_wait(10)
	if playtest_debug and is_instance_valid(b) and is_instance_valid(u):
		print("[hop r%d] %s %d -> %d,%d" % [b.round_n, u.def.key, int(x0), int(u.x), int(u.y)])

func force_card(u: Unit, key: String) -> int:
	for i in u.hand.size():
		if u.hand[i].key == key:
			return i
	u.hand.append(Run.new_card(key))
	u.energy = maxi(u.energy, 3)
	return u.hand.size() - 1

func nearest_enemy(b: Battle, u: Unit) -> Unit:
	var best: Unit = null
	for e in b.units:
		if e.team == "enemy" and not e.dead and e.active:
			if best == null or absf(e.x - u.x) < absf(best.x - u.x):
				best = e
	return best

func squad_near(b: Battle, p: Vector2, r: float) -> bool:
	## any living soldier (shooter included) within r of p
	return b.squad_alive().any(func(s): return Vector2(s.x, s.y - s.h / 2.0).distance_to(p) < r)

func foe_near(b: Battle, p: Vector2, r: float) -> bool:
	## an enemy in the blast, and no barrel or fuel drum in it that would carry the blast to the squad
	for o in b.units:
		if not o.dead and not o.gone and (o.kind == "barrel" or o.kind == "fuel") and Vector2(o.x, o.y - o.h / 2.0).distance_to(p) < r + 10:
			if squad_near(b, Vector2(o.x, o.y - o.h / 2.0), (84.0 if o.kind == "fuel" else 44.0) + 40):
				return false
	return b.units.any(func(e): return not e.dead and e.team == "enemy" and e.active and Vector2(e.x, e.y - e.h / 2.0).distance_to(p) < r)

func rocket_safe(b: Battle, u: Unit, c: Dictionary, e: Unit) -> bool:
	## where a straight rocket at e would burst: it must be near a foe and clear of the squad
	var hp_ := Vector2(u.x + (6 if e.x >= u.x else -6), u.y - u.h + 10)
	var ang := atan2(e.y - 12 - hp_.y, e.x - hp_.x)
	var tr := b.trace_bullet(hp_.x, hp_.y, ang, 1400, 0, u, false)
	var p = null
	if tr.hits.size():
		p = Vector2(tr.hits[0].x, tr.hits[0].y)
	elif tr.end != null:
		p = Vector2(tr.end.x, tr.end.y)
	if p == null:
		return false
	var r: float = c.get("radius", 30)
	return not squad_near(b, p, r + 24) and foe_near(b, p, r + 10)

var bot_stats := {}
var pt_tag := "bot"
var stuck_shot := {}
var bot_last := ""
# trailer: the bot plays at normal speed, lingers on its aim like a player, and the trailer can deal it cards
var bot_speed := 0.0
var bot_hold := 0
var bot_hook := Callable()

func bot_commit(b: Battle, p: Vector2) -> void:
	if bot_hold > 0:
		b.mouse = p + Vector2(randf_range(-30, 30), randf_range(-20, 20))
		await frames_wait(bot_hold / 2 + randi() % (bot_hold / 2 + 1))
		b.mouse = p
		await frames_wait(bot_hold / 2)
	b.commit_aim(p)

func bot(mission: int, max_rounds: int, fresh := true, custom := {}) -> bool:
	## A simple autoplayer: shoot the nearest visible enemy, lob at clusters, heal, push right.
	if fresh:
		Run.new_run()
	var b: Battle = main.start_battle(mission, custom)
	cur_b = b
	stuck_shot = {}
	b.autopick = 0
	b.speed = bot_speed if bot_speed > 0 else (24.0 if playtest_debug else 8.0)
	b.debug = playtest_debug
	bot_stats = {"actions": 0, "enemy_ticks": 0, "hp_lost": 0, "round_hp": []}
	var res := {"done": false, "won": false, "line": ""}
	# read the battle before Main's handler frees it
	b.mission_over.disconnect(main._on_mission_over)
	b.mission_over.connect(func(w):
		res.done = true; res.won = w
		res.line = "rounds %d score %d kills %d cam %d/%d alive %d" % [b.round_n, b.score, b.stats.kills, int(b.cam_x), b.world_w, b.squad_alive().size()]
		bot_stats.merge({"rounds": b.round_n, "kills": b.stats.kills, "downs": b.stats.kia, "fallen": b.stats.fallen.duplicate(), "cam": int(b.cam_x), "world": b.world_w, "alive": b.squad_alive().size(), "ticks": b.t}), CONNECT_ONE_SHOT)
	# Main's handler frees the battle. It runs once the turn loop below has let go of it (M15): calling
	# it from inside the signal left the loop's waits holding a freed battle ("Lambda capture was freed").
	var last_shot := 0
	while not res.done and b.round_n < max_rounds:
		await until(func(): return res.done or (b.state == "player" and not b.busy), 20000)
		if res.done:
			break
		if bot_hook.is_valid():
			await bot_hook.call(b)
		for u in b.squad_alive():
			if res.done or b.state != "player":
				break
			b.select_unit(u)
			# step off an airstrike marker before anything else
			var mk: Array = b.strikes.filter(func(k): return not k.get("friendly", false) and absf(k.x - u.x) < 64)
			if mk.size() and u.move_left > 20:
				var away: float = u.x + 90.0 if u.x >= mk[0].x else u.x - 90.0
				if b.strikes.any(func(k): return absf(k.x - away) < 64):
					away = u.x - 90.0 if away > u.x else u.x + 90.0
				b.do_move(u, away)
				await until(func(): return res.done or not b.busy, 20000)
			# V4: in the volcano, climb above where the lava will be next round before anything else
			if b.rules.get("lava", 0.0) > 0 and b.lava_k < Battle.LAVA_MAX and b.rounds_since_scroll + 1 > b.stall_limit() and u.move_left > 20 and not u.dead \
					and u.y > b.biome_rules.lava_y() - b.biome_rules.lava_step() * 2.0 - 4.0:
				var best := {"x": u.x, "y": u.y}
				var dx: float = -u.move_left
				while dx <= u.move_left:
					var nx: float = u.x + dx
					dx += 24.0
					if nx < b.cam_x + 14 or nx > b.cam_x + b.W - 14:
						continue
					var sim := b.phys.sim_walk(u, nx, absf(nx - u.x) + 8)
					if not sim.pts.is_empty() and sim.y < best.y - 8:
						best = {"x": sim.x, "y": sim.y}
				if best.x != u.x:
					print("[lava] %s climbs %d,%d -> %d,%d (lava %d)" % [u.def.key, int(u.x), int(u.y), int(best.x), int(best.y), int(b.biome_rules.lava_y())])
					b.do_move(u, best.x)
					await until(func(): return res.done or not b.busy, 20000)
			# R10: when the ground is giving way behind the squad, walk out of the next round's bite first
			# (a player sees the banner and the red zone; the bot used to stand in it and drown)
			if not b.crumble.is_empty() and b.crumble.get("on", false) and b.crumble.x < b.crumble.x1 and not u.dead and u.move_left > 20 \
					and u.x < b.crumble.x + Data.CRUMBLE_STEP + 24:
				var safe: float = b.crumble.x + Data.CRUMBLE_STEP + 40
				var best_x: float = u.x
				var dx: float = 24.0
				while dx <= u.move_left:
					var nx: float = u.x + dx
					dx += 24.0
					if nx > b.cam_x + b.W - 14:
						break
					var sim := b.phys.sim_walk(u, nx, absf(nx - u.x) + 8)
					if not sim.pts.is_empty() and sim.x > best_x:
						best_x = sim.x
						if best_x >= safe:
							break
				if best_x > u.x + 8:
					print("[crumble] %s steps %d -> %d (edge %d)" % [u.def.key, int(u.x), int(best_x), int(b.crumble.x)])
					b.do_move(u, best_x)
					await until(func(): return res.done or not b.busy, 20000)
			var guard := 0
			while guard < 8 and not res.done and b.state == "player":
				guard += 1
				await until(func(): return res.done or not b.busy, 20000)
				if res.done or u.dead:
					break
				var played := false
				var foes: Array = b.units.filter(func(o): return not o.dead and not o.gone and ((o.team == "enemy" and o.active) or (o.kind == "charge" and not o.primed) or o.kind == "dump") and absf(o.x - u.x) < 900)
				# B6: a demolish op's supply dumps rank with radios
				var prio := func(o): return (0 if o.kind == "charge" else (1 if o.type == "radio" or o.kind == "dump" else 2)) * 10000 + absf(o.x - u.x)
				foes.sort_custom(func(p1, p2): return prio.call(p1) < prio.call(p2))
				for i in u.hand.size():
					var c := Data.card(u.hand[i])
					if u.energy < b.card_cost(u, u.hand[i]):
						continue
					if c.type == "SELF" and not c.get("overwatch", false) and not b.self_no_target(u, c):
						bot_last = c.get("name", "?")
						b.select_card(i)
						played = true
						break
					if c.type == "ALLY":
						var hurt := b.squad_alive().filter(func(s): return s.hp < s.max_hp - 6 and b.ally_valid(u, s, c))
						if hurt.size():
							bot_last = c.get("name", "?")
							b.select_card(i)
							b.play_on_target(hurt[0])
							played = true
							break
						continue
					for e in foes.slice(0, 6):
						if c.type == "AIM":
							var aa := b.aim_angle(u, c, Vector2(e.x, e.y - e.h * 0.6))
							var tr := b.trace_bullet(aa.mx, aa.my, aa.a, c.range, c.get("bounce", 0), u, c.get("pierce", false))
							var safe: bool = not tr.hits.any(func(h): return h.u.team == "squad" or h.u.kind == "pow")
							if safe and c.has("radius") and tr.hits.size():
								safe = not squad_near(b, Vector2(tr.hits[0].x, tr.hits[0].y), c.radius + 20)
							if safe and tr.hits.any(func(h): return h.u.team == "enemy" or h.u.is_prop() or h.u.kind == "dump"):
								bot_last = c.get("name", "?")
								b.select_card(i)
								await bot_commit(b, Vector2(e.x, e.y - e.h * 0.6))
								played = true
						elif e.kind == "charge":
							continue
						elif c.type == "ARC" and absf(e.x - u.x) < 260 and absf(e.x - u.x) > 70 and not c.get("smoke", false):
							var hx: float = u.x + (6 if e.x > u.x else -6)
							var hy: float = u.y - u.h + 10
							var sol = b.phys.solve_arc(hx, hy, e.x, e.y - 4, c.get("wind", 1.0), 13)
							if sol == null:
								continue
							var land := b.phys.sim_arc(hx, hy, sol.vx, sol.vy, c.get("wind", 1.0), 320)
							var rr: float = c.get("radius", 30) + (60.0 if c.get("bounce", false) else 0.0) + (60.0 if c.has("cluster") else 0.0)
							if land.end and not squad_near(b, Vector2(land.x, land.y), rr + 50) and not squad_near(b, Vector2(e.x, e.y - e.h / 2.0), rr + 50) and foe_near(b, Vector2(land.x, land.y), rr + 10):
								bot_last = c.get("name", "?")
								b.select_card(i)
								var pw := Vector2(sol.vx, sol.vy).length()
								await bot_commit(b, Vector2(hx, hy) + Vector2(sol.vx, sol.vy).normalized() * (pw / 13.0 * 220))
								played = true
						elif c.type == "LINE" and not c.get("grapple", false) and not c.get("jump", false) and not c.get("rush", false) and not c.get("drill", false) and absf(e.x - u.x) > 80 and rocket_safe(b, u, c, e):
							bot_last = c.get("name", "?")
							b.select_card(i)
							await bot_commit(b, Vector2(e.x, e.y - 12))
							played = true
						elif c.type == "MELEE" and b.melee_valid(u, e, c):
							bot_last = c.get("name", "?")
							b.select_card(i)
							b.play_on_target(e)
							played = true
						if played:
							break
					if played:
						break
				if not played:
					break
				if playtest_debug:
					var en := nearest_enemy(b, u)
					print("[act r%d] %s plays %s at %s" % [b.round_n, u.def.key, bot_last, ("%s dx%d" % [en.type, int(en.x - u.x)]) if en != null else "-"])
				bot_stats.actions += 1
				await until(func(): return res.done or not b.busy, 20000)
			if res.done or b.state != "player":
				break
			await until(func(): return res.done or not b.busy, 20000)
			if u.move_left > 20 and not u.dead:
				var e2 := nearest_enemy(b, u)
				# keep spacing: each soldier stops 60px behind the one ahead
				var order := b.squad_alive()
				order.sort_custom(func(a, c): return a.x > c.x)
				var lead_x: float = minf(u.x + u.move_left, order[-1].x + 340.0) if order[0] == u else order[0].x
				var tx: float = minf(u.x + u.move_left, lead_x - 60.0 * order.find(u))
				if e2 != null and e2.x - u.x < 140:
					tx = minf(tx, u.x + 10)
				if tx < u.x + 4:
					tx = u.x - 30 if order.find(u) > 0 else u.x
				if bot_hold > 0:
					tx += randf_range(-28, 28)  # trailer: nobody walks to the exact pixel
				# stop short of mines, live charges and leaking fuel instead of walking onto them
				var hz: Array = b.units.filter(func(o): return not o.dead and not o.gone and ((o.kind == "mine" and not o.primed) or o.kind == "charge" or (o.kind == "fuel" and o.leak != null)) and o.x > u.x - 4 and absf(o.y - u.y) < 40)
				for o in hz:
					var keep: float = 18.0 if o.kind == "mine" else 70.0
					if o.x - keep < tx and o.x > u.x:
						tx = maxf(u.x, o.x - keep)
				for k in b.strikes:
					if not k.get("friendly", false) and absf(k.x - tx) < 64:
						tx = k.x - 70 if u.x < k.x else k.x + 70
				b.do_move(u, tx)
				bot_stats.actions += 1
				await until(func(): return res.done or not b.busy, 20000)
				if res.done:
					break  # the move ended the mission and Main freed the battle
				# take a ladder when one is right ahead and the way on foot is blocked
				var climbed := false
				for L in b.T.ladders:
					if not u.dead and u.move_left > 20 and L.x > u.x - 10 and L.x - u.x < 40 and absf(L.bot - u.y) < 16 and L.offx > L.x - 30:
						b.do_climb(u, L)
						await until(func(): return res.done or not b.busy, 20000)
						climbed = true
						break
				# a wall right ahead and a Drill in hand: bore straight through it
				var di: int = u.hand.map(func(h): return h.key).find("drill")
				if not climbed and di >= 0 and not u.dead and u.move_left > 20 and b.state == "player" and b.phys.sim_walk(u, u.x + 40, 40).used < 4 and b.drill_face(u, u.x, u.y, Vector2(1, 0)):
					var x0d: float = u.x
					b.select_card(di)
					await bot_commit(b, Vector2(u.x + 200, u.y - u.h / 2.0))
					await until(func(): return res.done or not b.busy, 20000)
					if res.done:
						break
					if playtest_debug:
						print("[drill r%d] %s %d -> %d" % [b.round_n, u.def.key, int(x0d), int(u.x)])
					climbed = true
				# otherwise hop the wall, gap or mine, aiming for the farthest dry spot it can reach
				var mine_ahead: bool = b.units.any(func(o): return o.kind == "mine" and not o.primed and not o.gone and o.x > u.x and o.x - u.x < 30 and absf(o.y - u.y) < 12)
				if not climbed and not u.dead and u.move_left > 20 and u.energy >= 1 and b.state == "player" and (mine_ahead or b.phys.sim_walk(u, u.x + 40, 40).used < 4):
					var hopped := false
					for attempt in 2:
						if attempt == 1:
							# pressed against a fence or wall: back off for a run-up and try again
							if u.move_left < 60 or res.done:
								break
							b.do_move(u, u.x - 44)
							await until(func(): return res.done or not b.busy, 20000)
							if res.done or u.dead or u.move_left < 1:
								break
						var x0: float = u.x
						var jx: float = x0 + 190.0
						while jx > x0 + 30 and not hopped:
							for lift in [90.0, 150.0]:
								var jy = b.T.stand_y(jx, u.y - lift)
								# a person picks a spot with footing either side, not a bank edge, and never
								# the spot a squadmate just sank from
								var jl = b.T.stand_y(jx - 14, u.y - lift)
								var jr = b.T.stand_y(jx + 14, u.y - lift)
								var firm: bool = jl != null and jr != null and absf(jl - jy) < 10 and absf(jr - jy) < 10 if jy != null else false
								if jy != null and jy < Battle.WATER_Y - 4 and firm and not hop_sank.any(func(sx): return absf(sx - jx) < 40):
									var aim := hop_aim(b, u, jx)
									if aim.e < 10:
										await play_hop(b, u, aim.v)
										if is_instance_valid(u) and (u.sunk or u.dead):
											hop_sank.append(jx)
										hopped = true
										break
							jx -= 10
						if hopped:
							break
					if playtest_debug and not hopped:
						print("[stuck r%d] %s at %d,%d climbed %s hand %s" % [b.round_n, u.def.key, int(u.x), int(u.y), climbed, u.hand.map(func(h): return h.key)])
						if not stuck_shot.has(u.def.key):
							stuck_shot[u.def.key] = true
							await shot("stuck_%s_r%d_%s" % [pt_tag, b.round_n, u.def.key])
				elif playtest_debug and climbed:
					print("[climb r%d] %s now %d,%d" % [b.round_n, u.def.key, int(u.x), int(u.y)])
		if res.done:
			break
		if b.round_n - last_shot >= 3 or b.round_n == 1:
			last_shot = b.round_n
			await shot("bot_m%d_r%02d" % [mission, b.round_n])
		if playtest_debug:
			for s in b.squad_alive():
				if b.T.solid(s.x, s.y - s.h / 2.0) or s.x < 0 or s.x > b.world_w or s.y > Battle.WATER_Y:
					print("[glitch r%d] %s at %d,%d solid %s" % [b.round_n, s.def.key, int(s.x), int(s.y), b.T.solid(s.x, s.y - s.h / 2.0)])
			print("[pos r%d] cam %d alert %d squad %s foes %s" % [b.round_n, int(b.cam_x), b.alert, b.squad_alive().map(func(x): return "%s@%d,%d e%d m%d" % [x.def.key, int(x.x), int(x.y), x.energy, int(x.move_left)]), b.units.filter(func(o): return o.team == "enemy" and not o.dead and o.active).map(func(o): return "%s@%d" % [o.type, int(o.x)])])
		var hp0: int = b.squad_alive().reduce(func(a, x): return a + x.hp, 0)
		var t0 := b.t
		b.end_turn(true)
		await until(func(): return res.done or (b.state == "player" and not b.busy) or b.state == "over", 30000)
		bot_stats.enemy_ticks += b.t - t0
		var hp1: int = b.squad_alive().reduce(func(a, x): return a + x.hp, 0)
		bot_stats.round_hp.append(hp0 - hp1)
	if res.done:
		main._on_mission_over(res.won)
	if not res.done:
		res.line = "rounds %d score %d kills %d cam %d/%d alive %d" % [b.round_n, b.score, b.stats.kills, int(b.cam_x), b.world_w, b.squad_alive().size()]
	if not res.done:
		bot_stats.merge({"rounds": b.round_n, "kills": b.stats.kills, "downs": b.stats.kia, "fallen": b.stats.fallen.duplicate(), "cam": int(b.cam_x), "world": b.world_w, "alive": b.squad_alive().size(), "ticks": b.t})
	bot_stats.merge({"done": res.done, "won": res.won})
	print("[bot] mission ", mission, " done ", res.done, " won ", res.won, " ", res.get("line", ""), " lv ", Run.soldiers.map(func(s): return s.lvl), " scrip ", Run.scrip)
	if res.done:
		await frames_wait(5)
	return res.won

func press_first() -> void:
	for c in main.screen.get_children():
		if c.has_signal("pressed"):
			c.pressed.emit()
			return

func bot_shop() -> Dictionary:
	## B6: spend scrip at HQ like a sensible player. Dog tags first, then Drill Sergeant levels for
	## whoever is behind, then one card each for the lowest-level soldiers. Prints one [shop] line.
	var spent := {"tags": 0, "drill": 0, "cards": 0, "scrip": 0}
	var s0 := Run.scrip
	for x in Run.soldiers:
		while x.alive and x.tags < Data.DOG_TAGS and Run.scrip >= Services.price(Data.TAG_PRICE):
			Run.scrip -= Services.price(Data.TAG_PRICE)
			x.tags += 1
			spent.tags += 1
	for k in 3:
		var behind: Array = Run.soldiers.filter(func(x): return Run.drill_ok(x))
		if behind.is_empty() or Run.scrip < Services.price(Data.DRILL_PRICE):
			break
		behind.sort_custom(func(a, b): return a.lvl < b.lvl)
		var x: Dictionary = behind[0]
		var opts := Run.level_options(x)
		Run.scrip -= Services.price(Data.DRILL_PRICE)
		Run.drill_level(x)
		if opts.size():
			Run.apply_option(x, opts[randi() % opts.size()])
		spent.drill += 1
	var order: Array = Run.soldiers.filter(func(x): return x.alive)
	order.sort_custom(func(a, b): return a.lvl < b.lvl)
	for x in order:
		var cards: Array = Run.level_options(x).filter(func(o): return o.kind == "card")
		if cards.is_empty():
			continue
		var o: Dictionary = cards[0]
		var p := Services.price(Data.card_price(o.key, int(o.get("tier", -1))))
		if Run.scrip < p:
			break
		Run.scrip -= p
		x.deck.append(Run.new_card(o.key, int(o.get("tier", -1)), "shop"))
		spent.cards += 1
	spent.scrip = s0 - Run.scrip
	print("[shop] ", JSON.stringify(spent), " left ", Run.scrip)
	return spent

func op_battle(job: String) -> Battle:
	## A campaign op on Mudflat Landing with the given job, held at the first player turn.
	var sc: Dictionary = Run.sector("d1").duplicate()
	sc["job"] = job
	Run.mission = int(Run.camp.ops)
	Run.level = Run.make_op(sc)
	var b: Battle = main.start_battle(0, Run.level)
	b.mission_over.disconnect(main._on_mission_over)
	b.mission_over.connect(func(w): b.set_meta("result", w), CONNECT_ONE_SHOT)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 16.0
	return b

func op_end(b: Battle) -> Variant:
	## Runs the job check like the end of an action would and waits for the battle to finish.
	# X3: nobody answers level-up modals here, so drop rewards the op's kills queued
	b.lvl_queue.clear(); b.loot_queue.clear(); b.drop_queue.clear()
	await b.camp_ops.job_ends()
	await until(func(): return b.has_meta("result"), 3000)
	return b.get_meta("result") if b.has_meta("result") else null

func gear_panel(b: Battle):
	for c in b.hud.modal.get_children():
		if c.get_script() == HudScript.GearPickScript and not c.is_queued_for_deletion():
			return c
	return null

func settle_picking(b: Battle) -> bool:
	## Waits for an action to finish, taking the first option on any level-up or loot prompt it opens.
	for i in 3200:
		if not b.busy:
			return true
		if modal_title(b) != "":
			b.hud.picked.emit(0)
			await frames_wait(10)
		await get_tree().process_frame
	return false

func j2_enemy(b: Battle, type: String, x: float) -> Unit:
	var e := b.mk_enemy(type, x, b.T.stand_y(x, 0))
	e.active = true
	b.units.append(e)
	return e

func nc_battle(draft: Array) -> Battle:
	for k in draft:
		if not Run.meta.unlocked.has("cls_" + k):
			Run.meta.unlocked.append("cls_" + k)
	Run.meta["draft"] = draft
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	return b

func nc_enemy(b: Battle, x: float, hp := 60) -> Unit:
	var e := b.mk_enemy("grunt", x, b.T.stand_y(x, 0))
	e.active = true
	e.hp = hp; e.max_hp = hp
	b.units.append(e)
	return e

func nc_ready(b: Battle, u: Unit) -> void:
	u.energy = 5
	b.sel = u; b.state = "player"; b.busy = false

func count_cells(b: Battle, x: float, y: float, w: float, h: float) -> int:
	var n := 0
	for cy in range(int(y / 4), int((y + h) / 4)):
		for cx in range(int(x / 4), int((x + w) / 4)):
			if b.T.grid[cy * b.T.cols + cx] != 0:
				n += 1
	return n

func m_battle(id: String, segs: Array) -> Battle:
	## A short level of one biome: the start, the given segments, a camp and the arena.
	var bm: Dictionary = Data.BIOMES[id]
	var lvl := {"name": bm.name, "theme": bm.theme, "biome": id, "look": bm.look, "rules": bm.rules, "segments": ["start"] + segs + ["camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": bm.text, "encounter": "", "boss": "hiveship" if id == "hive" else "boar", "walker": false, "miniboss": "jwalker"}
	Run.new_run()
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	return b

func m_clear(b: Battle) -> void:
	for o in b.units:
		if o.team == "enemy" or o.team == "neutral":
			o.gone = true

# ---------------------------------------------------------------- Sprite Fusion effects
func vfx_cost(b: Battle) -> float:
	## Milliseconds one repaint of every live effect takes.
	var t0 := Time.get_ticks_usec()
	b.vfx.paint()
	return (Time.get_ticks_usec() - t0) / 1000.0

func e_battle(event: String, bounties := []) -> Battle:
	var lvl := Run.make_level("desert", 0)
	lvl["event"] = event
	lvl["bounties"] = bounties
	lvl["encounter"] = ""
	Run.level = lvl
	var b: Battle = main.start_battle(0, lvl)
	b.autopick = 0  # a level-up earned in the last battle asks first
	await until(func(): return b.state == "player" and not b.busy)
	b.autopick = -1
	b.speed = 2.0
	return b

func watch_chunks(b: Battle, max_frames: int, st := {}) -> Dictionary:
	## Step frames until every falling piece has come to rest; note how far they turned and how many were in the air.
	## Pass the st of an earlier watch to keep counting from it (frames spent taking screenshots, say).
	if st.is_empty():
		st.merge({"frames": 0, "ang": 0.0, "most": 0, "usec": 0, "life": 0})
	var stop: int = st.frames + max_frames
	while st.frames < stop:
		for c in b.T.chunks:
			st.ang = maxf(st.ang, absf(c.ang))
			st.life = maxi(st.life, c.life)
		st.most = maxi(st.most, b.T.chunks.size())
		var t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		st.usec += Time.get_ticks_usec() - t0
		st.frames += 1
		if b.T.chunks.is_empty():
			break
	return st

func drop_block(b: Battle, x: float, y: float, w: float, h: float, m: int):
	## Lift a block of cells off the map at (x, y) and let it fall as one piece.
	var cells: Array = []
	for ry in int(h / 4):
		for rx in int(w / 4):
			cells.append([int(x / 4) + rx, int(y / 4) + ry, m, 0])
	return b.T.chunk_from_cells(cells, null)

func _has_text(n: Node, t: String) -> bool:
	if n.get("text") is String and n.text == t:
		return true
	return n.get_children().any(func(c): return _has_text(c, t))


func start_run_hq() -> void:
	## A fresh quick run straight to HQ: takes the first run order on offer (V9).
	main.start_run()
	if main.screen != null and main.screen.get("mode") == "orders":
		Run.take_run_order(Run.run_order_offer[0])
		main.show_hq(false)


const V3_SEGS := ["dunes", "oasis", "sphinx", "gatehouse", "barracks", "swamp", "temple", "canopy", "stilts", "mangrove", "tankfarm", "pipeline",
	"switchback", "pass", "seawall", "drydock", "courtyard", "pagoda", "icefall", "lodge", "overpass", "rubble", "cavern", "crossing", "boxcars",
	"caboose", "vents", "obsidian", "nest", "spires", "bridgedeck", "elevator"]


var guide_hops := 0  # live fire: soldiers skipped in a row with nothing to shoot

func guide_act(b: Battle) -> String:
	## One move of a recruit who does nothing but what the highlight says. Returns what it did.
	var tg: Dictionary = b.boot_camp.guide_target()
	var G: Array = b.lesson().get("guide", [])
	var step: Array = G[mini(b.guide_i, G.size() - 1)]
	var u: Unit = b.sel
	if tg.is_empty():
		await frames_wait(15)
		return "none"
	if tg.has("w") and b.lesson().get("live", false):
		if b.card_idx >= 0:
			b.cancel_card()
		tg = {"r": Rect2(), "hand": true}
	if tg.has("r"):
		var hi: Array = step[1]
		var k := str(hi[0])
		if tg.get("label", "") == "PICK A CARD" or tg.get("hand", false):
			k = "hand"
		if tg.get("btn", "") == "end":
			# wait for the NEXT player turn: right after end_turn the state can still read "player",
			# and a second END TURN then spent the lesson's next turn too (flaky lesson 3)
			var r0: int = b.round_n
			b.end_turn(true)
			await until(func(): return gone(b) or (b.round_n > r0 and b.state == "player" and not b.busy), 900)
			return "end turn"
		if tg.get("btn", "") == "jet":
			b.toggle_jet()
			await frames_wait(4)
			return "jet on"
		if k == "hand":
			# any card that hurts, at the nearest Jackal
			for i in u.hand.size():
				var c := Data.card(u.hand[i])
				if Data.is_attack(c) and c.type in ["AIM", "ARC"] and b.card_cost(u, u.hand[i]) <= u.energy:
					var e = b.boot_camp.nearest_enemy()
					var key := str(u.hand[i].key)
					b.aim_hold = true
					await aim_card(b, i, Vector2(e.x, e.y - e.h * 0.6))
					return "attack " + key
			guide_hops += 1
			if guide_hops <= b.squad_alive().size() and b.squad_alive().any(func(o): return o != u and o.energy > 0):
				b.next_unit()
				await frames_wait(6)
				if b.sel != u:
					return "next soldier"
			guide_hops = 0
			var r1: int = b.round_n
			b.end_turn(true)
			await until(func(): return gone(b) or (b.round_n > r1 and b.state == "player" and not b.busy), 1500)
			return "end turn (nothing to shoot)"
		# a card: click it
		for i in hud_cards().size():
			if Rect2(hud_cards()[i].position, Vector2(hud_cards()[i].size.x, 70)).encloses(tg.r):
				b.select_card(i)
				await frames_wait(4)
				return "card %d" % i
		return "card?"
	var p: Vector2 = tg.w
	if step[2] == "above" or b.jet_hold:
		# jet: hold toward the ring, then over the flag and let go
		b.mouse = p
		if not b.jet_hold:
			b.start_jet(u)
		if step[2] == "above":
			await until(func(): return gone(b) or u.fuel <= 0 or b.guide_i > 2, 600)
			print("[guided] jet up: at %s fuel %d flag %s ring %s hold %s" % [px(b), u.fuel, b.lesson_flag(), p, b.jet_hold])
			return "jet up"
		await until(func(): return gone(b) or u.fuel <= 0 or (absf(u.x - p.x) < 30 and absf(u.vx) < 1.5), 600)
		if is_instance_valid(b):
			b.jet_hold = false
		await until(func(): return gone(b) or (not b.busy and not u.air), 600)
		return "jet over"
	if b.card_idx >= 0:
		b.aim_hold = true
		b.mouse = p
		await frames_wait(3)
		b.world_click(p)
		await frames_wait(2)
		await until(func(): return gone(b) or (not b.busy and b.settled()), 1500)
		await frames_wait(6)
		return "aim %d,%d" % [p.x, p.y]
	await walk(b, p.x)
	return "walk %d" % p.x

func hud_cards() -> Array:
	return main.battle.hud.cards if main.battle != null and main.battle.hud != null else []


func boss_arena(kit := "standard", biome := "desert") -> Battle:
	## A level 2 fight with the Boar (or the level's boss) on screen and everything else gone.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	Run.seed_val = 31
	var lv := Run.make_level(biome, 1)
	if kit != "":
		lv.boar_kit = kit
		lv.boss = "boar"  # the desert can roll a Stormcrow now
	Run.level = lv
	var b: Battle = main.start_battle(1, lv)
	await until(func(): return b.state == "player" and not b.busy)
	return b

func the_boss(b: Battle) -> Unit:
	for u in b.units:
		if b.is_boss(u):
			return u
	return null


func boss_level(boss: String, biome := "desert") -> Battle:
	## A level 2 fight against one of the epic bosses, everything else cleared, the boss on screen
	## and its entrance played out.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	Run.seed_val = 31
	var lv := Run.make_level(biome, 1)
	lv.boss = boss
	Run.level = lv
	var b: Battle = main.start_battle(1, lv)
	await until(func(): return b.state == "player" and not b.busy)
	return b

func boss_turn(b: Battle, u: Unit) -> void:
	var fin := [false]
	var go := func():
		await b.foe_ai.enemy_act(u)
		fin[0] = true
	go.call()
	await until(func(): return fin[0], 4000)
	await until(func(): return b.settled(), 900)

func unit_of(b: Battle, type: String) -> Unit:
	for u in b.units:
		if u.type == type and not u.dead and not u.gone:
			return u
	return null
