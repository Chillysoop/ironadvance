extends "res://tools/tests/t01_ui_tutorial.gd"
## Test scenarios, part 2: fieldfix, hazards, aliens, aliens2, aliens3, aliens4, aliens5, aliens6, aliens7, aliens8, camp, jumppack, stranded, drill, owcine, soldat2, soldat3. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


func fieldfix() -> void:
	## Bounty board on the field, big hands, vehicle cards on exit, zone advance (2026-10-29).
	Run.new_run()
	Run.mission = 0
	Run.pick_biome("city")
	var m: Dictionary = Run.current_mission().duplicate(true)
	m["bounties"] = ["nofall", "melee3", "fast"]
	var b: Battle = main.start_battle(0, m)
	await until(func(): return b.state == "player" and not b.busy)
	await frames_wait(30)
	await shot("fieldfix_start")
	# the bounty board stays up; one that can't be earned any more is struck through
	var bb: Array = b.bounty_board()
	check(bb.size() == 3 and bb.all(func(r): return r.state == ""), "three open bounties on the field board")
	b.stats.falls = 1
	b.stats.melee_kills = 3
	bb = b.bounty_board()
	check(bb[0].state == "lost", "SURE FOOTED is lost after a fall")
	check(bb[1].state == "done", "UP CLOSE is done after 3 melee kills")
	b.round_n = 19
	check(b.bounty_board()[2].state == "lost", "BLITZ is lost after round 18")
	b.round_n = 1
	await frames_wait(4)
	await shot("fieldfix_board")
	# a 10-card hand like the one in the 2026-10-29 screenshot: every overlapped card shows its name in its strip, the hovered one draws on top
	var u: Unit = b.sel
	for k in ["frag", "knife", "pistol", "cluster", "frag"]:
		u.hand.append(Run.new_card(k) if Data.CARDS.has(k) else Run.new_card("frag"))
	u.energy = 3
	b.ui_dirty = true
	await frames_wait(6)
	var hud = b.hud
	check(hud.cards.size() == u.hand.size() and hud.cards[0].compact(), "a crowded hand shows compact strips (%d cards)" % hud.cards.size())
	await shot("fieldfix_hand")
	hud.cards[3].hover = true
	await frames_wait(12)
	check(hud.cards[3].z_index > hud.cards[4].z_index and not hud.cards[3].compact(), "the hovered card rises over its neighbours in full")
	await shot("fieldfix_hand_hover")
	hud.cards[3].hover = false
	# leaving a vehicle strips every vehicle card: hijacked guns in hand, the deck's own in every pile
	u.hand = u.hand.slice(0, 4)
	b.vehicle_ops.mount(u, "walker", -1, false)
	var own1: Dictionary = Run.new_card("vulcan")
	var own2: Dictionary = Run.new_card("stomp")
	var own3: Dictionary = Run.new_card("mcannon")
	u.hand.append(own1)
	u.draw.append(own2)
	u.disc.append(own3)
	check(u.hand.any(func(h): return h.get("mechtemp", false)), "a hijacker holds the vehicle's cards")
	b.vehicle_ops.dismount(u, false)
	var veh := func(h): return h.get("mechtemp", false) or Data.card(h).get("mech", false)
	check(not u.hand.any(veh) and not u.draw.any(veh) and not u.disc.any(veh), "on foot, no vehicle card is left in hand, draw or discard")
	check(u.mech_stash.size() == 3, "the deck's own vehicle cards are set aside (%d)" % u.mech_stash.size())
	await frames_wait(10)
	await shot("fieldfix_dismount")
	b.vehicle_ops.mount(u, "walker", -1, true)
	check(u.mech_stash.is_empty() and u.draw.has(own1) and u.draw.has(own2) and u.draw.has(own3), "back in a vehicle, they return to the draw pile")
	b.vehicle_ops.dismount(u, false)
	b.vpop = {}
	# the push zone stays locked while an enemy lives behind the line
	b.busy = false
	var line: float = b.cam_x + Battle.W * 0.72
	var foe: Unit = null
	for e in b.units:
		if e.team == "enemy" and not e.dead and e.x < b.cam_x + 1200:
			e.dead = true  # clear the screen so only the test's grunt is behind the line
			e.gone = true
	foe = b.mk_enemy("grunt", line - 60, b.T.stand_y(line - 60, 0))
	foe.active = true
	b.units.append(foe)
	var others: Array = b.squad_alive().filter(func(o): return o != u)
	for o in others:
		o.move_left = 0
	var cam0: float = b.cam_x
	u.x = line + 40
	u.y = b.T.stand_y(u.x, 0)
	await b.check_push(u)
	check(b.cam_x == cam0 and b.camp_ops.push_blockers().size() == 1, "an enemy behind the line keeps the map from moving")
	await frames_wait(4)
	await shot("fieldfix_locked")
	foe.dead = true
	foe.gone = true
	var xs0: Array = others.map(func(o): return o.x)
	await b.check_push(u)
	check(b.cam_x > cam0, "with the line clear, the push scrolls")
	var moved := true
	for i in others.size():
		var o: Unit = others[i]
		if o.x <= xs0[i] + 20 or o.x < u.x - 200:
			moved = false
		print("[fieldfix] %s x %d -> %d (pusher %d) move %d/%d" % [o.def.key, xs0[i], o.x, u.x, o.move_left, b.full_move(o)])
	check(moved, "squadmates left behind fall in behind the pusher for free")
	check(others.all(func(o): return o.move_left >= b.full_move(o)), "and their movement is refilled")
	await frames_wait(10)
	await shot("fieldfix_fallin")
	# the SV-001 Slug drives itself: it says so over it and on hover
	b.vpop = {}
	b.vtech.call_slug(u)
	var sl: Unit = b.units.back()
	await until(func(): return not sl.air, 600)
	for o in b.squad_alive():
		o.x = minf(o.x, sl.x - 60)
	check(b.unit_at_p(Vector2(sl.x, sl.y - 20)) == sl, "hovering the Slug finds it for the info box")
	get_viewport().warp_mouse(b.get_global_transform_with_canvas() * Vector2(sl.x, sl.y - 20))
	await frames_wait(6)
	await shot("fieldfix_slug")

func hazards() -> void:
	## Set off each new set piece directly and check the physics does what the layout promises.
	# bridge: blow a post, the deck and the Jackal on it go into the river
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var br := find_struct(b, "bridge")
	cam_on(b, (br.x0 + br.x1) / 2.0)
	var rider: Unit = null
	for u in b.units:
		if u.team == "enemy" and u.x > br.x0 and u.x < br.x1:
			rider = u
	await frames_wait(10)
	await shot("hz_bridge_before")
	b.explode(br.posts[0], br.y + 40, 22, 0, b.squad()[0])
	await frames_wait(20)
	await shot("hz_bridge_falling")
	await until(func(): return b.settled(), 1200)
	await frames_wait(30)
	await shot("hz_bridge_after")
	check(br.down, "bridge collapses when a post is blown")
	check(rider != null and (rider.sunk or rider.dead), "the Jackal on the bridge goes into the river")
	# the posts that are left are stepping stones: hop bank to post to post to the far bank
	for o in b.units:
		if o.team != "squad" and o.x > br.x0 - 150 and o.x < br.x1 + 150:
			o.dead = true; o.gone = true  # clear the far bank so only the hops are tested
	var hopper: Unit = b.squad()[0]
	hopper.x = br.x0 - 14; hopper.y = b.T.stand_y(hopper.x, br.y - 40); hopper.air = false
	var stops: Array = []
	for px in br.posts:
		if b.T.solid(px, br.y + 10) and not b.T.solid(px, br.y + 2):
			stops.append(px)
	stops.append(br.x1 + 20)
	var hops := 0
	for tx in stops:
		if hopper.dead or hopper.sunk:
			break
		await hop_to(b, hopper, tx)
		hops += 1
	await shot("hz_bridge_hopped")
	check(not hopper.sunk and not hopper.dead and hopper.x > br.x1, "a soldier hops the broken bridge post to post (%d hops of %d, at x %d, far bank %d)" % [hops, stops.size(), hopper.x, br.x1])
	# fort: blow the base of the far wall and the whole fort drops onto its ground floor
	var ft := find_struct(b, "fort")
	cam_on(b, ft.x + ft.w / 2.0)
	await frames_wait(10)
	await shot("hz_fort_before")
	var g: float = b.T.ground_at(ft.x + ft.w / 2.0)
	var upper := b.units.filter(func(u): return u.team == "enemy" and not u.dead and absf(u.x - ft.x - ft.w / 2.0) < ft.w / 2.0 and u.y < g - 30)
	b.explode(ft.x + ft.w - 4, g - 16, 24, 0, b.squad()[0])
	await frames_wait(30)
	await shot("hz_fort_falling")
	await until(func(): return b.settled(), 1500)
	await frames_wait(20)
	await shot("hz_fort_after")
	var roof_y := -1.0
	for yy in range(int(ft.top) - 20, int(g) + 8, 2):
		if b.T.mat(ft.x + ft.w / 2.0, yy) == 2:
			roof_y = yy
			break
	check(roof_y < 0 or roof_y > ft.top + 24, "fort roof came down (roof was at %d, now %d, ground %d)" % [ft.top, roof_y, g])
	check(upper.any(func(u): return u.dead or u.hp < u.max_hp), "Jackals upstairs were hurt in the collapse (%d upstairs)" % upper.size())
	# mines: knock a Jackal onto one and walk a soldier onto another
	Run.new_run()
	b = main.start_battle(1)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	# the ridge cliff in mission 2 is a wall about head high: one hop gets up it
	var climber: Unit = b.squad()[1]
	var cl = null
	for L in b.T.ladders:
		if cl == null and L.offx > L.x and L.bot - L.top > 30:
			cl = L
	climber.x = cl.x - 16; climber.y = b.T.stand_y(climber.x, cl.bot - 30); climber.air = false
	cam_on(b, climber.x + 200)
	var y0 := climber.y
	for o in b.units:
		if o.kind == "crate" and absf(o.x - cl.offx) < 120:
			o.gone = true  # a random supply crate on the ledge would bump the hop
	await hop_to(b, climber, cl.offx + 20)
	check(climber.y < y0 - 30, "one hop gets a soldier up the %dpx ridge cliff (y %d -> %d)" % [cl.bot - cl.top, y0, climber.y])
	check(climber.move_left == 0, "a hop uses the rest of the soldier's movement")
	var mines := b.units.filter(func(u): return u.kind == "mine")
	check(mines.size() >= 5, "mission 2 has a minefield (%d mines)" % mines.size())
	var m0: Unit = mines[0]
	cam_on(b, m0.x)
	await frames_wait(10)
	await shot("hz_mine_before")
	var s0: Unit = b.squad()[0]
	s0.x = m0.x - 30; s0.y = b.T.stand_y(s0.x, m0.y - 40)
	var hp0 := s0.hp
	var sim := b.phys.sim_walk(s0, m0.x + 10, 80)
	b.phys.walk_along(s0, sim.pts)
	await frames_wait(6)
	await shot("hz_mine_click")
	await until(func(): return m0.gone, 400)
	await until(func(): return b.settled(), 800)
	check(m0.gone and s0.hp < hp0, "a soldier stepping on a mine sets it off")
	var m1: Unit = mines[1]
	var e := b.mk_enemy("grunt", m1.x - 4, m1.y - 50)
	b.units.append(e)
	e.vx = 0.3; e.vy = -2.0; e.air = true
	await until(func(): return m1.gone or (not e.air and e.vx == 0), 400)
	await until(func(): return b.settled(), 800)
	check(m1.gone, "a Jackal knocked onto a mine sets it off (landed %d, mine %d)" % [e.x, m1.x])
	for o in b.units:
		if o.is_body():
			o.gone = true  # bodies from that blast can land on a mine too; this check is about walking
	# that Jackal's body can be thrown onto the next mine and set it off: walk over one still armed
	var m2: Unit = mines.filter(func(m): return not m.primed and not m.gone and m != m0 and m != m1)[0]
	var walker := b.mk_enemy("grunt", m2.x - 30, b.T.stand_y(m2.x - 30, m2.y - 40))
	b.units.append(walker)
	var ws := b.phys.sim_walk(walker, m2.x + 30, 80)
	await b.phys.walk_along(walker, ws.pts)
	await frames_wait(30)
	check(not m2.primed, "a Jackal walking over its own mine leaves it alone")
	# the MOVE button and the after-wave drag never walk a soldier onto a mine
	var walker_s: Unit = b.squad_alive()[0]
	for o in b.squad_alive():
		if o != walker_s:
			o.x = maxf(0, m2.x - 400)  # out of the way so only one soldier walks
	walker_s.x = m2.x - 30; walker_s.y = b.T.stand_y(walker_s.x, m2.y - 40); walker_s.air = false
	walker_s.move_left = 200; walker_s.energy = 0
	b.cam_x = maxf(0, m2.x - 300); b.cam_tx = b.cam_x
	b.busy = false
	b.auto_advance()
	await until(func(): return not b.busy, 600)
	await frames_wait(30)
	check(not m2.primed and walker_s.x < m2.x, "MOVE stops short of an armed mine (soldier %d, mine %d)" % [walker_s.x, m2.x])
	var al := b.squad_alive()
	var dragged: Unit = al[0]
	var lane := b.cam_x + 16
	var lane_mine := b.mk_unit()
	lane_mine.team = "neutral"; lane_mine.kind = "mine"; lane_mine.w = 12; lane_mine.h = 6
	lane_mine.x = lane; lane_mine.y = b.T.stand_y(lane, b.T.ground_at(lane) - 40)
	b.units.append(lane_mine)
	dragged.x = lane - 200; dragged.y = lane_mine.y; dragged.air = false
	b.camp_ops.drag_stragglers()
	await frames_wait(30)
	check(not lane_mine.primed and absf(dragged.x - lane_mine.x) > dragged.w / 2.0 + 5, "dragging a straggler forward skips past a mine (soldier %d, mine %d)" % [dragged.x, lane_mine.x])
	# crane: shoot the cable, the container drops on the Boar
	Run.new_run()
	b = main.start_battle(2)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var cranes := b.T.structs.filter(func(s): return s.t == "crane")
	var cr: Dictionary = cranes[-1]
	cam_on(b, cr.hook)
	await frames_wait(20)
	var boss: Unit = null
	for u in b.units:
		if u.type == "boss":
			boss = u
	await shot("hz_crane_before")
	var top: float = b.T.ground_at(cr.x + 6) - cr.h
	b.T.carve(cr.hook, top + 8 + cr.rope / 2.0, 5, b.squad()[0])
	await frames_wait(40)
	await shot("hz_crane_falling")
	await until(func(): return b.settled(), 1200)
	await frames_wait(20)
	await shot("hz_crane_after")
	check(boss != null and (boss.cracked or boss.hp < boss.max_hp), "the crane container hits the Boar (hp %d/%d cracked %s)" % [boss.hp, boss.max_hp, boss.cracked])

