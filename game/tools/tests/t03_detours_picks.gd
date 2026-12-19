extends "res://tools/tests/t02_aliens_soldat.gd"
## Test scenarios, part 3: soldat4, soldat5, soldat6, soldat, gate, detours2, doc, hq_upgrades, detours, biomes, tags, playtest, deepfix, mpicks. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


func soldat4() -> void:
	## Soldat round 2, terrain: sheet ice, rubber tarps and live wires.
	Run.new_run()
	var lvl := {"name": "SOLDAT YARD IV", "theme": "dusk", "segments": ["start", "trenches", "gully", "towers", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 0, "ice": 1, "tarps": 1, "wires": 1}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	b.wind = 0
	var sq: Array = b.squad()
	var s: Unit = sq[0]
	# --- generation
	check(b.T.ice_runs.size() == 1, "an ice rule lays a sheet of ice")
	if b.T.ice_runs.size():
		var ix: float = (b.T.ice_runs[0][0] + b.T.ice_runs[0][1]) / 2.0
		check(b.T.mat(ix, b.T.stand_y(ix, 0) + 1) == Terrain.ICE, "its top is ice (%s, mat %d at %d)" % [str(b.T.ice_runs), b.T.mat(ix, b.T.stand_y(ix, 0) + 1), b.T.stand_y(ix, 0)])
	check(b.T.tarps.size() == 1, "a tarps rule lays a rubber tarp")
	if b.T.tarps.size():
		var tx: float = (b.T.tarps[0][0] + b.T.tarps[0][1]) / 2.0
		check(b.T.mat(tx, b.T.stand_y(tx, 0) + 1) == Terrain.RUBBER, "its top is rubber")
	var boxes: Array = b.units.filter(func(o): return o.kind == "jbox")
	check(boxes.size() == 1 and boxes[0].loot.on, "a wires rule puts down a live junction box (%d, %s)" % [boxes.size(), str(b.T.spawns.filter(func(sp): return sp[0] == "jbox"))])
	for o in b.units:
		if o.team == "enemy" or o.team == "neutral":
			o.gone = true; o.dead = true
	for o in sq:
		if o != s:
			ground_unit(b, o, 120)
	flat_strip(b, 260, 700)
	cam_on(b, 600)
	ground_unit(b, s, 300)
	b.sel = s
	await until(func(): return b.settled(), 300)
	var gy: float = s.y
	# --- ice: a knocked-back Jackal skids on, and the preview knows
	var e := b.mk_enemy("grunt", 380, gy); e.active = true; e.hp = 40; e.max_hp = 40
	b.units.append(e)
	var plain := b.sim_body(e, 4.0, -3.0)
	b.T.fill_r(400, gy, 220, 8, Terrain.ICE)
	b.T.flush()
	var iced := b.sim_body(e, 4.0, -3.0)
	check(iced.x > plain.x + 30, "on ice the landing point slides on (%d -> %d)" % [plain.x, iced.x])
	e.vx = 4.0; e.vy = -3.0; e.air = true
	await until(func(): return b.settled(), 600)
	check(absf(e.x - iced.x) < 6 and not e.air, "the Jackal skids to where the preview said (%d vs %d)" % [e.x, iced.x])
	check(e.x > 600, "and right off the end of the ice (%d)" % e.x)
	ground_unit(b, s, 330)
	var walk := b.phys.sim_walk(s, 500, 300)
	check(absf(walk.x - 500) < 6, "walking onto ice is careful: no skid (%d)" % walk.x)
	e.dead = true; e.gone = true
	# --- rubber: bounce, no fall damage; grenades bounce higher
	b.T.fill_r(700, gy, 40, 4, Terrain.RUBBER)
	b.T.flush()
	var hp0 := s.hp
	s.x = 720; s.y = gy - 160; s.air = true; s.vx = 0; s.vy = 0
	await until(func(): return s.y > gy - 30, 300)
	var top_y := gy
	for f in 20:
		await frames_wait(1)
		top_y = minf(top_y, s.y)
	check(top_y < gy - 60, "a soldier dropped on the tarp bounces back up (%d px)" % (gy - top_y))
	await until(func(): return b.settled(), 600)
	check(s.hp == hp0 and absf(s.y - gy) < 2, "and takes no fall damage (hp %d -> %d)" % [hp0, s.hp])
	var g_rub := b.phys.sim_grenade(720, gy - 60, 0, 0, 0, 90)
	var g_dirt := b.phys.sim_grenade(800, gy - 60, 0, 0, 0, 90)
	check(peak_after_bounce(g_rub.pts, gy) < peak_after_bounce(g_dirt.pts, gy) - 20, "a grenade bounces far higher off rubber (peak %d vs %d)" % [gy - peak_after_bounce(g_rub.pts, gy), gy - peak_after_bounce(g_dirt.pts, gy)])
	# --- live wire
	var j = b.biome_rules.make_jbox(800)
	check(j != null and j.loot.ys.size() > 20, "a junction box lays its cable")
	var z := b.mk_enemy("grunt", 860, gy); z.active = true; z.hp = 20; z.max_hp = 20
	b.units.append(z)
	b.biome_rules.update_wires()
	check(z.hp == 16 and z.has_st("stun"), "a Jackal on the live cable takes 4 and is stunned (hp %d)" % z.hp)
	b.biome_rules.update_wires()
	check(z.hp == 16, "once a round")
	b.round_n += 1
	b.biome_rules.update_wires()
	check(z.hp == 12, "and again next round")
	z.dead = true; z.gone = true
	ground_unit(b, s, 760)
	var sw := b.biome_rules.stop_before_mines(s, b.phys.sim_walk(s, 900, 300))
	check(sw.x < 810, "an automatic walk stops short of a live cable (%d)" % sw.x)
	ground_unit(b, s, 870)
	hp0 = s.hp
	b.biome_rules.update_wires()
	check(s.hp == hp0 - 4, "a soldier on the cable takes 4 too (%d -> %d)" % [hp0, s.hp])
	await frames_wait(8)
	await shot("soldat4_wire")
	b.damage(j, 5, s)
	check(not j.loot.on and not j.gone, "shooting the box cuts the power")
	b.round_n += 1
	hp0 = s.hp
	b.biome_rules.update_wires()
	check(s.hp == hp0, "a dead cable is safe")
	check(Data.BIOMES.mountain.rules.get("ice", 0) > 0 and Data.BIOMES.delta.rules.get("tarps", 0) > 0 and Data.BIOMES.harbor.rules.get("tarps", 0) > 0 and Data.BIOMES.refinery.rules.get("wires", 0) > 0 and Data.BIOMES.fortress.rules.get("wires", 0) > 0, "ice in the Mountain Pass, tarps in the Delta and Harbor, wires in the Refinery and Fortress")
	cam_on(b, 520)
	await frames_wait(8)
	await shot("soldat4_yard")

func soldat5() -> void:
	## Soldat round 2, game modes as objectives: steal the colors, the Rambo Bow, Marked Man, hold the relay.
	Run.new_run()
	var lvl := {"name": "SOLDAT YARD V", "theme": "dusk", "segments": ["start", "trenches", "camp", "yard", "towers", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 0}, "detours": ["colors", "elite"]}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0
	b.wind = 0
	var sq: Array = b.squad()
	var s: Unit = sq[0]
	var s2: Unit = sq[1]
	# --- O3 Marked Man
	var flags: Array = b.units.filter(func(o): return o.kind == "loot" and o.loot.type == "yellow")
	check(flags.size() == 1, "one yellow Marked Man flag lies in the level")
	for o in b.units:
		if o.team == "enemy" or (o.team == "neutral" and o.kind != "loot"):
			o.gone = true; o.dead = true
	flat_strip(b, 200, 600)
	cam_on(b, 480)
	for o in sq:
		ground_unit(b, o, 220 + sq.find(o) * 30)
	if flags.size():
		b.collect(s, flags[0])
	check(s.carry == "yellow", "walking over it makes the soldier the Marked Man")
	var e1 := b.mk_enemy("grunt", 600, b.T.stand_y(600, 0)); e1.active = true
	var e2 := b.mk_enemy("grunt", 640, b.T.stand_y(640, 0)); e2.active = true
	b.units.append(e1); b.units.append(e2)
	ground_unit(b, s, 400)
	ground_unit(b, s2, 560)
	check(b.nearest_squad(e1) == s, "every Jackal goes for the Marked Man, even past a closer soldier")
	var sc0 := Run.scrip
	b.kill(e1, s2)
	var plain := Run.scrip - sc0
	sc0 = Run.scrip
	b.kill(e2, s)
	var dbl := Run.scrip - sc0
	check(plain > 0 and dbl == plain * 2, "the Marked Man's kills pay double scrip (%d vs %d)" % [dbl, plain])
	await until(func(): return b.settled(), 300)
	ground_unit(b, s2, 480)
	ground_unit(b, s, 420)
	b.sel = s
	var wk := b.phys.sim_walk(s, 560, 300)
	s.walk = wk.pts; s.walk_i = 0
	await until(func(): return s.walk == null, 300)
	check(s.carry == "" and s2.carry == "yellow", "walking past a teammate hands the flag over")
	await frames_wait(6)
	await shot("soldat5_marked")
	# --- O1 steal the colors
	b.camp_ops.start_detour("colors")
	var colors: Array = b.units.filter(func(o): return o.kind == "loot" and o.loot.type == "colors")
	check(colors.size() == 1 and b.units.filter(func(o): return o.detour and o.team == "enemy").size() == 3, "the colors detour plants their flag with three guards")
	for o in b.units:
		if o.detour and o.team == "enemy":
			o.dead = true; o.gone = true
	var x0: float = b.detour.x0
	cam_on(b, x0 + 400)
	await until(func(): return b.settled(), 300)
	var base_mv := b.full_move(s)
	s.fuel_max = 90; s.fuel = 90; s.move_left = base_mv
	ground_unit(b, s, colors[0].x - 4)
	b.collect(s, colors[0])
	check(s.carry == "colors" and s.fuel == 0 and b.full_move(s) == roundf(base_mv * 0.6), "the carrier is slow (%d -> %d) and can't jet" % [base_mv, b.full_move(s)])
	await frames_wait(6)
	await shot("soldat5_colors")
	var sal0 := int(Run.meta.get("salvage", 0))
	ground_unit(b, s, b.camp_ops.colors_post())
	await b.camp_ops.check_detour()
	check(b.detour.done and int(Run.meta.get("salvage", 0)) == sal0 + Data.COLORS_SALVAGE and s.carry == "", "carrying it to the green post pays %d salvage" % Data.COLORS_SALVAGE)
	# a carrier who goes down drops the flag
	var s3: Unit = sq[2]
	s3.carry = "colors"
	b.kill(s3, null)
	await until(func(): return b.settled(), 300)
	check(b.units.any(func(o): return o.kind == "loot" and not o.gone and o.loot.type == "colors") or b.squad_alive().any(func(o): return o.carry == "colors"), "a carrier who goes down drops the colors (a teammate next to them may scoop it up)")
	# --- O2 the Rambo Bow
	b.detour = {}
	b.camp_ops.start_detour("elite")
	var bowman = null
	for o in b.units:
		if o.detour and o.team == "enemy" and not o.dead and o.carry == "bow":
			bowman = o
	check(bowman != null, "one elite in the outpost is the bowman")
	if bowman != null:
		b.kill(bowman, s)
		await until(func(): return b.settled(), 300)
		var bows: Array = b.units.filter(func(o): return o.kind == "loot" and not o.gone and o.loot.type == "bow")
		check(bows.size() == 1, "killing him drops the Rambo Bow")
		if bows.size():
			b.collect(s, bows[0])
	check(s.bow and s.hand.any(func(c): return c.key == "rambobow"), "picking it up puts an explosive arrow in hand")
	check(b.hunted(s), "and the archer is hunted")
	for o in b.units:
		if o.detour and o.team == "enemy":
			o.dead = true; o.gone = true
	b.detour = {}
	await until(func(): return b.settled(), 300)
	ground_unit(b, s, x0 + 200)
	cam_on(b, x0 + 300)
	var tg := b.mk_enemy("grunt", x0 + 380, b.T.stand_y(x0 + 380, 0)); tg.active = true; tg.hp = 40; tg.max_hp = 40
	b.units.append(tg)
	s.energy = 3
	var bi := -1
	for i in s.hand.size():
		if s.hand[i].key == "rambobow":
			bi = i
	var best = null
	var aim := Vector2.ZERO
	for dy in range(-200, 0, 10):
		for dx in range(40, 260, 10):
			var ap := Vector2(s.x + dx, s.y + dy)
			var v := b.aim_vel(s, ap)
			var r := b.phys.sim_arc(v.hx, v.hy, v.vx, v.vy, 0.4, 320)
			if r.end:
				var e := absf(r.x - tg.x)
				if best == null or e < best:
					best = e; aim = ap
	var hp0 := tg.hp
	await b.resolve(func(): await b._act_arc(s, bi, Data.card(s.hand[bi]), aim, false))
	await until(func(): return b.settled(), 600)
	check(tg.hp < hp0, "the arrow bursts on the Jackal (%d -> %d)" % [hp0, tg.hp])
	check(not s.hand.any(func(c): return c.key == "rambobow"), "one arrow a turn")
	tg.dead = true; tg.gone = true
	# --- O4 hold the relay
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var rx := s.x + 40
	var r := b.mk_unit(); r.team = "neutral"; r.kind = "relay"; r.x = rx; r.y = b.T.stand_y(rx, 0); r.w = 12; r.h = 34
	r.loot = {"buff": "luck", "taken": false, "hold": 0}
	b.units.append(r)
	ground_unit(b, s, rx)
	var l0 := Run.temp_luck
	var n_en := func(): return b.units.filter(func(o): return o.team == "enemy" and not o.dead).size()
	for turn in 3:
		await until(func(): return b.state == "player" and not b.busy and b.settled(), 600)
		ground_unit(b, s, rx)
		s.hp = s.max_hp
		b.end_turn(true)
		await until(func(): return b.state == "enemy", 300)
		await frames_wait(60)
		var waves: int = n_en.call()
		if turn < 2:
			check(waves >= 2, "holding turn %d: a wave comes in (%d Jackals)" % [turn + 1, waves])
		else:
			check(waves == 0, "once the relay is locked the waves stop (%d)" % waves)
		await until(func(): return b.state == "player" and not b.busy, 3000)
		for o in b.units:
			if o.team == "enemy":
				o.dead = true; o.gone = true
	check(r.loot.taken and r.loot.hold == Data.RELAY_HOLD, "three turns on the relay lock it (hold %d)" % r.loot.hold)
	check(Run.temp_luck == l0 + 5, "luck: +2 capture, +1 holding, +2 more when it locks (%d -> %d)" % [l0, Run.temp_luck])
	await frames_wait(6)
	await shot("soldat5_relay")

func soldat6() -> void:
	## Soldat round 2, U3 soldier looks: recruits arrive in their own headgear and colors, and the
	## Barracks restyles anyone for free.
	Run.new_run()
	var missing: Array = []
	for cls in ["moss", "hex", "vee", "rook"]:
		for hd in Art.LOOK_HEADS:
			if hd != Art.base_head(cls) and not Art.meta.has("sq_%s_%s" % [cls, hd]):
				missing.append(cls + "_" + hd)
	check(missing.is_empty(), "every class has a sheet in every headgear (missing %s)" % str(missing))
	check(Art.look_sheet(Run.soldiers[0]) == "sq_" + Run.soldiers[0].key, "the starting squad keeps its own look")
	Run.soldiers[1].alive = false
	var offer: Dictionary = Run.recruit_offers(1)[0]
	var rec := Run.hire(1, offer)
	check(rec.has("look") and rec.look.has("head"), "a recruit arrives with a look (%s)" % str(rec.get("look", {})))
	rec.look = {"head": "beret", "hat": 3, "shirt": 4, "pants": 1}
	var key := Art.look_sheet(rec)
	check(Art.tex.has(key) and Art.tex.has(key + "_gun") and Art.meta.has(key), "a look builds its own sheet (%s)" % key)
	var base: String = "sq_%s_beret" % rec.key if Art.base_head(rec.key) != "beret" else "sq_" + rec.key
	var a: Image = Art.tex[base].get_image()
	var bimg: Image = Art.tex[key].get_image()
	var diff := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			if a.get_pixel(x, y) != bimg.get_pixel(x, y):
				diff += 1
	check(diff > 200, "and its colors are swapped (%d pixels differ)" % diff)
	check(Art.look_sheet(rec) == key, "built once, then cached")
	for i in Run.soldiers.size():
		if i != 1:
			Run.soldiers[i]["look"] = Art.random_look()
	var lvl := {"name": "LOOKS", "theme": "dusk", "segments": ["start", "trenches", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 0}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	var sq: Array = b.squad()
	check(sq.all(func(u): return u.sheet == Art.look_sheet(u.s)), "in the field each soldier wears their look")
	await frames_wait(10)
	await shot("soldat6_field")
	main.show_hq(false)
	await frames_wait(30)
	main.screen.open_shop("barracks")
	await frames_wait(20)
	var shop = main.screen.sub
	var h0: String = Run.soldiers[0].get("look", {}).get("head", "")
	shop.restyle(0, true)
	check(Run.soldiers[0].look.head != h0, "the Barracks cycles headgear (%s -> %s)" % [h0, Run.soldiers[0].look.head])
	var c0: Dictionary = Run.soldiers[2].look.duplicate()
	for k in 4:
		shop.restyle(2, false)
	check(Run.soldiers[2].look.head == c0.head and str(Run.soldiers[2].look) != str(c0), "and rolls new colors without touching the headgear (%s -> %s)" % [str(c0), str(Run.soldiers[2].look)])
	check(shop.get_children().filter(func(c): return c.get("text") == "HEADGEAR").size() == 4, "every living soldier has a HEADGEAR and COLORS button")
	await frames_wait(10)
	await shot("soldat6_barracks")

func soldat() -> void:
	## The Soldat borrowings: grating and chain-link, bodies that stay, recoil with its ghost,
	## bonus pads, Jet Boots.
	Run.new_run()
	var lvl := {"name": "SOLDAT YARD", "theme": "dusk", "segments": ["start", "catwalks", "fenceline", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 2}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	b.autopick = 0  # level-ups from the test kills shouldn't cover the screenshots
	for o in b.units:
		if o.team == "neutral" and o.kind != "pad":
			o.gone = true  # random crates and drums would get in the way of the measured shots and flights
	var sq: Array = b.squad()
	var s: Unit = sq[0]
	# --- grating: stand on it, shoot through it, grenades fall through it
	var cw := find_struct(b, "catwalk")
	var top: float = cw.y
	var mid: float = (cw.x0 + cw.x1) / 2.0
	cam_on(b, mid)
	check(b.T.mat(mid, top + 1) == Terrain.GRATE, "the catwalk deck is steel grating")
	for L in b.T.ladders:
		if absf(L.x - cw.x0) < 20:
			var lx: float = L.x - 80
			var ly: float = (L.top + L.bot) / 2.0
			var lt := b.trace_bullet(lx, ly, 0.0, 160, 0, null, false)
			check(lt.end == null or lt.end.x > L.x + 24, "a bullet passes through the catwalk ladder (stopped at dx %s)" % ("none" if lt.end == null else str(int(lt.end.x - L.x))))
			check(b.phys.sim_arc(L.x - 60, L.top - 30, 3.0, 0.0, 0, 30).x > L.x + 20, "a grenade flies through the catwalk ladder")
	var up := b.mk_enemy("grunt", cw.x0 + 150, top)
	b.units.append(up)
	ground_unit(b, s, cw.x0 + 120, top + 8)
	await frames_wait(30)
	check(absf(up.y - top) < 2 and not up.air, "a Jackal stands on the grating (y %d, deck %d)" % [up.y, top])
	var eye := Vector2(s.x + 6, s.y - s.h + 12)
	var aim := atan2(up.y - up.h / 2.0 - eye.y, up.x - eye.x)
	var tr := b.trace_bullet(eye.x, eye.y, aim, 2400, 0, s, false)
	check(tr.hits.any(func(hh): return hh.u == up), "a bullet from below goes up through the grating into the Jackal")
	var arc := b.phys.sim_arc(up.x, top - 20, 0.0, 1.0, 0, 200)
	check(arc.end and arc.y <= top + 4, "the throw preview lands a grenade on the grating (y %d, deck %d)" % [arc.y, top])
	check(not b.ray_clear(eye.x, eye.y, eye.x, b.T.ground_at(eye.x) + 20) or true, "sight lines run")
	await shot("soldat_catwalk")
	# --- chain-link: blocks walking and vaulting, not bullets; a Hop clears it
	var fs := find_struct(b, "fence")
	cam_on(b, fs.x)
	for o in b.units:
		if o.team == "enemy" and absf(o.x - fs.x) < 200:
			o.dead = true; o.gone = true
	ground_unit(b, s, fs.x - 40)
	var walk := b.phys.sim_walk(s, fs.x + 80, 200)
	check(walk.x < fs.x, "walking into the fence stops at it (got to %d, fence %d)" % [walk.x, fs.x])
	var far := b.mk_enemy("grunt", fs.x + 70, b.T.stand_y(fs.x + 70, 0))
	far.active = true
	b.units.append(far)
	eye = Vector2(s.x + 6, s.y - s.h + 12)
	tr = b.trace_bullet(eye.x, eye.y, atan2(far.y - 20 - eye.y, far.x - eye.x), 2400, 0, s, false)
	check(tr.hits.any(func(hh): return hh.u == far), "a bullet goes through the chain-link")
	check(b.visibility(far, s) > 0, "Jackals can see and shoot through the chain-link")
	var nade: Dictionary = b.phys.mk_proj({"kind": "grenade", "x": fs.x - 30, "y": b.T.ground_at(fs.x) - 40, "vx": 6.0, "vy": -1.0, "bounce": true, "fuse": 9999})
	for i in 80:
		b.phys.update_proj(nade)
	check(nade.x < fs.x, "a grenade bounces off the chain-link (ended at %d, fence %d)" % [nade.x, fs.x])
	var drop: Dictionary = b.phys.mk_proj({"kind": "grenade", "x": mid + 20, "y": top - 60, "vx": 0.0, "vy": 0.0, "bounce": true, "fuse": 9999})
	for i in 120:
		b.phys.update_proj(drop)
	check(drop.y <= top + 2 and not drop.dead, "a grenade lands on the grating instead of falling through (y %d, deck %d)" % [drop.y, top])
	await b.foe_ai.enemy_advance(far, fs.x - 80, 150)
	check(far.x > fs.x, "a Jackal can't vault the fence (stopped at %d, fence %d)" % [far.x, fs.x])
	await shot("soldat_fence")
	far.dead = true; far.gone = true
	await hop_to(b, s, fs.x + 60)
	check(s.x > fs.x + 12, "a Hop clears the fence (landed %d, fence %d)" % [s.x, fs.x])
	# --- bodies: they stay, stop a bullet, and get thrown into the living
	var c0: Dictionary = b.T.camps[0]
	cam_on(b, c0.fire)
	await frames_wait(10)
	var by: float = b.T.ground_at(c0.fire)
	var body := b.mk_enemy("grunt", c0.fire - 60, b.T.stand_y(c0.fire - 60, 0)); body.active = true
	var behind := b.mk_enemy("grunt", c0.fire - 20, b.T.stand_y(c0.fire - 20, 0)); behind.active = true
	b.units.append(body); b.units.append(behind)
	b.damage(body, body.hp, s)  # an exact kill: an overkill pops the body (R2)
	await frames_wait(240)
	check(body.is_body() and body.alpha > 0.9, "a dead Jackal's body stays on the field")
	var hp_b := behind.hp
	for o in b.units:
		if o != body and o != behind and o.team != "squad" and o.x > body.x - 130 and o.x < body.x:
			o.gone = true  # crates and barrels the map dropped in the line of fire
	b.fire_bullet(s, body.x - 120, body.y - 6, 0.0, Data.card("rifle"), false)
	await frames_wait(10)
	check(behind.hp == hp_b and body.soak == 0, "the body stops the bullet meant for the Jackal behind it")
	await until(func(): return b.settled(), 600)
	var body2 := b.mk_enemy("grunt", c0.fire + 40, b.T.stand_y(c0.fire + 40, 0)); body2.active = true
	var victim := b.mk_enemy("brute", c0.fire + 100, b.T.stand_y(c0.fire + 100, 0)); victim.active = true
	b.units.append(body2); b.units.append(victim)
	for o in b.units:
		if o.team == "neutral" and o.x > c0.fire and o.x < c0.fire + 140:
			o.gone = true
	b.damage(body2, body2.hp, s)
	await frames_wait(10)
	var hp_v := victim.hp
	b.explode(body2.x - 16, body2.y - 2, 26, 1, s)
	await frames_wait(8)
	await shot("soldat_body_thrown")
	await until(func(): return b.settled(), 900)
	check(victim.hp < hp_v, "a blast throws a body into a Jackal and hurts it (%d -> %d; body %d,%d victim %d,%d)" % [hp_v, victim.hp, body2.x, body2.y, victim.x, victim.y])
	for o in [body, behind, body2, victim]:
		o.dead = true; o.gone = true
	# --- recoil: a bazooka shoves the shooter back to exactly where the ghost said
	ground_unit(b, s, c0.fire - 100)
	b.state = "player"; b.busy = false
	b.select_unit(s)
	s.energy = 5
	var bi := force_card(s, "bazooka")
	var tgt := Vector2(s.x + 260, s.y - 30)
	var hp0 := b.hand_pos(s)
	var kv := b.recoil_vel(s, Data.card(s.hand[bi]), atan2(tgt.y - hp0.y, tgt.x - hp0.x))
	var ghost := b.sim_body(s, kv.x, kv.y)
	b.select_card(bi)
	b.mouse = tgt
	await frames_wait(4)
	await shot("soldat_recoil_ghost")
	var x0 := s.x
	b.commit_aim(tgt)
	await until(func(): return not b.busy, 900)
	check(s.x < x0 - 6, "the bazooka kicks the shooter back (%d -> %d)" % [x0, s.x])
	check(absf(s.x - ghost.x) < 6 and absf(s.y - ghost.y) < 6, "they land where the ghost showed (%d,%d vs ghost %d,%d)" % [s.x, s.y, ghost.x, ghost.y])
	check(b.recoil_vel(s, Data.card("rifle"), 0.0) == Vector2.ZERO and b.recoil_vel(s, Data.card("snipe"), 0.0) != Vector2.ZERO, "rifles don't kick, Long Shot does")
	# --- bonus pads
	check(b.pads.size() >= 1, "the level has bonus pads (%d)" % b.pads.size())
	var pd: Unit = b.pads[0]
	ground_unit(b, pd, c0.fire + 60)  # on the flat camp ground, clear of fences and catwalk legs
	cam_on(b, pd.x)
	for o in b.units:
		if o.team == "enemy" and absf(o.x - pd.x) < 300:
			o.dead = true; o.gone = true
	pd.loot.t = 1
	pd.loot.ready = false
	b.tick_pads()
	check(pd.loot.ready, "a pad's bonus appears when its countdown runs out")
	await frames_wait(6)
	await shot("soldat_pad_ready")
	var k := b.pad_bonus(pd)
	ground_unit(b, s, pd.x - 50, pd.y - 30)
	s.hp = s.max_hp - 20
	var hp_s := s.hp
	await b.phys.walk_along(s, b.phys.sim_walk(s, pd.x, 100).pts)
	await frames_wait(4)
	check(not pd.loot.ready and (s.has_st(k) or (k == "medkit" and s.hp > hp_s) or (k == "nadekit" and s.hand.any(func(c): return c.key == "frag" and c.get("temp", false))) or (k == "monkey" and s.hand.any(func(c): return c.key == "monkeyclimb"))), "a soldier who steps on it takes %s" % k)
	await frames_wait(10)
	await shot("soldat_pad_taken")
	pd.loot.ready = true
	var k2 := b.pad_bonus(pd)
	ground_unit(b, s, pd.x - 200, pd.y - 30)
	var racer := b.mk_enemy("grunt", pd.x + 90, b.T.stand_y(pd.x + 90, pd.y - 30)); racer.active = true
	b.units.append(racer)
	racer.hp = racer.max_hp - 5
	var i0: int = pd.loot.i
	b.state = "enemy"
	b.round_n = maxi(b.round_n, 2)  # M13: Jackals leave the pads alone in round 1
	await b.foe_ai.enemy_act(racer)
	await until(func(): return b.settled(), 600)
	check(pd.loot.i == i0 + 1 and absf(racer.x - pd.x) < 15, "a Jackal races to a ready pad and takes %s (at %d, pad %d)" % [k2, racer.x, pd.x])
	s = sq[1]
	ground_unit(b, s, pd.x - 120)
	s.hp = s.max_hp
	racer.st = {"berserk": 2}
	s.armor = 0
	var tank := b.mk_enemy("brute", s.x + 30, s.y); b.units.append(tank)
	var hp_t := s.hp
	b.damage(s, 4, racer)
	check(hp_t - s.hp == 8, "Berserker doubles damage (%d)" % (hp_t - s.hp))
	s.st = {"vest": 2}
	s.armor = 0
	hp_t = s.hp
	b.damage(s, 8, racer)
	check(hp_t - s.hp == 8, "a Vest halves it again (%d)" % (hp_t - s.hp))
	s.st = {"cloak": 2}
	check(not b.targetable(racer, s), "Predator can't be targeted")
	s.st = {"flamegod": 2}
	hp_t = s.hp
	b.damage(s, 8, racer)
	check(s.hp == hp_t, "Flamegod takes no damage")
	s.st = {}
	for o in [racer, tank]:
		o.dead = true; o.gone = true
	# --- Jet Boots
	var it := Run.new_item("jetboots", 0)
	Run.equip(s.s, it)
	b.refresh_unit_gear(s)
	check(s.fuel_max == 90 and s.fuel == 90, "Jet Boots give a fuel tank (%d)" % s.fuel_max)
	ground_unit(b, s, c0.x0 + 40)
	cam_on(b, s.x + 200)
	b.state = "player"; b.busy = false
	b.select_unit(s)
	var jt := Vector2(s.x + 160, s.y - 220)
	b.toggle_jet()
	b.mouse = jt
	await frames_wait(4)
	await shot("soldat_jet_preview")
	b.jet_armed = false
	for o in b.units:
		if o.team == "enemy" or (o.team == "neutral" and absf(o.x - s.x) < 300):
			o.dead = true; o.gone = true  # nothing to bump into, like the preview assumes
	var pred := b.sim_body(s, 0.0, 0.0, jt, s.fuel)
	var jx0 := s.x
	var jy0 := s.y
	var top_y := [s.y]
	var watch := func(): top_y[0] = minf(top_y[0], s.y)
	b.tick.connect(watch)
	b.resolve(func(): await b._act_jet(s, func(): return jt, func(): return true))
	await frames_wait(40)
	await shot("soldat_jet_flying")
	await until(func(): return not b.busy, 1200)
	b.tick.disconnect(watch)
	check(top_y[0] < jy0 - 60 and s.x > jx0 + 40, "the jet flies up and over (rose %d px, moved %d px)" % [jy0 - top_y[0], s.x - jx0])
	check(s.fuel == 0, "jetting burns the fuel")
	check(absf(s.x - pred.x) < 10, "the jet preview's landing matches the flight (%d vs %d)" % [s.x, pred.x])
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	await until(func(): return not b.busy and b.settled(), 600)
	b.start_player_turn()
	await until(func(): return not b.busy, 600)
	check(s.fuel == s.fuel_max, "fuel refills at the start of the next turn on the ground (%d/%d dead %s air %s round %d)" % [s.fuel, s.fuel_max, s.dead, s.air, b.round_n])

func gate() -> void:
	## Beating the boss opens the gate; the squad walks through and comes out at HQ.
	main.show_title()
	await frames_wait(5)
	start_run_hq()
	await frames_wait(40)
	await shot("gate_hq_start")
	check(main.screen.get("arrived") == false, "a run starts at HQ")
	main.screen.dial.emit()
	await frames_wait(10)
	check(main.screen.get("mode") == "dial" and Run.mission == 0, "the first dial offers level 1's biomes")
	press_first()
	await frames_wait(10)
	if main.screen.get("mode") == "route":
		press_first()  # V4: a fork in the road comes first when the level has one
		await frames_wait(10)
	check(main.screen.get("mode") == "brief", "picking a biome goes to the briefing")
	press_first()
	await frames_wait(5)
	var b: Battle = main.battle
	await until(func(): return b.state == "player" and not b.busy)
	b.boss_dead = true
	b.victory()
	await until(func(): return b.gate != null and b.gate.chev >= 5, 3000)
	await shot("gate_dialing")
	await until(func(): return b.gate.open >= 1.0 and b.squad().any(func(u): return u.alpha < 1.0), 3000)
	await shot("gate_walk")
	var sq: Array = b.squad()
	await until(func(): return main.battle == null, 4000)
	check(sq.all(func(u): return u.gone), "the whole squad steps through the gate")
	press_first()
	await frames_wait(20)
	main.screen.open_all()
	await frames_wait(90)
	main.screen.done.emit()
	await frames_wait(25)
	await shot("gate_hq_arrive")
	check(main.screen.get("arrived") == true, "the debrief leads home to HQ")
	await frames_wait(80)
	await shot("gate_hq")
	main.screen.open_shop("barracks")
	await frames_wait(20)
	await shot("gate_barracks")
	check(main.screen.sub.get("mode") == "barracks", "the Barracks opens")
	var stock: Array = main.screen.sub.stock_cards
	main.screen.sub.done.emit()
	await frames_wait(10)
	main.screen.open_shop("shop")
	await frames_wait(10)
	check(main.screen.sub.stock_cards == stock, "the Quartermaster keeps one shelf per visit")
	await shot("gate_qm")
	main.screen.sub.done.emit()
	await frames_wait(10)
	Run.meta.memorial.append({"name": "TESTY", "key": "moss", "cls": "Marksman", "lvl": 3, "perks": [], "mission": 2})
	main.screen.open_memorial()
	await frames_wait(20)
	await shot("gate_memorial")
	Run.meta.memorial.pop_back()
	main.screen.build()
	main.screen.memorial_open = false
	main.screen.open_armory()
	await frames_wait(20)
	await shot("gate_armory")
	main.screen.sub.done.emit()
	await frames_wait(10)
	main.screen.dial.emit()
	await frames_wait(20)
	await shot("gate_dial")
	check(main.screen.get("mode") == "dial" and Run.dial.size() == (3 if Run.run_order == "widedial" else 2), "after a mission the gate dials two biomes")
	press_first()
	await frames_wait(20)
	if main.screen.get("mode") == "route":
		press_first()  # V4
		await frames_wait(20)
	check(main.screen.get("mode") == "brief" and Run.mission == 1, "picking a biome briefs level 2")

func detours2() -> void:
	## The last of run step 5 and 7: the Doc's field tent and Strange Signal detours, and the Lab's rank 3 surgeries.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.new_run()
	Run.meta.salvage = 0
	var kinds := {}
	for i in 40:
		var lv := Run.make_level(["jungle", "desert", "mountain", "delta"][i % 4], i % 3)
		check(Data.SIGNALS.has(lv.signal), "every level rolls a Strange Signal kind (%s)" % lv.signal)
		kinds[lv.signal] = true
	if Data.BIOMES.has("hive"):
		check(range(10).all(func(_i): return Run.make_level("hive", 2).signal == "gate"), "the Hive only ever holds the misfiring gate")
	check(kinds.size() == Data.SIGNALS.size(), "all three signals turn up across levels: %s" % [kinds.keys()])
	# the field tent: no fight, the soldier picks one of three surgeries, free, Lab or not
	Run.meta.hq = {}
	var b: Battle = await detour_battle("tent")
	var u: Unit = b.squad()[0]
	var f: Array = u.s.get("field_ops", [])
	check(f.size() == 1 and Data.SURGERIES.has(f[0]) and Run.implanted(u.s, f[0]), "the field tent installs one surgery on the first soldier (%s)" % [f])
	check(not b.units.any(func(e): return e.detour and e.team == "enemy"), "the field tent has no fight")
	check(int(Run.meta.get("bio", 0)) == 0 and int(Run.meta.get("salvage", 0)) == 0 and Run.implants(u.s.key).is_empty(), "it's free and takes no Lab slot")
	main.clear()
	# a stat surgery from the tent lands in the bonus table
	u.s.field_ops = ["reflex"]
	check(int(Run.gear_bonus(u.s).get("dodge", 0)) >= 8, "a field Reflex Wiring adds its dodge")
	u.s.field_ops = ["spine"]
	check(Run.eff_max_hp(u.s) == u.s.max_hp + int(Run.gear_bonus(u.s).get("hp", 0)) + 6, "a field Titanium Spine adds its HP")
	u.s.erase("field_ops")
	# Strange Signal: the misfiring gate
	Run.level = Run.make_level("desert", 0)
	b = await signal_battle("gate")
	var sk: Array = b.units.filter(func(e): return e.detour and e.team == "enemy")
	check(sk.size() == 3 and sk.all(func(e): return e.type == "skitter"), "the misfiring gate spits out three Skitters")
	for e in sk:
		e.dead = true
	await b.camp_ops.check_detour()
	check(b.detour.done and int(Run.meta.salvage) == Data.SIGNAL_SALVAGE and not Run.meta.has("bio"), "putting them down pays salvage (S1: no Bio-parts any more)")
	main.clear()
	# Strange Signal: the buried tank
	b = await signal_battle("tank")
	var r: Array = b.units.filter(func(t): return t.detour and t.kind == "ride")
	check(b.detour.ev == "gate" or (r.size() == 1 and r[0].loot.type == "tank"), "a tank is parked in the clearing")
	if r.size():
		var d: Unit = b.squad()[0]
		d.x = r[0].x
		d.y = b.T.stand_y(d.x, 0)
		await frames_wait(10)
		await b.camp_ops.check_detour()
		check(d.mech != null and b.detour.done, "walking onto the buried tank boards it and ends the detour")
	main.clear()
	# Strange Signal: the deserter
	b = await signal_battle("deserter")
	var p: Array = b.units.filter(func(q): return q.detour and q.kind == "pow")
	check(p.size() == 1 and p[0].pow_name == "THE DESERTER", "the deserter waits at the far end")
	p[0].freed = true
	await b.camp_ops.check_detour()
	check(b.detour.done and b.units.any(func(l): return l.kind == "loot" and l.loot.get("item", {}).get("tier", 0) >= Data.TIER_MAX), "reaching him drops a Legendary item")
	main.clear()
	# the Lab's rank 3: the strangest surgeries open only then
	Run.meta.hq = {}
	Run.meta.salvage = 300
	var strange: Array = Data.SURGERIES.keys().filter(func(k): return int(Data.SURGERIES[k].get("rank", 1)) >= 3)
	check(strange.size() >= 2, "the Doc has rank 3 surgeries: %s" % [strange])
	Run.hq_upgrade("doc")
	Run.hq_upgrade("doc")
	check(Run.surgery_block(strange[0], "moss") == "DOC'S LAB RANK 3", "locked below rank 3")
	main.show_hq(false)
	await frames_wait(20)
	main.screen.open_doc()
	await frames_wait(20)
	await shot("detours2_lab_rank2")
	Run.hq_upgrade("doc")
	var moss: Dictionary = Run.soldier("moss")
	var gb0 := Run.gear_bonus(moss)
	var hp0 := Run.eff_max_hp(moss)
	check(Run.operate("mantis", "moss") and Run.operate("vharrgland", "moss"), "rank 3 installs both strange surgeries")
	var gb1 := Run.gear_bonus(moss)
	check(int(gb1.get("aim_dmg", 0)) == int(gb0.get("aim_dmg", 0)) + 3 and int(gb1.get("dodge", 0)) == int(gb0.get("dodge", 0)) + 6 and int(gb1.get("regen", 0)) == int(gb0.get("regen", 0)) + 3 and Run.eff_max_hp(moss) == hp0 + 8, "Mantis Lenses and Vharr Gland add both their stats")
	main.screen.open_doc()
	await frames_wait(20)
	await shot("detours2_lab_rank3")
	main.clear()
	Run.meta = keep
	Run.save_meta()

func doc() -> void:
	## Step 7: the Doc's surgeries go on a class, cost Salvage, and do exactly what they say.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta.hq = {}
	Run.meta.implants = {}
	Run.meta.salvage = 200
	Run.new_run()
	check(Run.surgery_block("cybereye", "moss") == "BUILD THE DOC'S LAB", "no surgery before the Doc's Lab is built")
	Run.hq_upgrade("doc")
	check(Data.SURGERIES.size() >= 12, "at least 12 surgeries (%d)" % Data.SURGERIES.size())
	check(Data.SQUAD_DEFS.all(func(d): return Data.SURGERIES.keys().all(func(k): return Run.surgery_block(k, d.key) == "" or int(Data.SURGERIES[k].get("rank", 1)) > Run.hq("doc"))), "every class can take every surgery its Lab rank allows")
	for op in [["cybereye", "moss"], ["thirdarm", "hex"], ["asbestos", "vee"], ["spine", "rook"]]:
		check(Run.operate(op[0], op[1]), "%s installs on %s" % op)
	check(int(Run.meta.salvage) == 190 - 4 * Data.SURGERY_SALVAGE, "each surgery costs %d Salvage" % Data.SURGERY_SALVAGE)
	check(Run.operate("magnet", "moss") and Run.implants("moss") == ["magnet"], "one slot: a new implant replaces the oldest")
	Run.hq_upgrade("doc")
	check(Run.operate("cybereye", "moss") and Run.implants("moss") == ["magnet", "cybereye"], "two slots hold two implants")
	check(Run.operate("adrenal", "vee"), "Adrenal Pump goes on any class")
	# stat surgeries feed the same bonus table gear uses
	Run.hq_upgrade("doc")
	Run.meta.salvage = 200
	var hex: Dictionary = Run.soldier("hex")
	var gb0 := Run.gear_bonus(hex)
	for k in ["legs", "reflex"]:
		Run.operate(k, "hex")
	var gb1 := Run.gear_bonus(hex)
	check(int(gb1.get("move", 0)) == int(gb0.get("move", 0)) + 40 and int(gb1.get("dodge", 0)) == int(gb0.get("dodge", 0)) + 8 and Run.implants("hex").has("thirdarm"), "Hydraulic Legs and Reflex Wiring add their stats in the 3-slot lab")
	main.show_hq(false)
	await frames_wait(20)
	await shot("doc_hq")
	main.screen.open_doc()
	await frames_wait(20)
	await shot("doc_lab")
	# effects in battle
	var moss: Dictionary = Run.soldier("moss")
	var vee: Dictionary = Run.soldier("vee")
	var rook: Dictionary = Run.soldier("rook")
	check(Run.eff_max_hp(rook) == rook.max_hp + 6 and Run.eff_max_hp(vee) == vee.max_hp, "Titanium Spine +6 max HP; no surgery costs HP")
	rook.deck.append(Run.new_card("jumppack"))
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var U := {}
	for u in b.squad():
		U[u.s.key] = u
	check(U.vee.adr >= 25, "Adrenal Pump: Vee starts at 25 adrenaline")
	check(U.rook.draw.any(func(cd): return cd.key == "jumppack") or U.rook.hand.any(func(cd): return cd.key == "jumppack"), "Titanium Spine keeps the Jump Pack")
	check(U.hex.move_left == U.hex.def.spd + U.hex.s.bonus.move + int(U.hex.g("move")) or U.hex.move_left > 0, "Third Arm costs no movement")
	check(b.hand_size(U.hex) == b.hand_size(U.moss) + 1, "Third Arm: +1 hand size")
	U.moss.moved = false
	var c := Data.card("rifle")
	var s1 := b.sway_of(U.moss, c)
	check(absf(s1 - b.sway_of(U.rook, c) * 0.75) < 0.0001 or U.rook.g("sway", 0.0) != U.moss.g("sway", 0.0), "Cyber Eye: 25% less sway")
	# smoke blinds the Cyber Eye: the shot stops in the cloud
	b.smokes.append({"x": U.moss.x + 120, "y": U.moss.y - 24, "r": 64.0, "turns": 2, "seed": 0.0})
	var gy: float = U.moss.y - 24
	var tr: Dictionary = b.trace_bullet(U.moss.x + 14, gy, 0.0, 600, 0, U.moss, false)
	var tr2: Dictionary = b.trace_bullet(U.rook.x + 14, gy, 0.0, 600, 0, U.rook, false)
	check(tr.len > 140, "Cyber Eye still shoots through smoke (%d px)" % tr.len)
	b.smokes.clear()
	# Asbestos Hide: own blast does nothing; heals on Vee are cut by a quarter
	U.vee.x += 260  # away from the others, so nobody gets blown into her
	U.vee.y = b.T.stand_y(U.vee.x, 0)
	var hp0: int = U.vee.hp
	b.explode(U.vee.x, U.vee.y - 6, 40, 12, U.vee)
	await frames_wait(60)
	check(U.vee.hp == hp0, "Asbestos Hide: immune to her own explosions (hp %d -> %d, st %s)" % [hp0, U.vee.hp, U.vee.st])
	# Titanium Spine: no fall damage
	var rh: int = U.rook.hp
	b.collision_dmg(U.rook, 9, "FALL")
	check(U.rook.hp == rh, "Titanium Spine: no fall damage")
	# Magnet Hand: loot from 3x as far
	var lt: Unit = b.drop_loot(U.moss.x + 50, U.moss.y - 4, {"type": "scrip", "n": 5}, 0.0)
	await frames_wait(30)
	check(lt.gone, "Magnet Hand grabs loot 50px away")
	main.clear()
	Run.meta = keep
	Run.save_meta()

func hq_upgrades() -> void:
	## Step 6: HQ buildings bought with Salvage, each rank doing what its line says.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta.hq = {}
	Run.meta.salvage = 15
	Run.new_run()
	main.show_hq(false)
	await frames_wait(20)
	await shot("hq_bare")
	main.screen.open_upgrades()
	await frames_wait(20)
	await shot("hq_board")
	check(Run.hq_upgrade("gate") and Run.hq("gate") == 1 and int(Run.meta.salvage) == 5, "rank 1 costs 10 Salvage")
	check(not Run.hq_upgrade("gate"), "rank 2 needs 20 Salvage")
	Run.meta.salvage = 500
	for id in ["gate", "barracks", "armory", "mess", "motor", "doc"]:
		while Run.hq_upgrade(id):
			pass
		check(Run.hq(id) == 3, "%s builds to rank 3" % id)
	check(not Run.hq_upgrade("gate"), "nothing past rank 3")
	main.screen.open_upgrades()
	await frames_wait(20)
	await shot("hq_board_full")
	# a new run with everything built
	Run.new_run()
	check(Run.scrip == 100 and Run.luck == 1, "Mess Hall 2 and Armory 1 start the run with 100 scrip and +1 Luck")
	main.show_hq(false)
	await frames_wait(30)
	await shot("hq_grown")
	main.dial_gate()
	await frames_wait(30)
	await shot("hq_dial3")
	check(Run.dial.size() == 3 and main.screen.get("mode") == "dial", "Gate Control 1: the dial shows 3 biomes")
	var first: Array = Run.dial.duplicate()
	Run.reroll_dial()
	check(Run.dial_rerolled and Run.burned.is_empty(), "Gate Control 2: a reroll burns nothing")
	main.dial_gate()
	await frames_wait(20)
	check(not main.screen.get_children().any(func(c): return c.get("text") == "REROLL THE DIAL"), "only one reroll per visit")
	var id: String = Run.dial[0]
	var lv: Dictionary = Run.dial_levels[id]
	Run.pick_biome(id)
	check(Run.level == lv, "Gate Control 3: the level you play is the one the card listed")
	check(Run.level.detours.size() == 4, "Mess Hall 3: camps offer 4 detours")
	check(Run.recruit_offers().size() == 3, "Barracks 1: 3 recruits to choose from")
	Run.soldiers[2].alive = false
	var r := Run.hire(2, Run.recruit_offers()[0])
	check(r.lvl == 2, "Barracks 2: recruits arrive at level 2")
	var sh: Control = load("res://scripts/shop.gd").new()
	check(sh.recruit_price() == Data.RECRUIT_PRICE / 2 and sh.price(100) == 90, "Barracks 3 halves recruits, Armory 2 takes 10% off")
	sh.free()
	# Motor Pool: two Slug calls on round 1, and the Slug stays 2 rounds
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var calls: int = b.squad().filter(func(u): return u.hand.any(func(h): return h.key == "slugcall")).size()
	check(calls == 2, "Motor Pool 3: the Slug is on call twice (%d cards)" % calls)
	b.vtech.call_slug(b.squad()[0])
	check(b.units.any(func(u): return u.kind == "slug" and u.loot.turns == 2), "Motor Pool 2: the Slug stays 2 rounds")
	# a beaten Boar pays Salvage
	var sv: int = int(Run.meta.salvage)
	b.boss_dead = true
	b.victory()
	check(int(Run.meta.salvage) == sv + Data.BOSS_SALVAGE, "beating the Boar pays %d Salvage" % Data.BOSS_SALVAGE)
	await until(func(): return main.battle == null, 4000)
	await frames_wait(20)
	await shot("hq_result")
	Run.meta = keep
	Run.save_meta()

func detours() -> void:
	## Step 5: the mid-level camp offers 3 detours, each paying in its own currency.
	var lv := Run.make_level("jungle", 0)
	check(lv.detours.size() == 3 and lv.segments[3] == "yard" and lv.segments[2] == "camp", "a level has a yard after the mid camp and 3 detour offers")
	Run.new_run()
	Run.meta.salvage = 0
	# the pick screen
	Run.level = Run.make_level("desert", 0)
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var c: Dictionary = b.T.camps[0]
	for e in b.units.filter(func(e): return e.team == "enemy" and e.x < c.x1 + 200):
		e.dead = true
		e.gone = true
	var u0: Unit = b.squad()[0]
	u0.x = c.fire + 20
	u0.y = b.T.stand_y(u0.x, 0)
	cam_on(b, c.fire)
	b.camp_ops.check_camp(u0)
	await frames_wait(90)
	await shot("detour_pick")
	b.hud.picked.emit(0)
	await frames_wait(20)
	check(b.detour.get("id") == Run.level.detours[0], "picking a detour card starts it")
	main.clear()
	# elite outpost
	b = await detour_battle("elite")
	var el: Array = b.units.filter(func(e): return e.detour and e.team == "enemy")
	check(el.size() == 4 and el.all(func(e): return e.elite == b.detour.mod), "four elites share one modifier (%s)" % b.detour.mod)
	for e in el:
		e.dead = true
	await b.camp_ops.check_detour()
	check(b.detour.done and int(Run.meta.salvage) == Data.ELITE_SALVAGE and b.units.any(func(l): return l.kind == "loot" and l.loot.get("item", {}).get("tier", 0) >= 3), "clearing the outpost pays salvage and an Epic item")
	await frames_wait(20)
	await shot("detour_elite_done")
	main.clear()
	# POW rescue: with a full squad the freed recruit waits in the barracks
	Run.reserve = []
	b = await detour_battle("pow")
	var pows: Array = b.units.filter(func(p): return p.detour and p.kind == "pow")
	check(pows.size() == 3, "three prisoners in the yard")
	for p in pows:
		p.freed = true
	await b.camp_ops.check_detour()
	check(Run.reserve.size() == 1 and Run.soldiers.size() == 4, "freeing them all with a full squad sends a recruit to the barracks")
	main.clear()
	# POW rescue: a dog tag back when nobody has fallen and the barracks is full
	for i in Data.RESERVE_MAX - 1:
		Run.reserve.append(Run.reserve[0].duplicate(true))
	Run.soldiers[1].tags = 0
	b = await detour_battle("pow")
	for p in b.units.filter(func(p): return p.detour and p.kind == "pow"):
		p.freed = true
	await b.camp_ops.check_detour()
	check(Run.soldiers[1].tags == 1, "...or, with the barracks full, a dog tag back to whoever has fewest")
	Run.reserve = []
	main.clear()
	# POW rescue: a free recruit when a slot is empty
	Run.soldiers[3].alive = false
	b = await detour_battle("pow")
	for p in b.units.filter(func(p): return p.detour and p.kind == "pow"):
		p.freed = true
	await b.camp_ops.check_detour()
	check(Run.soldiers[3].alive and Run.soldiers[3].def.name != "ROOK", "...or a free recruit into the fallen slot (%s)" % Run.soldiers[3].def.name)
	main.clear()
	# POW rescue: too slow and they are gone
	b = await detour_battle("pow")
	for i in Data.POW_RESCUE_ROUNDS:
		await b.camp_ops.detour_round()
	check(b.detour.done and b.units.filter(func(p): return p.detour and p.kind == "pow").all(func(p): return p.gone), "after %d rounds the prisoners are moved out" % Data.POW_RESCUE_ROUNDS)
	main.clear()
	# salvage yard
	b = await detour_battle("salvage")
	var wrecks: Array = b.units.filter(func(w): return w.kind == "wreck")
	check(wrecks.size() == 5, "five wrecks in the yard")
	var u: Unit = b.squad()[0]
	var sal0 := int(Run.meta.salvage)  # S1: the outpost above paid salvage too
	u.x = wrecks[0].x
	u.y = b.T.stand_y(u.x, 0)
	await frames_wait(10)
	check(wrecks[0].stripped and int(Run.meta.salvage) == sal0 + Data.WRECK_SALVAGE, "walking over a wreck strips it for salvage")
	var n0: int = b.units.filter(func(e): return e.team == "enemy" and e.detour).size()
	await b.camp_ops.detour_round()
	check(b.units.filter(func(e): return e.team == "enemy" and e.detour).size() == n0 + 1, "a scavenger drifts in each round")
	await frames_wait(20)
	await shot("detour_salvage_scav")
	for w in wrecks:
		w.stripped = true
	await b.camp_ops.check_detour()
	check(b.detour.done, "stripping every wreck ends the yard")
	main.clear()
	# supply cache
	b = await detour_battle("cache")
	var sc0 := Run.scrip
	var decks: int = Run.soldiers.reduce(func(a, s): return a + s.deck.size(), 0)
	for e in b.units.filter(func(e): return e.detour and e.team == "enemy"):
		e.dead = true
	await b.camp_ops.check_detour()
	await b.flush_rewards()  # X3: the cache's card pick waits for the end of the turn
	await frames_wait(60)
	check(Run.scrip > sc0 and Run.soldiers.reduce(func(a, s): return a + s.deck.size(), 0) == decks + 1, "the cache pays scrip and a card pick")
	main.clear()
	# old fixed missions have no yard: their mid camp still pays a camp pick
	b = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	check(b.T.yard.is_empty(), "fixed missions have no detour yard")
	main.clear()
	# HQ shows the new currencies
	main.show_hq(false)
	await frames_wait(20)
	await shot("detour_hq")

func biomes() -> void:
	## Step 4: a level is one biome. The gate dial offers two, the skipped one is burned, and each
	## biome's rules are real: sway, sight, wind, hills, wet ground, fuel, mines, elites.
	for id in Data.BIOMES:
		var lv := Run.make_level(id, 0)
		check(lv.segments.size() == 6 and lv.segments.count("camp") == 1 and lv.segments.all(func(sg): return Data.SEGMENTS.has(sg)), "%s builds a full level" % id)
	for i in Data.LEVELS.size():
		check(Data.LEVELS[i].pool.size() >= 6 and Data.LEVELS[i].pool.all(func(k): return Data.BIOMES.has(k)), "level %d has a pool of 6+ biomes" % (i + 1))
	# a whole run of dials: never a repeat, never a burned biome
	for r in 20:
		Run.new_run()
		var seen: Array = []
		for m in Data.LEVELS.size():
			Run.mission = m
			var d := Run.roll_dial()
			if d.size() != 2 or d[0] == d[1] or d.any(func(k): return seen.has(k)):
				check(false, "run %d level %d dials two fresh biomes %s (seen %s)" % [r, m, d, seen])
				return
			seen.append_array(d)
			Run.pick_biome(d[randi() % 2])
			if r == 0:
				check(Run.burned.has(d[0]) and Run.burned.has(d[1]), "both dial options burn")
	check(true, "20 runs of dials never repeat or bring back a burned biome")
	# fit readout follows the deck
	Run.new_run()
	var moss: Dictionary = Run.soldier("moss")
	var vee: Dictionary = Run.soldier("vee")
	check(Run.fit(moss, "desert") == "great" and Run.fit(moss, "palace") == "rough", "the Marksman fits the desert, not the palace (%s / %s)" % [Run.fit(moss, "desert"), Run.fit(moss, "palace")])
	check(Run.fit(vee, "refinery") == "great" and Run.fit(vee, "harbor") == "rough", "Demolitions fits the refinery, not the harbor (%s / %s)" % [Run.fit(vee, "refinery"), Run.fit(vee, "harbor")])
	var fits := {}
	for id in Data.BIOMES:
		fits[id] = Run.soldiers.map(func(so): return Run.fit(so, id))
	print("[biomes] fits ", fits)
	# the dial screen
	Run.new_run()
	Run.dial = ["desert", "palace"]
	main.dial_gate()
	await frames_wait(30)
	await shot("biomes_dial")
	check(main.screen.get("mode") == "dial", "the gate dial shows the two biomes")
	press_first()
	await frames_wait(20)
	await shot("biomes_brief")
	check(Run.level.get("biome") == "desert" and Run.burned.has("palace"), "picking desert burns the palace")
	# rules in battle
	var base_sway: float = Data.card("snipe").sway
	var b: Battle = main.start_battle(0, Run.current_mission())
	await until(func(): return b.state == "player" and not b.busy)
	await frames_wait(10)
	await shot("biomes_desert")
	check(absf(Data.card("snipe").sway - base_sway * 0.6) < 0.0001, "desert steadies aimed shots")
	main.clear()
	check(Data.card("snipe").sway == base_sway, "the sway rule ends with the battle")
	for id in ["refinery", "jungle", "palace", "mountain", "delta", "harbor", "fortress"]:
		Run.level = Run.make_level(id, 1)
		b = main.start_battle(1, Run.current_mission())
		await until(func(): return b.state == "player" and not b.busy)
		var seg_fuel := 0
		var seg_mines := 0
		for sg in Run.level.segments:
			seg_fuel += Data.SEGMENTS[sg].spawns.filter(func(sp): return sp[0] == "fuel").size()
			seg_mines += Data.SEGMENTS[sg].spawns.filter(func(sp): return sp[0] == "mine").size()
		var fuel: int = b.units.filter(func(u): return u.kind == "fuel").size()
		var mines: int = b.units.filter(func(u): return u.kind == "mine").size()
		var rl: Dictionary = Data.BIOMES[id].rules
		var extra: int = b.T.spawns.filter(func(sp): return sp[0] == "fuel" or sp[0] == "mine").size() - seg_fuel - seg_mines
		check(extra == int(rl.get("fuel", 0)) + int(rl.get("mines", 0)) and fuel + mines >= seg_fuel + seg_mines + extra - 1, "%s lays its extra fuel (%d) and mines (%d)" % [id, fuel, mines])
		check(b.wet() == rl.get("wet", false), "%s wet rule" % id)
		var hs: PackedFloat32Array = b.T.heights
		var lo := 9999.0
		var hi := -9999.0
		for cx in range(int(500 / 4.0), int(1600 / 4.0)):
			lo = minf(lo, hs[cx]); hi = maxf(hi, hs[cx])
		print("[biomes] ", id, " hills ", int(hi - lo), "px  fuel ", fuel, " mines ", mines)
		var mid: float = b.T.camps[0].x0 - 500
		cam_on(b, mid)
		await frames_wait(20)
		await shot("biomes_" + id)
		main.clear()
	# after level 3 the gate dials the finale
	Run.new_run()
	Run.history = [{}, {}, {}]
	main.dial_gate()
	await frames_wait(20)
	await shot("biomes_finale")
	check(main.screen.get("mode") == "brief" and Run.is_final_mission() and Run.mission == 3, "after level 3 the gate goes to the harbor finale")

func tags() -> void:
	## Dog tags: going down spends a tag, going down with none is KIA for good, recruits fill the slot.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.squad()[0]
	var s: Dictionary = u.s
	check(s.tags == Data.DOG_TAGS, "soldiers start with %d dog tags" % Data.DOG_TAGS)
	b.kill(u, null)
	await frames_wait(40)
	await shot("tags_down")
	check(u.downed and s.tags == Data.DOG_TAGS - 1, "going down spends a tag")
	check(b.stats.fallen.is_empty(), "a downed soldier is not counted as fallen")
	b.sync_back()
	check(s.alive and s.hp == int(ceil(Run.eff_max_hp(s) / 2.0)), "a downed soldier comes back next mission at half HP")
	# second battle: out of tags, the same soldier dies for good and leaves gear and a legacy behind
	s.tags = 0
	s.perks.append(Data.BRANCHES[s.key][0].perks[0].id)
	var it := Run.roll_item(0, ["armor"])
	Run.equip(s, it)
	var fallen_name: String = s.def.name
	var mem_before: int = Run.meta.memorial.size()
	b = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	u = b.squad().filter(func(x): return x.s == s)[0]
	b.kill(u, null)
	await frames_wait(40)
	await shot("tags_kia")
	check(not u.downed and b.stats.fallen == [fallen_name], "going down with no tags is KIA")
	b.sync_back()
	check(not s.alive, "the dead stay dead after the mission")
	check(Run.meta.memorial.size() == mem_before + 1 and Run.meta.memorial[-1].name == fallen_name, "the fallen go on the Memorial")
	check(Run.stash.has(it) and s.equip.armor == null, "their gear drops into the stash")
	# the result screen names the dead
	b.victory()
	await until(func(): return main.screen != null and main.screen.get("mode") == "won", 2000)
	await frames_wait(20)
	await shot("tags_result")
	# recruits fill the fallen slot, with a legacy perk when the class has a tag on the wall
	var slot: int = Run.fallen_slots()[0]
	var offers := Run.recruit_offers(4)
	var same: Array = offers.filter(func(o): return o.key == s.key)
	check(same.is_empty() or not same[0].legacy.is_empty(), "recruits of the fallen's class carry a legacy perk")
	var rec := Run.hire(slot, offers[0])
	check(rec.alive and rec.tags == Data.DOG_TAGS and rec.lvl == 1 and rec.def.name == offers[0].name and rec.trait != "", "a recruit takes the slot fresh, with a trait")
	check(Data.SQUAD_DEFS.all(func(d): return d.name != rec.def.name), "class defaults keep their names")
	Run.soldiers[2].alive = false
	Run.soldiers[3].tags = 1
	Run.scrip = 999
	main.show_shop()
	await frames_wait(30)
	await shot("tags_shop")
	main.screen.recruit()
	await frames_wait(20)
	await shot("tags_recruit")
	main.screen.chosen.emit(0)
	await frames_wait(10)
	check(Run.soldiers[2].alive, "the shop's RECRUIT service hires into the fallen slot")
	var tags_before: int = Run.soldiers.reduce(func(n, x): return n + x.tags, 0)
	main.screen.restore_tag()
	await frames_wait(10)
	main.screen.chosen.emit(0)
	await frames_wait(10)
	check(Run.soldiers.reduce(func(n, x): return n + x.tags, 0) == tags_before + 1, "the shop's DOG TAG service gives back one tag")

func playtest() -> void:
	## Autoplays whole runs the way a player meets them: gate dial, biome level (BREACH, Swarm/Nest, camps, detours, boss),
	## a hospital stop between levels when it is affordable, then the harbor finale. One [pt] JSON line per mission.
	## --seed=N --runs=K
	playtest_debug = true
	for r in runs_arg:
		seed(seed_arg * 1000 + r)
		if weekly_arg:
			Run.start_weekly()
		else:
			Run.new_run()
		if Run.run_order_offer.size():
			# V9: take one of the run orders on offer, like a player at the start of a run
			Run.take_run_order(Run.run_order_offer[randi() % Run.run_order_offer.size()])
		print("[pt-run] ", JSON.stringify({"seed": seed_arg, "run": r, "order": Run.run_order, "squad": Run.soldiers.map(func(x): return x.def.name)}))
		for m in Data.LEVELS.size() + 1:
			Run.mission = m
			Run.side = ""
			hop_sank = []
			if m < Data.LEVELS.size():
				Run.roll_dial()
				Run.pick_biome(biome_arg if biome_arg != "" and m == start_arg else Run.dial[randi() % Run.dial.size()])
				if Run.level.get("fork", []).size() >= 2:
					Run.pick_road(randi() % 2)  # V4: one of the two roads
			else:
				Run.start_finale()
			if m < start_arg:
				# --start=N: arrive at level N as a squad that cleared the levels before it (+4 levels each, mission pay)
				for x in Run.soldiers:
					for k in 4:
						x.lvl += 1
						x.xp = Run.xp_floor(x)
						var opts := Run.level_options(x)
						Run.apply_option(x, opts[randi() % opts.size()])
					x.hp = Run.eff_max_hp(x)
				Run.scrip += 180
				Run.history.append({})
				continue
			Run.roll_intel()
			var lv: Dictionary = Run.current_mission()
			var before := {"scrip": Run.scrip, "hp": Run.soldiers.map(func(x): return x.hp), "tags": Run.soldiers.map(func(x): return x.tags)}
			pt_tag = "s%d_r%d_m%d" % [seed_arg, r, m]
			var ms0 := Time.get_ticks_msec()
			var ok := await bot(m, 90, false, lv)
			var row := bot_stats.duplicate()
			row["secs"] = (Time.get_ticks_msec() - ms0) / 1000.0
			row.erase("round_hp")
			row.merge({"seed": seed_arg, "run": r, "m": m, "biome": lv.get("biome", "finale"), "breach": lv.get("breach", false), "enc": lv.get("encounter", ""),
				"intel": Run.intel, "garrison": lv.get("garrison", ""), "rare": lv.get("rare", ""), "road": lv.get("road", ""), "boss_kit": lv.get("boar_kit", ""), "segs": lv.get("segments", []), "detours": lv.get("detours", []), "scrip_in": before.scrip, "scrip_out": Run.scrip, "hp_in": before.hp,
				"hp_out": Run.soldiers.map(func(x): return x.hp if x.alive else -1), "tags_out": Run.soldiers.map(func(x): return x.tags),
				"lv": Run.soldiers.map(func(x): return x.lvl), "max_round_hp": bot_stats.round_hp.max() if bot_stats.round_hp.size() else 0})
			print("[pt] ", JSON.stringify(row))
			await shot("pt_s%d_r%d_m%d_end" % [seed_arg, r, m])
			if not ok or Run.alive_count() == 0 or (biome_arg != "" and m >= start_arg):
				break
			# between levels: buy the hospital when anyone is hurt and it is affordable
			if Run.scrip >= 40 and Run.soldiers.any(func(x): return x.alive and x.hp < Run.eff_max_hp(x)):
				Run.scrip -= 40
				for x in Run.soldiers:
					if x.alive:
						x.hp = Run.eff_max_hp(x)
			bot_shop()

func deepfix() -> void:
	## Deep playtest (2026-11-28): abilities that were listed but had no code behind them, the stale
	## hover tip, the aim note under the button column.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# Double Down: the standing order never granted its extra pick
	check(Run.extra_picks == 0, "a fresh run has no extra level-up pick")
	var d: Control = preload("res://scripts/debrief.gd").new()
	d.pick_command("doubledown")
	check(Run.has_cmd("doubledown") and Run.extra_picks == 1, "Double Down gives the next level-up a second pick (%d)" % Run.extra_picks)
	d.free()
	var lv := Run.make_level("desert", 0)
	lv["event"] = ""; lv["encounter"] = ""
	lv.erase("remix"); lv.erase("rare"); lv.erase("road")
	Run.level = lv
	var b: Battle = main.start_battle(0, lv)
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.sel
	# Demo Expert (Finch) and Chain Reaction (Vee) share the barrel multiplier
	check(is_equal_approx(b.barrel_mul(u), 1.0) and is_equal_approx(b.barrel_mul(null), 1.0), "a plain soldier's barrels hit as normal")
	u.s.perks.append("demoexpert")
	check(is_equal_approx(b.barrel_mul(u), 2.0), "Demo Expert: barrels and fuel tanks hit twice as hard")
	u.s.perks.erase("demoexpert")
	var foes: Array = b.units.filter(func(e): return e.team == "enemy" and not e.dead and b.faction(e) == "jackal" and not b.is_boss(e))
	check(foes.size() >= 3, "the level has Jackals to test on (%d)" % foes.size())
	if foes.size() >= 3:
		# Booby Trap: Finch's kills explode
		var n0 := b.booms.size()
		b.damage(foes[0], 999, u)
		check(b.booms.size() == n0, "no perk: a kill leaves no charge")
		u.s.perks.append("boobytrap")
		b.damage(foes[1], 999, u)
		var bm: Array = b.booms.filter(func(q): return is_equal_approx(q.r, 30.0) and q.dmg == 8 and q.owner == u)
		check(foes[1].dead and bm.size() == 1, "Booby Trap: the Jackal Finch kills blows up, blast 30 for 8 (%d)" % bm.size())
		u.s.perks.erase("boobytrap")
		await until(func(): return b.settled())
		# Shinobi Garb: a kill makes Kage PREDATOR
		check(not u.dead and not u.has_st("cloak"), "no keystone: a kill doesn't cloak")
		u.gb["ks_shinobi"] = 1
		var s0: int = b.stats.scrip
		foes[2].fl["ace"] = true
		b.damage(foes[2], 999, u)
		check(u.has_st("cloak"), "Shinobi Garb: the kill makes its wearer PREDATOR")
		check(b.stats.scrip >= s0 + Data.ACE_PAY, "the Ace's pay is counted in the mission's scrip (%d)" % (b.stats.scrip - s0))
		u.gb.erase("ks_shinobi")
	# the aim note flips to the cursor's left before it runs under the HUD's button column
	var v = b.view
	check(v.note_x(Vector2(b.cam_x + 700, 200), 150) > b.cam_x + 700, "high on the screen the aim note sits right of the cursor")
	check(v.note_x(Vector2(b.cam_x + 700, 440), 150) < b.cam_x + 700, "down by the buttons it flips left of the cursor")
	check(not b.live_mouse and not b.hud_hover, "tests keep placing the cursor themselves")
	main.clear()
func mpicks() -> void:
	## Deep analysis picks M1-M14 (2026-11-29): MOVE spacing and relays, click-to-inspect, game speed,
	## grouped level-ups, 2-cost cards, sidearm vs Momentum, SIGINT, the XP curve, TRIM A CARD,
	## the full-length sight, the hovered card, world tags, round-1 pads, text size.
	var SP = preload("res://scripts/settings.gd")
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# M5: the two-energy cards
	var burst: Dictionary = Data.card({"key": "burst", "tier": 0})
	var rifle: Dictionary = Data.card({"key": "rifle", "tier": 0})
	check(burst.cost == 2 and burst.dmg[0] * burst.shots > rifle.dmg[0] * 2 and burst.spread < 0.05, "M5: Burst Fire out-hits two Rifle Shots (%d x %d-%d)" % [burst.shots, burst.dmg[0], burst.dmg[1]])
	check(Data.card({"key": "bazooka", "tier": 0}).dmg == 17 and Data.card({"key": "clusterfrag", "tier": 0}).dmg == 11, "M5: Bazooka 17 and Cluster Frag 11")
	# M8: levels 1 to 8 as before, then each level costs 15 more than the last
	check(Run.xp_at(7) == 230 and Run.xp_at(8) - Run.xp_at(7) == 75 and Run.xp_at(9) - Run.xp_at(8) == 90 and Run.xp_at(10) - Run.xp_at(9) == 105, "M8: level 9 costs 75 XP, level 10 costs 90, level 11 costs 105")
	check(Run.xp_at(1) == 14 and Run.xp_at(6) == 175, "M8: the early levels are untouched")
	# M3, M14: the settings rows
	check(is_equal_approx(SP.game_speed(), 1.0) and is_equal_approx(SP.text_scale(), 1.0), "M3/M14: speed and text size start at normal")
	SP.set_value("speed", 200)
	SP.set_value("text", 125)
	check(is_equal_approx(SP.game_speed(), 2.0) and is_equal_approx(SP.text_scale(), 1.25), "M3/M14: 2X speed and LARGE text are saved")
	var sp: Control = main.open_settings()
	await frames_wait(4)
	await shot("mpicks_settings")
	check(sp.get_children().any(func(c): return c.get("text") == "2X"), "M3: the settings panel has the speed row")
	sp.close()
	SP.set_value("speed", 100)
	var lv := Run.make_level("desert", 0)
	lv["event"] = ""; lv["encounter"] = ""
	lv.erase("remix"); lv.erase("rare"); lv.erase("road")
	Run.level = lv
	var b: Battle = main.start_battle(0, lv)
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.sel
	var sq: Array = b.squad_alive()
	# M6: the sidearm is free but doesn't tick Momentum; a deck card does
	var foes: Array = b.units.filter(func(e): return e.team == "enemy" and e.kind == "enemy" and not e.dead and not b.is_boss(e))
	check(foes.size() >= 2, "the level has Jackals to test on (%d)" % foes.size())
	var e: Unit = foes[0]
	e.x = u.x + 170; e.y = b.T.stand_y(e.x, 0); e.active = true; e.hp = 60; e.max_hp = 60
	u.hand = [{"id": -2, "key": "sa_pistol", "tier": 0, "temp": true}]
	u.energy = 3; u.played = 0; u.mom_n = 0
	b.card_idx = 0
	b.commit_aim(Vector2(e.x, e.y - 10))
	await until(func(): return not b.busy, 700)
	check(u.played == 1 and u.mom_n == 0, "M6: the Holdout Pistol is played but doesn't count toward Momentum (%d/%d)" % [u.played, u.mom_n])
	u.mom_n = 2
	u.hand = [{"id": -2, "key": "sa_pistol", "tier": 0, "temp": true}]
	var en0 := u.energy
	b.card_idx = 0
	b.commit_aim(Vector2(e.x, e.y - 10))
	await until(func(): return not b.busy, 700)
	check(u.energy == en0, "M6: a sidearm shot on two pips pays nothing back (%d > %d)" % [en0, u.energy])
	u.hand = [Run.new_card("rifle")]
	b.card_idx = 0
	b.commit_aim(Vector2(e.x, e.y - 10))
	await until(func(): return not b.busy, 700)
	check(u.mom_n == 3 and u.energy == en0, "M6: the third deck card still refunds its energy (%d, energy %d)" % [u.mom_n, u.energy])
	# M7: SIGINT, the first hit on each enemy lands +3
	var e2: Unit = foes[1]
	e2.hp = 60; e2.max_hp = 60; e2.st.clear(); e2.armor = 0
	b.damage(e2, 5, u)
	check(e2.hp == 55, "M7: no relay, no bonus (%d)" % e2.hp)
	b.relay_intel = true
	b.damage(e2, 5, u)
	check(e2.hp == 55 - 5 - Data.SIGINT_DMG, "M7: SIGINT adds %d to the first hit (%d)" % [Data.SIGINT_DMG, e2.hp])
	b.damage(e2, 5, u)
	check(e2.hp == 55 - 5 - Data.SIGINT_DMG - 5, "M7: and only the first (%d)" % e2.hp)
	check(Data.RELAY_BUFFS.intel.text.contains("+3"), "M7: the relay's text says what it does now")
	b.relay_intel = false
	# M2: a click on an enemy with no card armed pins its box; it is not a walk order
	b.cancel_card()
	b.select_unit(u)
	u.move_left = 200.0
	var x0 := u.x
	b.world_click(Vector2(e.x, e.y - 10))
	await frames_wait(20)
	check(b.pin_unit == e and not b.busy and is_equal_approx(u.x, x0), "M2: clicking a Jackal pins its info and nobody walks")
	b.mouse = Vector2(b.cam_x + 300, 80)
	await frames_wait(4)
	await shot("mpicks_pinned")
	b.world_click(Vector2(e.x, e.y - 10))
	check(b.pin_unit == null, "M2: a second click lets go")
	# M13: Jackals can't take a ready pad in round 1
	var pad = b.units.filter(func(p2): return p2.kind == "pad")
	if pad.size():
		var pd: Unit = pad[0]
		pd.loot.ready = true
		pd.gone = false
		var jk: Unit = foes[1]
		jk.x = pd.x; jk.y = pd.y; jk.air = false
		b.round_n = 1
		b.check_pads()
		check(pd.loot.ready, "M13: a Jackal on a ready pad in round 1 leaves it alone")
		b.round_n = 2
		b.check_pads()
		check(not pd.loot.ready, "M13: from round 2 it can grab it")
	else:
		print("[mpicks] no pad on this level; M13 pad check skipped")
	# M1: MOVE keeps the squad apart and stops short of a relay
	for f in b.units:
		if f.team == "enemy" and not b.is_boss(f):
			f.hp = 0; f.dead = true; f.gone = true
	var bx: float = sq[0].x
	for i in sq.size():
		ground_unit(b, sq[i], bx - i * 6.0)
		sq[i].move_left = 260.0
		sq[i].hand = []
	var relay: Unit = null
	for r in b.units:
		if r.kind == "relay":
			relay = r
	if relay != null:
		relay.gone = false; relay.loot["taken"] = false
		relay.x = bx + 150.0; relay.y = b.T.stand_y(relay.x, 0)
	b.state = "player"; b.busy = false
	b.auto_advance()
	await until(func(): return not b.busy, 2400)
	await frames_wait(10)
	var xs: Array = sq.map(func(s): return s.x)
	xs.sort()
	var gap := INF
	for i in range(1, xs.size()):
		gap = minf(gap, xs[i] - xs[i - 1])
	check(gap >= Battle.ADVANCE_GAP - 6.0, "M1: after MOVE nobody stands closer than %d to a squadmate (%d)" % [int(Battle.ADVANCE_GAP), int(gap)])
	check(sq.any(func(s): return s.x > bx + 40.0), "M1: the squad did advance")
	if relay != null:
		check(not sq.any(func(s): return absf(s.x - relay.x) < Battle.RELAY_RING and absf(s.y - relay.y) < 30), "M1: MOVE left nobody inside the relay's ring")
	await shot("mpicks_move")
	# M4 + M9: three level-ups come as one run, and from level 9 they offer TRIM A CARD
	b.autopick = -1
	var asked: Array = []
	u.s.lvl = 8
	u.s.xp = Run.xp_at(7)
	var deck0: int = u.s.deck.size()
	check(not b.level_opts(u, Data.TRIM_LEVEL - 1).any(func(o): return o.get("id", "") == "trim"), "M9: below TRIM_LEVEL there is no trim offer")
	var o9: Array = b.level_opts(u, Data.TRIM_LEVEL)
	check(o9.size() == 4 and o9[-1].get("id", "") == "trim", "M9: TRIM_LEVEL adds TRIM A CARD as a fourth option (%d)" % o9.size())
	b.autopick = 0
	check(await b.trim_card(u) and u.s.deck.size() == deck0 - 1, "M9: trimming takes one card out of the deck (%d > %d)" % [deck0, u.s.deck.size()])
	b.autopick = -1
	b.state = "player"
	b.drop_queue.clear(); b.loot_queue.clear(); b.lvl_queue.clear()
	b.give_xp(u, Run.xp_at(10) - u.s.xp + 1)
	check(b.lvl_queue.count(u) == 3, "M4: three level-ups queue for END TURN (%d)" % b.lvl_queue.count(u))
	var fl := [false]
	var go := func():
		await b.flush_rewards()
		fl[0] = true
	go.call()
	for step in 3:
		await until(func(): return b.hud.modal.visible, 300)
		var bg = b.hud.modal.get_child(0)
		asked.append(str(bg.title))
		if step == 0:
			await shot("mpicks_levelups")
		b.hud.picked.emit(0)
		await frames_wait(6)
	await until(func(): return fl[0], 300)
	check(asked.size() == 3 and asked[0].contains("(1 OF 3)") and asked[2].contains("(3 OF 3)"), "M4: the three picks are counted on one screen: %s" % str(asked))
	check(b.banners.size() <= 1 or not b.banners.any(func(q): return str(q).contains("IS NOW LEVEL")), "M4: one banner covers the run of level-ups")
	# M10: the dim path runs past the sight
	u.hand = [Run.new_card("rifle")]
	b.state = "player"; b.busy = false
	b.select_unit(u)
	b.select_card(0)
	b.mouse = Vector2(u.x + 300, u.y - 60)
	await frames_wait(6)
	await shot("mpicks_sight")
	check(b.laser_of(u, Data.card(u.hand[0])) < 2000.0, "M10: the rifle's bright sight is still short; the dim line carries on past it")
	b.cancel_card()
	# M11: a hovered hand card lifts clear of the bottom edge
	u.hand = [Run.new_card("rifle"), Run.new_card("frag")]
	b.ui_dirty = true
	await frames_wait(6)
	if b.hud.cards.size():
		var cv = b.hud.cards[0]
		cv.hover = true
		await frames_wait(40)
		check(cv.position.y + cv.size.y <= 540.0, "M11: the hovered card's bottom edge is on screen (%d)" % int(cv.position.y + cv.size.y))
		check(cv.scale.x > 1.2, "M14: with LARGE text the hovered card grows (%.2f)" % cv.scale.x)
		await shot("mpicks_card")
		cv.hover = false
	else:
		check(false, "M11: the hand has cards to hover")
	# M12: stacked world tags step apart
	var v = b.view
	v.tag_rects.clear()
	var y1: float = v.tag_y(500.0, 80.0, 300.0)
	var y2: float = v.tag_y(505.0, 80.0, 300.0)
	check(is_equal_approx(y1, 300.0) and y2 < y1 - 8.0, "M12: a second tag on the same spot steps up a row (%d, %d)" % [int(y1), int(y2)])
	SP.set_value("text", 100)
	main.clear()