func aliens() -> void:
	## The first Vharr: spawn casting by level, then each alien's marked move and its physics hook.
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	Run.level["garrison"] = "regular"  # a Bomb Squad or Flame Brigade garrison brings its own Bombers (V2)
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var types := b.units.filter(func(u): return u.team == "enemy").map(func(u): return u.type)
	check(not types.has("nade"), "no Jackal Bombers spawn (level 1: %s)" % str(types))
	check(types.has("grunt") and types.any(func(t): return Data.BIOME_ALIENS.desert.has(t)), "level 1 keeps riflemen with a few Vharr advisors")
	Run.level = Run.make_level("fortress", 1)
	Run.level["garrison"] = "regular"
	b = main.start_battle(1, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	# the level's Vharr encounter (queen, gate, hunt, outbreak) brings its own units into its stretch;
	# the casting rules below are about every other slot
	var est: Array = b.T.stretches[-1]
	for s2 in b.T.stretches:
		if b.T.yard.size() and s2[0] > b.T.yard[1]:
			est = s2
			break
	types = b.units.filter(func(u): return u.team == "enemy" and not (u.x >= est[0] - 30 and u.x <= est[1] + 260)).map(func(u): return u.type)
	check(not types.has("grunt") and not types.has("nade") and Data.BIOME_ALIENS.fortress.filter(func(t): return types.has(t)).size() >= 3, "level 2 gives every rifleman slot to the fortress's Vharr (%s)" % str(types))
	check(types.count("skitter") % 3 == 0, "Skitters come in packs of 3 (%d)" % types.count("skitter"))
	b.speed = 2.0
	# a flat stretch near the start for the duels
	var x0 := 300.0
	while not flat_open(b, x0 - 120, 420):
		x0 += 20
	# --- Skitter: closes in and pounces in one enemy phase
	var s := alien_field(b, x0)
	var sk := spawn_alien(b, "skitter", x0 + 200)
	var hp0 := s.hp
	await b.foe_ai.enemy_act(sk)
	await until(func(): return b.settled(), 600)
	await shot("alien_skitter")
	check(s.hp < hp0 and absf(sk.x - s.x) < 30, "a Skitter pounces and bites in the same phase (hp %d -> %d)" % [hp0, s.hp])
	# light: the same blast throws a Skitter twice as far as a Rifleman
	var gr := spawn_alien(b, "grunt", x0 + 60)
	var sk2 := spawn_alien(b, "skitter", x0 + 60)
	sk2.hp = 99; gr.hp = 99
	b.explode(x0 + 40, b.T.stand_y(x0 + 40, 0) - 10, 40, 1, s)
	check(absf(sk2.vx) > absf(gr.vx) * 1.8, "light Skitter flies twice as far (vx %.1f vs %.1f)" % [sk2.vx, gr.vx])
	await until(func(): return b.settled(), 900)
	# --- Squid Trooper: hovers, glides and fires its ray in one phase
	s = alien_field(b, x0)
	var sq := spawn_alien(b, "squid", x0 + 260)
	var gy: float = b.T.stand_y(sq.x, 0)
	check(sq.y < gy - 80, "a Squid Trooper hovers (%d above the floor)" % (gy - sq.y))
	sq.hold = true
	hp0 = s.hp
	await b.foe_ai.enemy_act(sq)
	await until(func(): return b.settled(), 600)
	await shot("alien_squid")
	check(s.hp < hp0, "the Squid fires its ray the same phase (hp %d -> %d)" % [hp0, s.hp])
	var hp1 := sq.hp
	b.damage(sq, sq.pod, s)
	check(sq.weight == "" and sq.hp == hp1, "the pod soaks damage first, then breaks")
	await until(func(): return b.settled(), 600)
	check(not sq.air and sq.hp < hp1, "the squid drops and takes crash damage (hp %d -> %d)" % [hp1, sq.hp])
	# --- Blinker: teleports behind the soldier and claws
	s = alien_field(b, x0 + 60)
	var bl := spawn_alien(b, "blinker", x0 + 240)
	hp0 = s.hp
	await b.foe_ai.enemy_act(bl)
	await shot("alien_blinker")
	await until(func(): return b.settled(), 600)
	check(s.hp < hp0, "a Blinker teleports in and claws the same phase (hp %d -> %d)" % [hp0, s.hp])
	s = alien_field(b, x0 + 60)
	var far := spawn_alien(b, "blinker", x0 + 500)
	await b.foe_ai.enemy_act(far)
	check(far.x > x0 + 300 and far.x < x0 + 500, "a Blinker farther than 360px walks closer instead (x %d)" % far.x)

func aliens2() -> void:
	## Step 3 of the alien plan: BREACH dial tags, the Swarm and Nest encounters, alien elites.
	Run.new_run()
	Run.mission = 1
	Run.roll_dial()
	check(Run.dial.all(func(id): return Run.dial_breach.has(id)), "the level 2 dial rolls a BREACH flag per biome")
	Run.mission = 0
	Run.roll_dial()
	check(Run.dial.all(func(id): return not Run.dial_breach[id]), "level 1 never rolls a BREACH")
	var lv := Run.make_level("fortress", 1, true)
	check(lv.breach and lv.encounter in Data.ENCOUNTERS, "a level 2 level carries its breach flag and an encounter (%s)" % lv.encounter)
	# the nest: three Hive Pods with staggered timers
	lv.encounter = "nest"
	Run.level = lv
	var b: Battle = main.start_battle(1, lv)
	await until(func(): return b.state == "player" and not b.busy)
	var hives := b.units.filter(func(u): return u.type == "hive")
	check(hives.size() == 3 and hives.map(func(h): return h.fl.hatch) == [2, 3, 4], "the Nest has 3 Hive Pods on staggered timers (%s)" % str(hives.map(func(h): return h.fl.get("hatch"))))
	cam_on(b, hives[1].x)
	await frames_wait(20)
	await shot("alien2_nest")
	b.speed = 2.0
	var x0 := 300.0
	while not flat_open(b, x0 - 120, 420):
		x0 += 20
	# hatching, then acid
	var s := alien_field(b, x0)
	var hv := spawn_alien(b, "hive", x0 + 200)
	var count := func(): return b.units.filter(func(u): return u.type == "skitter" and not u.dead).size()
	await b.foe_ai.enemy_act(hv)
	check(count.call() == 0 and hv.fl.hatch == 1, "a Hive Pod counts down first")
	await b.foe_ai.enemy_act(hv)
	check(count.call() == 2, "then hatches two Skitters (%d)" % count.call())
	s.x = hv.x + 10; s.y = b.T.stand_y(s.x, 0)
	b.damage(hv, 99, s)
	check(b.acids.size() == 1, "a dead Hive Pod leaves acid")
	var hp0 := s.hp
	b.vharr_ai.tick_acids()
	check(s.hp == hp0 - 3, "a soldier standing in acid takes 3 (hp %d -> %d)" % [hp0, s.hp])
	# the swarm tunnel: waves 3, 4, 3, then it caves in
	s = alien_field(b, x0)
	var bu := spawn_alien(b, "burrow", x0 + 220)
	var waves: Array = []
	for i in 3:
		var c0: int = count.call()
		await b.foe_ai.enemy_act(bu)
		waves.append(count.call() - c0)
	await b.foe_ai.enemy_act(bu)
	check(waves == [3, 4, 3] and bu.dead, "a tunnel sends waves %s and then caves in" % str(waves))
	await until(func(): return b.settled(), 600)
	await shot("alien2_swarm")
	# elites
	s = alien_field(b, x0)
	var br := spawn_alien(b, "skitter", x0 + 200)
	b.make_elite(br, "brood")
	b.damage(br, 99, s)
	check(count.call() == 2, "a BROOD Skitter splits into two (%d)" % count.call())
	s = alien_field(b, x0)
	var an := spawn_alien(b, "blinker", x0 + 120)
	b.make_elite(an, "anchored")
	an.hp = 99
	b.explode(an.x - 30, an.y - 10, 40, 1, s)
	check(absf(an.vx) < 0.01, "an ANCHORED alien is not knocked back")
	var body := spawn_alien(b, "grunt", an.x + 30)
	b.kill(body, s)
	b.make_elite(an, "hungry")
	an.max_hp = 99; an.hp = 50
	await b.foe_ai.enemy_act(an)
	check(an.hp >= 58 and body.gone, "a HUNGRY alien eats a body to heal (hp %d)" % an.hp)
	s = alien_field(b, x0)
	var al := spawn_alien(b, "squid", x0 + 200)
	var mate := spawn_alien(b, "squid", x0 + 300)
	b.make_elite(al, "alpha")
	check(b.vharr_ai.alpha_near(mate) and not b.vharr_ai.alpha_near(al), "an ALPHA makes others of its kind nearby act twice")
	check(Data.ELITES[b.pick_elite(true)].get("vharr", false) and not Data.ELITES[b.pick_elite(false)].get("vharr", false), "aliens and Jackals roll their own elites")
	# breach: a Jackal goes for the nearest alien instead of a far soldier
	s = alien_field(b, x0 - 100)
	var j := spawn_alien(b, "grunt", x0 + 260)
	var sk := spawn_alien(b, "skitter", x0 + 200)
	b.breach = false
	check(b.nearest_squad(j) == s, "outside a BREACH the Jackal targets your soldier")
	b.breach = true
	check(b.nearest_squad(j) == sk and b.nearest_squad(sk) == j, "in a BREACH the Jackal and the Skitter target each other")
	sk.dead = true; sk.gone = true
	var bk := spawn_alien(b, "blinker", x0 + 200)
	bk.hp = 99; bk.max_hp = 99
	for i in 3:
		await b.foe_ai.enemy_act(j)
		await until(func(): return b.settled(), 600)
	check(bk.hp < 99, "the Jackal shoots the alien instead (hp 99 -> %d)" % bk.hp)
	# Worms style: a Jackal with a shot already still moves before it fires
	b.breach = false
	s = alien_field(b, x0)
	var mover := spawn_alien(b, "grunt", x0 + 200)
	var mx := mover.x
	hp0 = s.hp
	await b.foe_ai.enemy_act(mover)
	await until(func(): return b.settled(), 600)
	check(absf(mover.x - mx) >= 30, "a Jackal with a clear shot still moves first (moved %d px)" % absf(mover.x - mx))

func aliens3() -> void:
	## More Vharr: Burrower, Grappler, Bloater, Dome Weaver, and the biome alien pools.
	Run.new_run()
	for id in Data.BIOME_ALIENS:
		check(Data.BIOME_ALIENS[id].all(func(t): return Data.ETYPES.has(t)), "%s has a valid alien pool" % id)
	Run.level = Run.make_level("desert", 1)
	var b: Battle = main.start_battle(1, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var types := b.units.filter(func(u): return u.team == "enemy").map(func(u): return u.type)
	check(types.has("burrower") and not types.has("blinker"), "the desert sends Burrowers, not Blinkers")
	b.speed = 2.0
	var x0 := 600.0
	flat_strip(b, x0 - 160, 620)
	# --- Burrower: can't be shot while buried, tunnels and bursts out under you
	var s := alien_field(b, x0)
	var bw := spawn_alien(b, "burrower", x0 + 260)
	check(bw.weight == "buried", "a Burrower starts buried")
	var hit := b.trace_bullet(x0 + 100, bw.y - 10, 0.0, 400, 0, s, false)
	check(not hit.hits.any(func(h): return h.u == bw), "bullets pass over a buried Burrower")
	var hp0 := s.hp
	await b.foe_ai.enemy_act(bw)
	await until(func(): return b.settled(), 900)
	await shot("alien3_burrower")
	check(bw.weight == "" and absf(bw.x - x0) < 80 and s.hp < hp0, "it tunnels over and bursts out under the soldier (hp %d -> %d, x %d, %s)" % [hp0, s.hp, bw.x - x0, bw.weight])
	# --- Grappler: yanks a soldier in a clear line toward it
	s = alien_field(b, x0)
	var gp := spawn_alien(b, "grappler", x0 + 300)
	var sx := s.x
	await b.foe_ai.enemy_act(gp)
	await until(func(): return b.settled(), 900)
	await shot("alien3_grappler")
	check(s.x > sx + 100, "a Grappler yanks the soldier toward it (x %d -> %d)" % [sx, s.x])
	# --- Bloater: swells, waddles in, pops on you
	s = alien_field(b, x0)
	var bl := spawn_alien(b, "bloater", x0 + 120)
	hp0 = s.hp
	for i in 3:
		if bl.dead:
			break
		await b.foe_ai.enemy_act(bl)
		await until(func(): return b.settled(), 900)
	check(bl.dead and s.hp < hp0, "a Bloater walks up and pops on the soldier (hp %d -> %d)" % [hp0, s.hp])
	s = alien_field(b, x0)
	var bl2 := spawn_alien(b, "bloater", x0 + 260)
	var jk := spawn_alien(b, "grunt", x0 + 290)
	jk.hp = 99; jk.max_hp = 99
	b.kill(bl2, s)
	await until(func(): return b.settled(), 900)
	check(jk.hp < 99, "killing a Bloater pops it on its neighbours (Jackal hp %d)" % jk.hp)
	# --- Dome Weaver: domes an ally; bullets and blasts stop, melee goes through
	s = alien_field(b, x0)
	var wv := spawn_alien(b, "weaver", x0 + 360)
	var ally := spawn_alien(b, "grunt", x0 + 200)
	ally.hold = true
	ally.hp = 50; ally.max_hp = 50
	await b.foe_ai.enemy_act(wv)
	await until(func(): return b.settled(), 900)
	await shot("alien3_weaver")
	check(ally.dome > 0, "the Weaver domes the ally nearest the squad")
	b.damage(ally, 10, s, {})
	b.damage(ally, 10, s, {"blast": true})
	check(ally.hp == 50, "the dome stops bullets and blasts (hp %d)" % ally.hp)
	b.damage(ally, 10, s, {"melee": true})
	check(ally.hp == 40, "melee goes through the dome (hp %d)" % ally.hp)

func aliens4() -> void:
	## Batch 2 Vharr: Prism Drone, Gravity Warden, Phase Stalker, Overseer and its Thralls.
	Run.new_run()
	Run.level = Run.make_level("jungle", 2)
	var b: Battle = main.start_battle(2, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var types := b.units.filter(func(u): return u.team == "enemy").map(func(u): return u.type)
	check(types.count("overseer") == 1, "level 3 brings one Overseer (%s)" % str(types))
	b.speed = 2.0
	var x0 := 600.0
	flat_strip(b, x0 - 160, 640)
	# --- Prism Drone: bullets bounce off the mirror face, hit from behind
	var s := alien_field(b, x0)
	var pr := spawn_alien(b, "prism", x0 + 240)
	pr.face = -1
	var gy: float = pr.y - pr.h / 2.0
	var tr := b.trace_bullet(x0 + 10, gy, 0.0, 600, 0, s, false)
	check(not tr.hits.any(func(h): return h.u == pr) and tr.pings.size() == 1 and tr.segs.size() == 2, "a bullet at the mirror bounces off it")
	pr.face = 1
	tr = b.trace_bullet(x0 + 10, gy, 0.0, 600, 0, s, false)
	check(tr.hits.any(func(h): return h.u == pr), "from behind the mirror, it gets hit")
	var hp0 := s.hp
	await b.foe_ai.enemy_act(pr)
	await until(func(): return b.settled(), 900)
	await shot("alien4_prism")
	check(pr.face == -1 and s.hp < hp0, "the Prism turns its mirror on the squad and zaps (hp %d -> %d)" % [hp0, s.hp])
	# --- Gravity Warden: well on the bunched soldiers, pull, bends arcs, collapses on death
	s = alien_field(b, x0)
	var s2: Unit = b.squad()[1]
	s2.x = x0 + 110; s2.y = b.T.stand_y(s2.x, 0); s2.air = false
	var wd := spawn_alien(b, "warden", x0 + 420)
	var gap0 := s2.x - s.x
	await b.foe_ai.enemy_act(wd)
	await until(func(): return b.settled(), 900)
	await shot("alien4_warden")
	check(b.wells.size() == 1, "the Warden drops a gravity well")
	check(absf(s2.x - s.x) < gap0 - 20, "the well pulls the soldiers together (%d -> %d apart)" % [gap0, absf(s2.x - s.x)])
	var wl: Dictionary = b.wells[0] if b.wells.size() else {"x": x0, "y": gy}
	var bent := b.phys.sim_arc(wl.x - 180, wl.y - 120, 3.0, -2.0, 0.0, 30)
	var keep: Array = b.wells
	b.wells = []
	var plain := b.phys.sim_arc(wl.x - 180, wl.y - 120, 3.0, -2.0, 0.0, 30)
	b.wells = keep
	var n: int = mini(bent.pts.size(), plain.pts.size()) - 1
	check(plain.pts[n].distance_to(bent.pts[n]) > 4, "thrown things bend toward the well (%.1f px)" % plain.pts[n].distance_to(bent.pts[n]))
	b.kill(wd, s)
	await until(func(): return b.settled(), 600)
	check(b.wells.is_empty(), "killing the Warden collapses its well")
	# --- Phase Stalker: phased it ignores bullets and walks through, solid inside rock it dies
	s = alien_field(b, x0)
	var st := spawn_alien(b, "stalker", x0 + 200)
	b.T.fill_r(x0 + 90, b.T.stand_y(x0, 0) - 70, 24, 70, 1)
	b.T.flush()
	hp0 = s.hp
	await b.foe_ai.enemy_act(st)
	await until(func(): return b.settled(), 900)
	await shot("alien4_stalker")
	check(st.fl.get("phased", false), "the Stalker phases on its first turn")
	check(st.x < x0 + 90 and s.hp < hp0, "it walks through the wall and slashes (x %d, hp %d -> %d)" % [st.x - x0, hp0, s.hp])
	tr = b.trace_bullet(st.x - 60, st.y - 20, 0.0, 120, 0, s, false)
	check(not tr.hits.any(func(h): return h.u == st), "bullets pass through a phased Stalker")
	b.T.fill_r(st.x - 16, st.y - st.h - 4, 32, st.h + 4, 1)
	b.T.flush()
	await b.foe_ai.enemy_act(st)
	await until(func(): return b.settled(), 600)
	check(st.dead, "turning solid inside rock kills it")
	# --- Overseer: two Thralls, shrug off one knock, Skitter bursts out, links break on death
	flat_strip(b, x0 - 160, 640)
	s = alien_field(b, x0)
	var j1 := spawn_alien(b, "grunt", x0 + 200)
	var j2 := spawn_alien(b, "grunt", x0 + 240)
	j1.hold = true; j2.hold = true
	var ov := spawn_alien(b, "overseer", x0 + 360)
	await b.foe_ai.enemy_act(ov)
	await until(func(): return b.settled(), 900)
	await shot("alien4_overseer")
	check(b.is_thrall(j1) and b.is_thrall(j2), "the Overseer turns two Jackals into Thralls")
	check(b.shrug(j1) and not b.shrug(j1), "a Thrall shrugs off the first knock only")
	var sk0 := b.units.filter(func(u): return u.type == "skitter" and not u.dead).size()
	b.kill(j1, s)
	check(b.units.filter(func(u): return u.type == "skitter" and not u.dead).size() == sk0 + 1, "a Skitter bursts out of a dead Thrall")
	b.kill(ov, s)
	check(not b.is_thrall(j2) and j2.has_st("stun"), "killing the Overseer frees and stuns its Thralls")

func aliens5() -> void:
	## Q2 Burrow Queen: the desert and mountain mini-boss encounter.
	Run.new_run()
	check(Run.make_level("desert", 1).encounter == "queen" and Run.make_level("mountain", 2).encounter == "queen", "desert and mountain levels from level 2 hold the Burrow Queen")
	check(Run.make_level("desert", 0).encounter == "" and Run.make_level("jungle", 1).encounter in Data.ENCOUNTERS, "level 1 and other biomes don't")
	Run.level = Run.make_level("desert", 1)
	var b: Battle = main.start_battle(1, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var qs := b.units.filter(func(u): return u.type == "queen")
	check(qs.size() == 1 and qs[0].weight == "buried", "one Burrow Queen waits buried in the level")
	if qs.is_empty():
		return
	var q: Unit = qs[0]
	b.speed = 2.0
	var x0 := 600.0
	flat_strip(b, x0 - 160, 640)
	var s := alien_field(b, x0)
	q.dead = false; q.gone = false
	q.x = x0 + 320; q.y = b.T.stand_y(q.x, 0); q.active = true
	var tr := b.trace_bullet(x0 + 10, q.y - 20, 0.0, 500, 0, s, false)
	check(not tr.hits.any(func(h): return h.u == q), "bullets pass over her while she's underground")
	var hp0 := s.hp
	var g0 = b.T.stand_y(x0 + 160, 0)
	await b.foe_ai.enemy_act(q)
	await until(func(): return b.settled(), 900)
	await shot("alien5_queen_burst")
	check(q.weight == "" and absf(q.x - x0) < 80 and s.hp < hp0, "she tunnels over and bursts out under the soldier (hp %d -> %d)" % [hp0, s.hp])
	check(b.T.stand_y(x0 + 160, 0) != g0, "her tunnel tears up the ground on the way")
	tr = b.trace_bullet(q.x - 200, q.y - q.h * 0.7, 0.0, 300, 0, s, false)
	check(tr.hits.any(func(h): return h.u == q), "surfaced, she can be shot")
	var qh := q.hp
	b.crush(q, 5, s, 0, 0)
	check(qh - q.hp == 15, "rubble on her head does triple damage (%d)" % (qh - q.hp))
	var tot := func(): return b.squad_alive().reduce(func(a, u): return a + u.hp, 0)
	hp0 = tot.call()
	await b.foe_ai.enemy_act(q)
	await until(func(): return b.settled(), 900)
	await shot("alien5_queen_spit")
	check(q.weight == "buried" and tot.call() < hp0, "next turn she bites or spits, then dives (squad hp %d -> %d)" % [hp0, tot.call()])
	var loot0 := b.units.filter(func(u): return u.kind == "loot").size()
	b.kill(q, s)
	check(b.units.filter(func(u): return u.kind == "loot").size() > loot0, "she drops loot when she dies")

func aliens6() -> void:
	## Q1 Hive Ship over the delta and the harbor, its hull plates and drop pods; Q3 Vharr Boar in the finale.
	Run.new_run()
	check(Run.make_level("delta", 1).boss == "hiveship" and Run.make_level("harbor", 2).boss == "hiveship", "the delta and the harbor bring the Hive Ship from level 2")
	check(Run.make_level("delta", 0).boss == "boar" and (["boar"] + Data.BOSS_POOLS.get("desert", [])).has(Run.make_level("desert", 1).boss), "level 1 keeps the BOAR, and other biomes roll it or one of their own bosses, never the ship")
	Run.level = Run.make_level("delta", 1)
	var b: Battle = main.start_battle(1, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var ships := b.units.filter(func(u): return u.type == "hiveship")
	check(ships.size() == 1 and not b.units.any(func(u): return u.type == "boss"), "the arena holds a Hive Ship, not a BOAR")
	check(b.units.filter(func(u): return u.type == "shipplate").size() == 2, "two hull plates hang under it")
	if ships.is_empty():
		return
	check(ships[0].max_hp == Run.level.boss_hp, "it has the level's boss HP (%d)" % ships[0].max_hp)
	b.speed = 2.0
	var x0 := 600.0
	flat_strip(b, x0 - 160, 900)
	var s := alien_field(b, x0)
	var sh := spawn_alien(b, "hiveship", x0 + 260)
	sh.hp = 200; sh.max_hp = 200
	b.vharr_ai.hang_plates(sh)
	sh.active = false
	b.camp_ops.activate_enemies()
	await frames_wait(30)
	check(b.boss_active, "the ship counts as the level boss")
	var gy = b.T.stand_y(sh.x, 0)
	check(gy - sh.y > 180, "it floats high over the ground (%d px)" % int(gy - sh.y))
	var pl: Array = b.units.filter(func(u): return u.type == "shipplate" and not u.dead)
	check(pl.size() == 2 and absf(pl[0].y - sh.y - 16) < 2, "the plates hang just under its belly")
	var hp0 := sh.hp
	b.damage(sh, 10, s, {})
	check(hp0 - sh.hp == 4, "plated, a shot does 40%% (%d)" % (hp0 - sh.hp))
	hp0 = sh.hp
	b.damage(sh, 10, s, {"blast": true})
	check(hp0 - sh.hp == 10, "a blast in the belly does full damage (%d)" % (hp0 - sh.hp))
	# a Jackal under a plate gets the plate on its head
	var p0: Unit = pl[0]
	var j := b.mk_enemy("grunt", p0.x, b.T.stand_y(p0.x, 0))
	j.active = true
	b.units.append(j)
	var jh := j.hp
	hp0 = sh.hp
	var c0 := b.T.chunks.size()
	b.damage(p0, 99, s, {})
	check(p0.dead and b.T.chunks.size() > c0, "a plate shot off its tethers falls")
	await until(func(): return b.settled(), 900)
	await shot("alien6_plate_fall")
	check(j.hp < jh, "and crushes the Jackal under it (hp %d -> %d)" % [jh, j.hp])
	check(sh.hp == hp0 and not sh.dead, "the falling plate doesn't hit the ship")
	b.kill(pl[1], s)
	await until(func(): return b.settled(), 900)
	hp0 = sh.hp
	b.damage(sh, 10, s, {})
	check(hp0 - sh.hp == 13, "with the plates gone the hull takes +30%% (%d)" % (hp0 - sh.hp))
	# its turn: glide, sweep the ray, drop a pod
	for u in b.units:
		if u.team == "enemy" and u != sh:
			u.dead = true; u.gone = true
	s = alien_field(b, x0)
	b.units.append(sh)  # alien_field cleared it; put it back
	sh.dead = false; sh.gone = false; sh.active = true
	var tot := func(): return b.squad_alive().reduce(func(a, u): return a + u.hp, 0)
	var sq0: int = tot.call()
	await b.foe_ai.enemy_act(sh)
	await until(func(): return b.settled(), 1200)
	await shot("alien6_ship_turn")
	check(tot.call() < sq0, "the ray and the pod hurt the squad (hp %d -> %d)" % [sq0, tot.call()])
	check(absf(sh.x - s.x) < 160, "the ship glides over the squad (%d px away)" % int(absf(sh.x - s.x)))
	var pods := b.units.filter(func(u): return u.type == "droppod" and not u.dead)
	check(pods.size() == 1, "a drop pod lands closed")
	if pods.size():
		var n0 := b.units.size()
		var cargo: Array = pods[0].fl.cargo
		await b.foe_ai.enemy_act(pods[0])
		await until(func(): return b.settled(), 1200)
		var out: Array = b.units.slice(n0).map(func(u): return u.type)
		check(pods[0].gone and out.slice(0, cargo.size()) == cargo, "next phase it opens and the Vharr come out (%s)" % str(out))
	b.kill(sh, s)
	await until(func(): return sh.gone, 600)  # X5: it blows apart in slow motion first, then falls as a wreck
	check(b.boss_dead and sh.gone, "killing the ship wins the level")
	# Q3: the finale BOAR
	Run.new_run()
	Run.start_finale()
	var b2: Battle = main.start_battle(3, Run.level)
	await until(func(): return b2.state == "player" and not b2.busy)
	var bos := b2.units.filter(func(u): return u.type == "boss")
	check(bos.size() == 1 and bos[0].fl.get("vharr", false), "the finale BOAR is the Vharr refit")
	if bos.is_empty():
		return
	var bo: Unit = bos[0]
	b2.speed = 2.0
	flat_strip(b2, bo.x - 500, 560)
	var s2 := alien_field(b2, bo.x - 300)
	b2.units.append(bo)
	bo.dead = false; bo.gone = false; bo.active = true; bo.y = b2.T.stand_y(bo.x, 0)
	var sx := s2.x
	await b2.foe_ai.enemy_act(bo)
	await until(func(): return b2.settled(), 1200)
	await shot("alien6_vboar")
	check(bo.dome == 1, "it raises its dome")
	check(s2.x > sx + 60 or s2.dead, "its tongue yanks the soldier in (x %d -> %d)" % [int(sx), int(s2.x)])
	var bh := bo.hp
	var pl0 := bo.plate
	b2.damage(bo, 10, s2, {})
	check(bo.hp == bh and bo.plate == pl0, "the dome stops a shot")
	b2.crush(bo, 6, s2, 0, 0)
	check(bo.cracked and bo.hp < bh, "crushing goes through the dome and cracks it")
	b2.start_player_turn()
	await until(func(): return b2.state == "player" and not b2.busy, 600)
	b2.state = "enemy"
	bo.dome = 0
	await b2.vharr_ai.vboar_tricks(bo)
	check(bo.dome == 0, "the dome needs time to come back")

func aliens7() -> void:
	## E3 Drop Pod Ambush, E4 The Hunt, E5 Thrall Outbreak, E6 Gate Siege.
	Run.new_run()
	var seen := {}
	for i in 60:
		seen[Run.make_level("jungle", 1 + i % 2).encounter] = true
	check(Data.ENCOUNTERS.all(func(k): return seen.has(k)), "levels 2 and 3 roll all six encounters (%s)" % str(seen.keys()))
	check(Run.make_level("jungle", 0).encounter == "", "level 1 has none")
	# --- E3
	var b := await enc_battle("droppods")
	check(not b.ambush.is_empty() and not b.ambush.done, "the ambush waits in a stretch after the mid camp")
	var x0: float = b.ambush.x
	flat_strip(b, x0 - 200, 500)
	var s := alien_field(b, x0)
	await b.foe_ai.pod_ambush()
	await until(func(): return b.settled(), 900)
	await shot("alien7_pods")
	var pods := b.units.filter(func(u): return u.type == "droppod" and not u.dead)
	check(pods.size() == 3, "three pods crash down around the squad (%d)" % pods.size())
	check(b.ambush.done, "only once")
	if pods.size():
		var n0 := b.units.size()
		b.kill(pods[0], s)
		check(b.units.size() == n0, "a pod broken before it opens lets nothing out")
	# --- E4
	b = await enc_battle("hunt")
	var leads := b.units.filter(func(u): return u.fl.get("lead", false))
	check(leads.size() == 1 and leads[0].elite != "" and b.units.filter(func(u): return u.fl.get("hunt", false)).size() == 3, "an elite alien and two escorts hunt the squad")
	if leads.size():
		var ld: Unit = leads[0]
		cam_on(b, ld.x - Battle.W - 200)
		check(ld.active and ld.x > b.cam_x + Battle.W, "it comes after you before it's on screen")
		var sal0 := int(Run.meta.get("salvage", 0))
		b.kill(ld, b.squad()[0])
		check(int(Run.meta.get("salvage", 0)) == sal0 + Data.ELITE_SALVAGE, "bringing it down pays salvage like an elite outpost")
	# --- E5
	b = await enc_battle("outbreak")
	var ovs := b.units.filter(func(u): return u.fl.get("outbreak", false))
	var camp := b.units.filter(func(u): return u.fl.get("camp", false))
	check(ovs.size() == 1 and camp.size() == 5, "an Overseer over a five-Jackal camp")
	if ovs.size():
		var ov: Unit = ovs[0]
		flat_strip(b, ov.x - 500, 700)
		for u in b.units:
			if u.team == "enemy" and not u.fl.get("camp", false) and u != ov:
				u.dead = true; u.gone = true
		for u in b.squad():
			u.x = ov.x - 420; u.y = b.T.stand_y(u.x, 0); u.air = false
		cam_on(b, ov.x - 200)
		await b.foe_ai.enemy_act(ov)
		await until(func(): return b.settled(), 900)
		var thr := func(): return camp.filter(func(u): return u.fl.get("thrall", false)).size()
		check(thr.call() == 1, "it takes one Jackal a turn (%d)" % thr.call())
		await b.foe_ai.enemy_act(ov)
		await until(func(): return b.settled(), 900)
		check(thr.call() == 2, "then another (%d)" % thr.call())
		b.kill(ov, b.squad()[0])
		var alive := camp.filter(func(u): return not u.dead)
		check(alive.size() and alive.all(func(u): return u.fl.get("turned", false)), "kill it and the camp turns on the Vharr")
		var sk := spawn_alien(b, "skitter", alive[0].x + 120)
		check(b.foes_of(alive[0]).has(sk) and b.foes_of(sk).has(alive[0]), "turned Jackals and the Vharr fight each other")
		await shot("alien7_outbreak")
	# --- E6
	b = await enc_battle("gate")
	var gs := b.units.filter(func(u): return u.type == "vgate")
	check(gs.size() == 1, "a Vharr gate stands in the stretch")
	if gs.size():
		var g: Unit = gs[0]
		flat_strip(b, g.x - 400, 600)
		s = alien_field(b, g.x - 300)
		b.units.append(g)
		g.dead = false; g.gone = false; g.active = true; g.y = b.T.stand_y(g.x, 0); g.air = false
		for i in 6:
			await b.foe_ai.enemy_act(g)
			await until(func(): return b.settled(), 600)
		var from := b.units.filter(func(u): return u.fl.get("from") == g and not u.dead)
		check(from.size() == 4, "one alien a turn, four at a time (%d)" % from.size())
		await shot("alien7_gate")
		var gh := g.hp
		b.crush(g, 5, s, 0, 0)
		check(gh - g.hp == 15, "dropping something on it does triple (%d)" % (gh - g.hp))

func aliens8() -> void:
	## H7 Gate Trooper, F2 kill credit (TURNCOAT), F3 defectors.
	Run.new_run()
	Run.level = Run.make_level("jungle", 0)
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var types := b.units.filter(func(u): return u.team == "enemy").map(func(u): return u.type)
	check(types.has("gatetrooper"), "level 1 has a Gate Trooper among the Jackals (%s)" % str(types))
	b.speed = 2.0
	var x0 := 600.0
	flat_strip(b, x0 - 160, 700)
	var s := alien_field(b, x0)
	var gt := spawn_alien(b, "gatetrooper", x0 + 340)
	check(gt.sheet == "en_gatetrooper", "it wears its own Sprite Fusion body, not the rifleman's")
	var hp0 := s.hp
	await b.foe_ai.enemy_act(gt)
	await until(func(): return b.settled(), 900)
	await shot("alien8_trooper")
	check(s.hp < hp0, "it walks in and fires the stolen ray (hp %d -> %d)" % [hp0, s.hp])
	# F2: in a breach, a Jackal you hurt that a Vharr finishes off still pays you
	s = alien_field(b, x0)
	b.breach = true
	var j := spawn_alien(b, "grunt", x0 + 200)
	var sq := spawn_alien(b, "squid", x0 + 420)
	j.last_hit_by = s
	var xp0: int = s.s.xp
	b.damage(j, 99, sq, {})
	check(j.dead and s.s.xp > xp0, "a Vharr kill on a Jackal you set up gives you the XP (%d -> %d)" % [xp0, s.s.xp])
	check(b.feed.size() and b.feed[-1].stamp.contains("TURNCOAT"), "the kill feed calls it a TURNCOAT kill")
	# F3: a hurt Jackal alone next to a soldier gives up
	s = alien_field(b, x0)
	b.breach = true
	var d := spawn_alien(b, "grunt", x0 + 120)
	d.hp = 3
	await b.foe_ai.enemy_act(d)
	check(d.kind == "pow" and d.fl.get("defector", false) and d.team == "neutral", "a cornered Jackal surrenders in a breach")
	var d2 := spawn_alien(b, "grunt", x0 + 140)
	d2.hp = 3
	await b.foe_ai.enemy_act(d2)
	check(d2.kind == "enemy", "only one per level")
	d2.dead = true; d2.gone = true
	b.state = "player"; b.busy = false
	s.x = d.x - 4
	await frames_wait(20)
	check(d.freed and b.pow_queue.size() == 1, "walk over him to bring him in")
	if b.pow_queue.size():
		b.vharr_ai.sign_defector(b.pow_queue.pop_front().pow)
	check(Run.defectors.size() == 1 and Run.defectors[0] == d.pow_name, "walked out, he joins the recruit pool (%s)" % str(Run.defectors))
	Run.soldiers[3].alive = false
	var off: Dictionary = Run.recruit_offers()[0]
	check(off.trait.id == "defector" and off.name == d.pow_name, "and is the first recruit offered")
	var hired := Run.hire(3, off)
	check(hired.bonus.dodge >= 4 and Run.defectors.is_empty(), "hiring him uses up the defector")
	b.breach = false
	var d3 := spawn_alien(b, "grunt", x0 + 160)
	d3.hp = 3
	b.stats.erase("defectors")
	await b.foe_ai.enemy_act(d3)
	check(d3.kind == "enemy", "outside a breach nobody surrenders")

func camp() -> void:
	## Every mission has two camps. Reaching one with the area clear brings the downed back and pays a camp pick.
	for m in Data.MISSIONS:
		check(m.segments.count("camp") == 2 and m.segments[-2] == "camp", "%s has a mid camp and a camp before the boss" % m.name)
	for m in Data.BIOMES.keys().map(func(id): return Run.make_level(id, 0)):
		check(m.segments.count("camp") == 1 and m.segments[2] == "camp", "X8: %s has one mid camp" % m.name)
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	check(b.T.camps.size() == 2, "the level is built with two camps")
	var c: Dictionary = b.T.camps[0]
	cam_on(b, c.fire)
	await frames_wait(20)
	await shot("camp_before")
	var sq: Array = b.squad()
	var down: Unit = sq[1]
	b.kill(down, null)
	sq[2].hp = 5
	var u: Unit = sq[0]
	u.x = c.fire + 20
	u.y = b.T.stand_y(u.x, 0)
	# Jackals still around: no camp yet
	var near: Array = b.units.filter(func(e): return e.team == "enemy" and not e.dead and e.x < c.x1 + 200)
	for e in near:
		e.active = true
	if near.size():
		await b.camp_ops.check_camp(u)
		check(not c.used, "no camp while Jackals are still close")
	for e in near:
		e.dead = true
		e.gone = true
	var before: Array = u.s.deck.map(func(cd): return Data.tier_of(cd))
	b.autopick = 1
	await b.camp_ops.check_camp(u)
	await frames_wait(30)
	await shot("camp_made")
	check(c.used, "the camp is made once the area is clear")
	check(not down.dead and down.hp == int(ceil(down.max_hp / 2.0)), "a downed soldier rejoins at camp at half HP")
	check(sq[2].hp > 5, "everyone patches up a little at camp")
	var after: Array = u.s.deck.map(func(cd): return Data.tier_of(cd))
	check(after != before, "FIELD UPGRADE raises a card's tier")
	await b.camp_ops.check_camp(u)
	check(int(b.stats.get("camps", 0)) == 1, "a camp only pays out once")
	var c2: Dictionary = b.T.camps[1]
	cam_on(b, c2.fire)
	await frames_wait(20)
	await shot("camp_preboss")

func jumppack() -> void:
	## A Jump Pack always flies the whole arc it previews, even when it pauses at the top for a shot.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	var s: Unit = b.squad()[0]
	var x := 900.0
	while not flat_open(b, x, 260) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o != s and (o.team == "enemy" or o.kind != "soldier") and absf(o.x - x - 130) < 500:
			o.gone = true
	for o in b.squad():
		if o != s:
			ground_unit(b, o, x - 200, 0)
	cam_on(b, x + 130)
	b.sel = s
	var lands := []
	for hang in [false, true]:
		ground_unit(b, s, x, 0)
		await until(func(): return b.settled(), 300)
		s.move_left = 0  # a jump doesn't spend movement, so running out mustn't cut it short
		s.hand = s.hand.filter(func(h): return not Data.is_attack(Data.card(h)))
		if hang:
			force_card(s, "rifle")
		s.energy = 6
		var ji := force_card(s, "jumppack")
		var tgt := Vector2(s.x + 220, s.y - 40)
		var v := b.jump_vel(s, tgt, Data.card(s.hand[ji]).get("jpow", 1.0))
		var sim := b.sim_body(s, v.vx, v.vy)  # what the aim preview draws
		await b.resolve(func(): await b._act_jump(s, ji, tgt))
		if hang:
			check(s.hang, "with a gun in hand the jump pauses at the top for a shot")
			b.world_click(Vector2(s.x, s.y + 160))
			await until(func(): return not s.air, 300)
		await until(func(): return b.settled(), 300)
		lands.append(s.x)
		check(absf(s.x - sim.x) < 14, "%s: lands where the preview ends (%.0f vs preview %.0f, took off at %.0f)" % ["paused at the top" if hang else "straight jump", s.x, sim.x, x])
	check(absf(lands[0] - lands[1]) < 6, "pausing for a shot doesn't shorten the jump (%.0f vs %.0f)" % lands)

func stranded() -> void:
	## Stranded turns: Hop at zero movement (B1), leg-up (B2), undo a quiet walk (A2), Rummage (C1),
	## banked energy (C3), kill momentum (D1) and Pad Bounce at zero movement (D2).
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	var s: Unit = b.squad()[0]
	var mate: Unit = b.squad()[1]
	var x := 900.0
	while not flat_open(b, x, 320) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o != s and (o.team == "enemy" or o.kind != "soldier") and absf(o.x - x - 130) < 600:
			o.gone = true
	for o in b.squad():
		if o != s:
			ground_unit(b, o, x - 200, 0)
	cam_on(b, x + 130)
	ground_unit(b, s, x, 0)
	b.sel = s
	await until(func(): return b.settled(), 300)

	# B1: Hop is playable and flies with no movement left
	s.move_left = 0
	s.energy = 3
	var hi := force_card(s, "hop")
	check(not b.out_of_move(s, Data.card(s.hand[hi])), "B1: Hop isn't crossed out at zero movement")
	var y0: float = s.y
	b.sel = s
	b.card_idx = hi
	b.commit_aim(Vector2(s.x + 40, s.y - 60))
	await until(func(): return not b.busy, 600)
	check(s.energy == 2 and (s.x > x + 10 or s.y < y0 - 4), "B1: the Hop went off with no movement (energy %d, moved %.0f,%.0f)" % [s.energy, s.x - x, s.y - y0])

	# B2: a Hop beside a squadmate launches harder than a lone Hop, still under a Jump Pack
	ground_unit(b, s, x, 0)
	ground_unit(b, mate, x - 200, 0)
	var hop: Dictionary = Data.card("hop")
	var alone := b.jump_pow(s, hop)
	ground_unit(b, mate, x - 14, 0)
	check(b.legup_buddy(s, hop) == mate, "B2: the squadmate beside you gives a leg-up")
	var boosted := b.jump_pow(s, hop)
	check(boosted > alone * 1.2 and boosted < Data.card("jumppack").jpow, "B2: leg-up Hop %.2f vs lone %.2f, still under Jump Pack %.2f" % [boosted, alone, Data.card("jumppack").jpow])
	check(b.legup_buddy(s, Data.card("jumppack")) == null, "B2: only Hop gets the leg-up")
	ground_unit(b, mate, x - 200, 0)
	await until(func(): return b.settled(), 300)

	# A2: a quiet walk can be undone, with the movement back
	ground_unit(b, s, x, 0)
	s.move_left = 150
	b.sel = s
	b.do_move(s, x + 80)
	await until(func(): return not b.busy, 600)
	check(s.x > x + 40 and s.move_left < 150, "A2: walked (%.0f px, %.0f move left)" % [s.x - x, s.move_left])
	check(b.can_undo(), "A2: the quiet walk can be undone")
	await shot("stranded_walked")
	b.undo_last_walk()
	check(absf(s.x - x) < 1 and absf(s.move_left - 150) < 0.5, "A2: undo puts the soldier back with full movement (x %.0f, move %.0f)" % [s.x - x, s.move_left])
	check(not b.can_undo(), "A2: one undo per walk")
	b.do_move(s, x + 60)
	await until(func(): return not b.busy, 600)
	var si := force_card(s, "dash")
	b.select_card(si)
	await until(func(): return not b.busy, 600)
	check(not b.can_undo(), "A2: playing a card after the walk locks it in")

	# C1: Rummage swaps one card for a fresh draw, 1 energy, once a turn
	s.energy = 3
	s.fl.erase("rummaged")
	s.hand = s.hand.filter(func(h): return h.get("temp", false))
	s.hand.append(Run.new_card("rifle"))
	s.draw.append(Run.new_card("sprint"))
	var n0 := s.hand.size()
	b.toggle_rummage()
	check(b.rummage_armed, "C1: SWAP arms the swap")
	b.hud.refresh()
	await shot("stranded_swap")
	var ri := -1
	for i in s.hand.size():
		if s.hand[i].key == "rifle":
			ri = i
	b.select_card(ri)
	check(s.energy == 2 and s.hand.size() == n0 and s.hand.any(func(h): return h.key == "sprint") and not s.hand.any(func(h): return h.key == "rifle"), "C1: the Rifle went back and a Sprint came in for 1 energy")
	check(s.disc.any(func(h): return h.key == "rifle"), "C1: the swapped card is in the discard pile")
	check(not b.can_rummage(s), "C1: only once a turn")
	b.toggle_rummage()
	check(not b.rummage_armed, "C1: a second swap is refused")
	var hop_i := force_card(s, "hop")
	b.rummage_armed = true
	b.select_card(hop_i)
	check(s.hand.any(func(h): return h.key == "hop"), "C1: Hop can't be swapped out")

	# D1: a kill on your turn gives +40 movement
	var e: Unit = null
	for o in b.units:
		if o.team == "enemy" and not o.dead and o.gone:
			e = o
			break
	if e != null:
		e.gone = false
		var mv0: float = s.move_left
		b.kill(e, s)
		check(absf(s.move_left - mv0 - Battle.KILL_MOVE) < 0.5, "D1: a kill gives +%d movement (%.0f -> %.0f)" % [Battle.KILL_MOVE, mv0, s.move_left])
		await until(func(): return b.settled(), 300)
	else:
		check(false, "D1: no enemy to kill")

	# D2: standing on a Jump Pad gives a free Pad Bounce that works at zero movement
	ground_unit(b, s, x + 100, 0)
	var gy: float = s.y
	for cx in range(int((s.x - 14) / Battle.CELL), int((s.x + 14) / Battle.CELL) + 1):
		b.T.set_cell(cx, int(gy / Battle.CELL), Terrain.RUBBER)
	s.move_left = 0
	s.fl.erase("padbounced")
	b.refresh_mounts()
	var pi := -1
	for i in s.hand.size():
		if s.hand[i].key == "padbounce":
			pi = i
	check(pi >= 0, "D2: on a Jump Pad the soldier gets a Pad Bounce")
	if pi >= 0:
		var e0 := s.energy
		b.card_idx = pi
		b.commit_aim(Vector2(s.x + 120, s.y - 80))
		await until(func(): return not b.busy, 600)
		check(s.energy >= e0 and absf(s.x - (x + 100)) > 30, "D2: bounced %.0f px for free with no movement (energy %d -> %d)" % [s.x - x - 100, e0, s.energy])
		ground_unit(b, s, x + 100, 0)
		b.refresh_mounts()
		check(not s.hand.any(func(h): return h.key == "padbounce"), "D2: once a turn")

	# C3: one unspent energy carries into next turn
	for o in b.squad_alive():
		o.energy = 0
	s.energy = 2
	b.end_turn(true)
	await until(func(): return b.state == "player" and not b.busy, 6000)
	if not s.dead and not mate.dead:
		check(s.energy - mate.energy == 1, "C3: one banked energy (%d vs %d)" % [s.energy, mate.energy])
	await shot("stranded_next")

func drill() -> void:
	## The Drill card: in every starting deck, bores through dirt, stone and steel, spends movement,
	## stops early on a click, goes down too, and refuses with no movement left.
	Run.new_run()
	check(Run.soldiers.all(func(x): return x.deck.any(func(c): return c.key == "drill")), "every soldier starts with a Drill in the deck")
	check(Data.card("drill").cost == 0, "the Drill costs 0 energy")
	check(not Data.offer_keys().has("drill"), "the Drill isn't offered in level-ups or the shop")
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var s: Unit = b.squad()[0]
	var x := 900.0
	while not flat_open(b, x, 260) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o != s and (o.team == "enemy" or o.kind != "soldier") and absf(o.x - x - 130) < 400:
			o.gone = true
	for o in b.squad():
		if o != s:
			ground_unit(b, o, x - 200, 0)
	cam_on(b, x + 130)
	ground_unit(b, s, x, 0)
	var gy: float = s.y
	# a dirt bank, a stone wall and a steel plate, all taller than a hop clears
	b.T.fill_r(x + 30, gy - 70, 40, 72, 1)
	b.T.fill_r(x + 70, gy - 70, 30, 72, 4)
	b.T.fill_r(x + 100, gy - 70, 12, 72, 2)
	await frames_wait(10)
	check(b.phys.sim_walk(s, x + 200, 200).used < 30, "the wall blocks walking")
	s.move_left = 220; s.energy = 3
	var di := force_card(s, "drill")
	b.select_unit(s)
	b.select_card(di)
	b.mouse = Vector2(x + 200, gy - 17)
	await frames_wait(6)
	await shot("drill_aim")
	var e0 := s.energy
	b.commit_aim(b.mouse)
	await frames_wait(40)
	await shot("drill_boring")
	await until(func(): return not b.busy, 1200)
	await frames_wait(6)
	await shot("drill_through")
	check(s.x > x + 120, "the Drill bores through dirt, stone and steel (x %d, wall ends %d)" % [s.x, x + 112])
	check(absf(s.y - gy) < 6, "a level drill keeps the soldier at ground height (y %d vs %d)" % [s.y, gy])
	check(s.energy == e0, "drilling spent no energy (%d -> %d)" % [e0, s.energy])
	check(absf(s.move_left - (220 - (s.x - x))) < 4, "drilling spends movement by the distance (%d left of 220 after %dpx)" % [s.move_left, s.x - x])
	check(s.x < x + 206, "the drill stops at the cursor (x %d, cursor %d)" % [s.x, x + 200])
	check(not s.hand.any(func(c): return c.key == "drill") and s.disc.any(func(c): return c.key == "drill"), "the Drill is spent to the discard until it's drawn again")
	check(s.hp == s.max_hp, "the soldier came out of the wall unhurt (%d/%d)" % [s.hp, s.max_hp])
	# manual stop
	ground_unit(b, s, x - 60, 0)
	b.T.fill_r(x - 40, gy - 70, 200, 72, 4)
	s.move_left = 200
	var sx := s.x
	await play_drill(b, s, Vector2(s.x + 300, s.y - 17), 40.0)
	check(s.x - sx > 10 and s.x - sx < 120, "clicking stops the drill early (went %dpx of 200)" % int(s.x - sx))
	check(s.move_left > 70, "stopping early keeps the unused movement (%d left)" % s.move_left)
	# straight down
	ground_unit(b, s, x + 300, 0)
	cam_on(b, x + 300)
	var y1 := s.y
	s.move_left = 60
	await play_drill(b, s, Vector2(s.x, s.y + 200))
	await shot("drill_down")
	check(s.y > y1 + 30, "the Drill goes straight down too (y %d -> %d)" % [y1, s.y])
	# no movement, no drill
	s.move_left = 0
	b.state = "player"; b.busy = false
	var di2 := force_card(s, "drill")
	b.select_card(di2)
	b.commit_aim(Vector2(s.x + 100, s.y - 17))
	await frames_wait(4)
	check(not b.busy and s.hand.any(func(c): return c.key == "drill"), "with no movement left the Drill won't start and stays in hand")
	# the mission 2 ridge cliff: bore into it at boot height instead of hopping it
	b = main.start_battle(1)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 0.5
	var cl = null
	for L in b.T.ladders:
		if cl == null and L.offx > L.x and L.bot - L.top > 30:
			cl = L
	var dr: Unit = b.squad()[1]
	ground_unit(b, dr, cl.x - 24, cl.bot - 30)
	for o in b.units:
		if (o.kind == "crate" or o.team == "enemy") and absf(o.x - cl.offx) < 300:
			o.gone = true
	cam_on(b, dr.x + 200)
	dr.move_left = 160
	b.state = "player"; b.busy = false
	b.select_unit(dr)
	b.select_card(force_card(dr, "drill"))
	b.mouse = Vector2(dr.x + 150, dr.y - 17)
	await frames_wait(6)
	await shot("drill_cliff_aim")
	var cx0 := dr.x
	b.commit_aim(b.mouse)
	await until(func(): return dr.x > cx0 + 60, 1200)
	await shot("drill_cliff_boring")
	await until(func(): return not b.busy, 2400)
	await frames_wait(20)
	await shot("drill_cliff_after")
	check(dr.x > cx0 + 100, "a soldier drills into the ridge cliff (x %d -> %d)" % [cx0, dr.x])

func owcine() -> void:
	## Overwatch slow-mo: the clock slows, the camera frames shooter and target, the reticle locks,
	## the shot lands in slow motion and everything eases back to normal.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.autopick = 0
	b.wind = 0
	for o in b.units:
		if o.team == "enemy":
			o.gone = true; o.dead = true
	var s: Unit = b.squad()[0]
	for o in b.squad():
		if o != s:
			ground_unit(b, o, 120 + b.squad().find(o) * 30)
	ground_unit(b, s, 260)
	cam_on(b, 420)
	await until(func(): return b.settled(), 300)
	var e := b.mk_enemy("grunt", 560, b.T.stand_y(560, 0)); e.active = true
	b.units.append(e)
	await frames_wait(150)  # let the mission banner clear
	s.overwatch = 2
	b.state = "enemy"
	b.owcam.force = true
	var done := [false]
	var run_it := func():
		await b.foe_ai.overwatch_check(e)
		done[0] = true
	run_it.call()
	if OS.get_cmdline_user_args().has("--frames"):
		# a frame strip for a GIF of the whole moment (run with --fixed-fps 30 so the easing keeps time)
		var fi := [0]
		var grab := func():
			while not done[0] or b.owcam.amt > 0.0:
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.save_png(out_dir.path_join("owf_%03d.png" % fi[0]))
				fi[0] += 1
				await get_tree().process_frame
		grab.call()
	await until(func(): return b.owcam.on, 60)
	check(b.owcam.on and b.owcam.slow_to < 0.5, "overwatch starts the slow-mo")
	await until(func(): return b.owcam.lock > 0.55, 200)
	await shot("owcine_1_lineup")
	await until(func(): return b.owcam.lock >= 1.0, 200)
	await frames_wait(2)
	check(b.owcam.zoom > 1.05 and b.owcam.slow < 0.6, "camera is in and the clock is slow at lock (zoom %.2f slow %.2f)" % [b.owcam.zoom, b.owcam.slow])
	await shot("owcine_2_locked")
	await until(func(): return b.owcam.fired, 200)
	await frames_wait(3)
	await shot("owcine_3_shot")
	await until(func(): return done[0], 1200)
	check(done[0], "the overwatch shots finish")
	await until(func(): return b.owcam.amt == 0.0 and b.owcam.slow == 1.0 and b.owcam.zoom == 1.0, 400)
	check(b.owcam.amt == 0.0 and b.owcam.slow == 1.0 and b.owcam.zoom == 1.0 and Sfx.pitch_mul == 1.0, "and it eases all the way back (amt %.3f slow %.3f zoom %.3f)" % [b.owcam.amt, b.owcam.slow, b.owcam.zoom])
	check(s.overwatch < 2, "the soldier spent overwatch shots (%d left)" % s.overwatch)
	var ow_feed: Array = b.feed.filter(func(f): return f.killer == s.def.name.to_upper())
	check(ow_feed.is_empty() or ow_feed.all(func(f): return f.how == "OVERWATCH"), "the kill feed names the shot OVERWATCH, not BLAST (%s)" % str(ow_feed.map(func(f): return f.how)))
	await shot("owcine_4_after")
	# with the setting off it is the old quick beat
	SettingsScript.set_value("slowmo", false)
	var e2 := b.mk_enemy("grunt", 540, b.T.stand_y(540, 0)); e2.active = true
	b.units.append(e2)
	s.overwatch = 1
	await b.foe_ai.overwatch_check(e2)
	check(not b.owcam.on and b.owcam.amt == 0.0, "OVERWATCH SLOW-MO off skips it")
	SettingsScript.set_value("slowmo", true)

func soldat2() -> void:
	## The second round of Soldat borrowings: overkill pops, the kill feed, fuse choice,
	## the Cluster and Grenade Kit bonuses, thin air.
	Run.new_run()
	var lvl := {"name": "SOLDAT YARD II", "theme": "dusk", "segments": ["start", "ridge", "towers", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 2}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	b.wind = 0
	for o in b.units:
		if o.team == "neutral" and o.kind != "pad" or o.team == "enemy":
			o.gone = true; o.dead = true
	var sq: Array = b.squad()
	var s: Unit = sq[0]
	ground_unit(b, s, 300)
	cam_on(b, 300)
	# --- R2 overkill pops and U1 kill feed
	var e := b.mk_enemy("grunt", 420, b.T.stand_y(420, 0)); e.active = true
	b.units.append(e)
	b.damage(e, 99, s)
	check(e.dead and e.gone and not e.is_body(), "a big overkill pops the Jackal: no body left")
	check(b.feed.size() > 0 and b.feed[-1].stamp.contains("OVERKILL"), "the kill feed stamps it OVERKILL (%s)" % (b.feed[-1].stamp if b.feed.size() else "empty"))
	check(b.feed[-1].killer == s.def.name.to_upper() and b.feed[-1].victim == "JACKAL GRUNT".to_upper() or b.feed[-1].victim == Data.ETYPES.grunt.name.to_upper(), "the feed names killer and victim (%s / %s)" % [b.feed[-1].killer, b.feed[-1].victim])
	check(b.parts.any(func(p): return p.get("helmet", false)), "the helmet pops off")
	await frames_wait(20)
	await shot("soldat2_overkill")
	var e2 := b.mk_enemy("grunt", 460, b.T.stand_y(460, 0)); e2.active = true
	b.units.append(e2)
	b.damage(e2, e2.hp, s)
	check(e2.is_body(), "an exact kill still leaves a body")
	var e3 := b.mk_enemy("grunt", 500, b.T.stand_y(500, 0)); e3.active = true; e3.hp = 2
	b.units.append(e3)
	b.collision_dmg(e3, 5, "FALL")
	check(e3.dead and b.feed[-1].how == "FALL", "a fall kill shows FALL in the feed (%s)" % b.feed[-1].how)
	await shot("soldat2_feed")
	# --- K1 fuse choice
	b.sel = s
	s.energy = 5
	var fi := force_card(s, "frag")
	b.select_card(fi)
	check(b.armed_fuse() == 150, "a frag starts on its own 2.5s fuse (%s)" % str(b.armed_fuse()))
	b.dial_fuse(1)
	check(b.armed_fuse() == 180, "the wheel adds half a second (%s)" % str(b.armed_fuse()))
	for i in 10:
		b.dial_fuse(-1)
	check(b.armed_fuse() == 60, "the fuse bottoms out at 1s (%s)" % str(b.armed_fuse()))
	for i in 10:
		b.dial_fuse(1)
	check(b.armed_fuse() == 240, "and tops out at 4s (%s)" % str(b.armed_fuse()))
	b.dial_fuse(-1); b.dial_fuse(-1)
	var aimp := Vector2(s.x + 160, s.y - 120)
	b.mouse = aimp
	await frames_wait(4)
	await shot("soldat2_fuse")
	var v := b.aim_vel(s, aimp)
	var gs := b.phys.sim_grenade(v.hx, v.hy, v.vx, v.vy, 1.0, 180)
	var pr: Dictionary = b.phys.mk_proj({"kind": "frag", "x": v.hx, "y": v.hy, "vx": v.vx, "vy": v.vy, "wind": 1.0, "bounce": true, "fuse": 99999, "owner": s})
	for i in 180:
		b.phys.update_proj(pr)
	check(Vector2(pr.x, pr.y).distance_to(Vector2(gs.x, gs.y)) < 3, "the fuse preview ends where the grenade really is when it blows (%d,%d vs %d,%d)" % [pr.x, pr.y, gs.x, gs.y])
	var ci := b.card_idx
	b.projs.clear()
	await b._act_arc(s, ci, Data.card(s.hand[ci]), aimp, false)
	check(b.projs.size() > 0 and b.projs[0].fuse <= 180 and b.projs[0].fuse > 160, "the thrown frag takes the dialed 3s fuse (%s)" % (str(b.projs[0].fuse) if b.projs.size() else "none"))
	await until(func(): return b.settled(), 600)
	b.fuse_pick = 0
	# --- P2 Cluster and K2 Grenade Kit bonuses
	s.energy = 5
	s.st["cluster"] = 2
	var fj := force_card(s, "frag")
	var cc := Data.card(s.hand[fj])
	b.projs.clear()
	await b._act_arc(s, fj, cc, aimp, false)
	check(b.projs.size() == 1 and b.projs[0].cluster >= 3 and s.st.get("cluster", 0) == 1, "Cluster splits the next grenade and counts down (%s, left %d)" % [str(b.projs[0].cluster) if b.projs.size() else "none", s.st.get("cluster", 0)])
	await until(func(): return b.settled(), 600)
	var pad: Unit = b.pads[0]
	pad.loot.seq = ["nadekit"]; pad.loot.i = 0; pad.loot.ready = true
	var h0 := s.hand.filter(func(c): return c.key == "frag" and c.get("temp", false)).size()
	b.grant_bonus(pad, s)
	var h1 := s.hand.filter(func(c): return c.key == "frag" and c.get("temp", false)).size()
	check(h1 == h0 + 2, "a Grenade Kit puts two Frag Grenades in hand (%d -> %d)" % [h0, h1])
	var j := b.mk_enemy("grunt", s.x + 220, b.T.stand_y(s.x + 220, 0)); j.active = true
	b.units.append(j)
	pad.loot.ready = true
	b.grant_bonus(pad, j)
	check(j.st.has("nades"), "a Jackal that grabs a Grenade Kit holds a grenade")
	b.projs.clear()
	var threw: bool = await b.foe_ai.jackal_nade(j)
	check(threw and b.projs.any(func(p): return p.kind == "egren") and not j.st.has("nades"), "and lobs it at the nearest soldier on its next move")
	await until(func(): return b.settled(), 600)
	check(Data.BONUSES.has("cluster") and Data.BONUSES.has("nadekit"), "Cluster and Grenade Kit are in the pad rotation")
	# --- T3 thin air
	ground_unit(b, s, 300)
	b.grav = Battle.GRAV
	var low := b.sim_body(s, 3.0, -5.0)
	b.grav = Battle.GRAV * Data.BIOMES.mountain.rules.grav
	var high := b.sim_body(s, 3.0, -5.0)
	check(high.x > low.x + 20, "thin air: the same jump carries further on the mountain (%d vs %d)" % [high.x - s.x, low.x - s.x])
	var a1 := b.phys.sim_arc(s.x, s.y - 30, 4.0, -4.0, 0, 300)
	b.grav = Battle.GRAV
	var a0 := b.phys.sim_arc(s.x, s.y - 30, 4.0, -4.0, 0, 300)
	check(a1.x > a0.x, "and so does a throw (%d vs %d)" % [a1.x - s.x, a0.x - s.x])
	await soldat2_moves(b, s)

func soldat3() -> void:
	## Soldat round 2, guns: sidearms, dropped Jackal guns, weapon weight, mounted M2s.
	Run.new_run()
	var lvl := {"name": "SOLDAT YARD III", "theme": "dusk", "segments": ["start", "m2nest", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 0}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	b.wind = 0
	var sq: Array = b.squad()
	var s: Unit = sq[0]
	# --- B1 sidearms
	check(sq.all(func(u): return u.hand.any(func(c): return c.key == "sa_pistol" and c.get("temp", false))), "every soldier starts the turn with a Holdout Pistol sidearm")
	check(Data.card({"key": "sa_pistol", "tier": 0}).cost == 0, "the holdout pistol is free")
	s.gb["sa"] = 1
	b.give_sidearm(s)
	check(s.hand.any(func(c): return c.key == "sa_knife") and not s.hand.any(func(c): return c.key == "sa_pistol"), "a Combat Knife kit swaps the sidearm")
	s.gb["sa"] = 3
	b.give_sidearm(s)
	var li := -1
	for i in s.hand.size():
		if s.hand[i].key == "sa_law":
			li = i
	check(li >= 0, "a LAW Tube makes the sidearm a LAW")
	b.spend_card(s, li)
	b.give_sidearm(s)
	check(s.s.get("law_spent", false) and s.hand.any(func(c): return c.key == "sa_pistol"), "once the LAW is fired it's back to the pistol")
	s.s.erase("law_spent")
	b.give_sidearm(s)
	check(s.hand.any(func(c): return c.key == "sa_law"), "and a camp reloads it")
	s.gb.erase("sa")
	b.give_sidearm(s)
	# --- B5 weapon weight
	var m0 := b.full_move(s)
	s.gb["light"] = 15
	check(b.full_move(s) == m0 + 15, "a light weapon adds movement (%d -> %d)" % [m0, b.full_move(s)])
	s.gb.erase("light")
	s.gb["heavy"] = 15
	s.gb["jet"] = 90
	check(b.full_move(s) == m0 - 15 and b.jet_fuel(s) == 60, "a heavy one costs movement and jet fuel (%d, fuel %d)" % [b.full_move(s), b.jet_fuel(s)])
	s.gb.erase("heavy"); s.gb.erase("jet")
	check(Data.stat_lines({"heavy": 15})[0].begins_with("HEAVY"), "gear cards say LIGHT or HEAVY")
	# --- B6 mounted M2
	var guns: Array = b.units.filter(func(o): return o.kind == "m2")
	check(guns.size() == 2, "the M2 nest has two mounted guns (%d)" % guns.size())
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var g1: Unit = guns[0]
	cam_on(b, g1.x)
	ground_unit(b, s, g1.x - 20)
	b.refresh_mounts()
	var mi := -1
	for i in s.hand.size():
		if s.hand[i].key == "mounted":
			mi = i
	check(mi >= 0, "standing at the M2 gives the free Mounted M2 card")
	await frames_wait(6)
	await shot("soldat3_m2")
	var tgt := b.mk_enemy("grunt", g1.x + 160, b.T.stand_y(g1.x + 160, 0)); tgt.active = true; tgt.hp = 40; tgt.max_hp = 40
	b.units.append(tgt)
	var hp0 := tgt.hp
	var x0 := s.x
	b.sel = s
	b.aim_hold = true
	await b.resolve(func(): await b._act_aim(s, mi, Data.card(s.hand[mi]), Vector2(tgt.x, tgt.y - 20), false))
	b.aim_hold = false
	check(tgt.hp < hp0, "the M2 shreds the Jackal (%d -> %d)" % [hp0, tgt.hp])
	check(absf(s.x - x0) < 1, "and has no kick")
	check(not s.hand.any(func(c): return c.key == "mounted"), "once a turn")
	ground_unit(b, s, g1.x - 120)
	b.round_n += 1
	b.refresh_mounts()
	check(not s.hand.any(func(c): return c.key == "mounted"), "walking away leaves the gun behind")
	var g2: Unit = guns[1]
	var jk := b.mk_enemy("grunt", g2.x + 14, b.T.stand_y(g2.x + 14, 0)); jk.active = true
	b.units.append(jk)
	ground_unit(b, s, g2.x - 200)
	cam_on(b, g2.x - 100)
	b.state = "enemy"
	await b.foe_ai.enemy_act(jk)
	b.state = "player"
	await until(func(): return b.settled(), 300)
	check(g2.loot.en == b.round_n, "a Jackal at the other M2 fires it")
	b.damage(g2, 99, s)
	await until(func(): return b.settled(), 300)
	check(g2.gone, "an M2 can be blown up")
	# --- B4 dropped guns
	var mg := b.mk_enemy("mg", s.x + 80, b.T.stand_y(s.x + 80, 0)); mg.active = true
	b.units.append(mg)
	b.damage(mg, mg.hp, s)
	await until(func(): return b.settled(), 300)
	var drop = null
	for o in b.units:
		if o.kind == "loot" and not o.gone and o.loot.type == "gun":
			drop = o
	check(drop != null and drop.loot.card == "hmg", "a dead MG nest drops its Heavy MG")
	await frames_wait(4)
	await shot("soldat3_drop")
	var n0: int = s.hand.filter(func(c): return c.key == "hmg").size()
	if drop != null:
		b.collect(s, drop)
	check(s.hand.filter(func(c): return c.key == "hmg" and c.get("temp", false)).size() == n0 + 1, "walking over it gives one Heavy MG shot")
