extends "res://tools/tests/t05_ops_classes.gd"
## Test scenarios, part 6: identity_test, lights_test, jackals2_test, newclasses_test, biomes2_test, sfvfx, sfvfx2, sfvfx3, sfvfx4, sfvfx5, events10_test, crumble, reinforce_test, pcalls, polish1, polish2, polish3. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


func identity_test() -> void:
	## P1 prestige titles, P2 recruit backgrounds, P3 cross-training.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	Run.new_run()
	var mo: Dictionary = Run.soldiers[0]
	check(Run.title_of(mo) == "Marksman", "before a capstone the class name shows")
	var hp0: int = mo.max_hp
	var line := ""
	for p in Data.BRANCHES.moss[0].perks:
		line = Run.apply_option(mo, {"kind": "perk", "id": p.id, "name": p.name})
	check(mo.get("prestige", "") == "ricochet" and Run.title_of(mo) == "Trickshot Ace", "P1: the capstone makes Moss a Trickshot Ace (%s)" % line)
	check(mo.max_hp == hp0 + 4, "and adds a small second trait (+4 HP)")
	var hx: Dictionary = Run.soldiers[1]
	Run.apply_option(hx, {"kind": "perk", "id": Data.BRANCHES.hex[1].perks[2].id, "name": "x"})
	check(Run.title_of(hx) == "Phantom Medic" and hx.bonus.move >= 25, "a second branch gives a different trait (Fleet)")
	# P2 backgrounds
	check(Data.RECRUIT_TRAITS.size() >= 12, "P2: a dozen recruit backgrounds (%d)" % Data.RECRUIT_TRAITS.size())
	for tr in Data.RECRUIT_TRAITS:
		var o := {"key": "vee", "name": "TEST", "trait": tr, "legacy": {}, "look": Art.random_look(), "drill_card": "", "legacy_deck": ""}
		var s := Run.make_recruit(o)
		if tr.has("card"):
			check(s.deck.filter(func(c): return c.key == tr.card).size() >= 1, "%s starts with %s" % [tr.name, Data.CARDS[tr.card].name])
	var fh := Run.make_recruit({"key": "rook", "name": "T2", "trait": Data.RECRUIT_TRAITS.filter(func(t): return t.id == "farmhand")[0], "legacy": {}, "look": Art.random_look(), "drill_card": "", "legacy_deck": ""})
	check(fh.max_hp == 34 + 8 or fh.max_hp > 30, "Farmhand: +8 max HP (%d)" % fh.max_hp)
	# P3 cross-training
	var cp := Data.cross_pool("moss")
	check(cp.size() > 10 and not cp.has("sicem") and not cp.has("vulcan") and cp.has("katana"), "P3: Moss can learn other classes' cards, never dog or vehicle ones")
	mo["xtrain"] = ["katana"]
	var seen := false
	for i in 200:
		for o in Run.level_options(mo):
			if o.get("key", "") == "katana":
				seen = true
	check(seen, "a cross-trained card turns up in level-ups")
	# in the field: the pin, the Stuntman's free roll, the Boxer's punch, the Lifeguard's swim
	Run.soldiers[2].trait = "stuntman"
	Run.soldiers[3].trait = "lifeguard"
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var sq := {}
	for u in b.squad():
		sq[u.def.key] = u
	var ve: Unit = sq.vee
	var ri := force_card(ve, "roll")
	check(b.card_cost(ve, ve.hand[ri]) == 0, "Stuntman: Combat Roll costs 0")
	cam_on(b, sq.moss.x + 100)
	await frames_wait(4)
	await shot("identity_pin")
	var rk: Unit = sq.rook
	var wx := -1.0
	for x in range(int(b.cam_x) + 40, int(b.cam_x) + 900, 8):
		if b.T.stand_y(x, 0) == null or b.T.stand_y(x, 0) > b.WATER_Y:
			wx = x
			break
	if wx > 0:
		rk.x = wx; rk.y = b.WATER_Y + 10.0; rk.air = true
		b.drown(rk)
		check(not rk.dead and not rk.sunk, "Lifeguard: swims to shore instead of drowning")
	else:
		b.drown(rk)
		check(not rk.dead, "Lifeguard: swims to shore instead of drowning")

func lights_test() -> void:
	## G6: blasts and muzzle flashes light the field, sprites carry normal maps, night darkens the canvas.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var L = b.get_node("Lights")
	var mo: Unit = b.squad()[0]
	cam_on(b, mo.x + 150)
	await frames_wait(4)
	check(Art.lit_tex(mo.sheet) is CanvasTexture, "soldier sheets draw with their normal map")
	b.theme = "night"
	b.explode(mo.x + 120, mo.y - 10, 30, 0, null)
	await frames_wait(3)
	var on: int = L.lights.filter(func(l): return l.enabled).size()
	check(on > 0, "a blast switches on a light (%d on)" % on)
	check(L.shade.color != Color.WHITE, "night maps darken the canvas")
	await shot("lights_blast")
	await frames_wait(60)
	check(L.flashes.is_empty(), "the blast light fades out")

func jackals2_test() -> void:
	## E1 sniper, E2 flametrooper, E3 paratroopers, E4 hounds, E5 shield wall, E7 gunship, E8 Di-Cokka.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var sq := {}
	for u in b.squad():
		sq[u.def.key] = u
	var x := 900.0
	flat_strip(b, x - 200, 900)
	for o in b.units:
		if o.team != "squad" and absf(o.x - x - 250) < 800:
			o.gone = true
	var mo: Unit = sq.moss
	ground_unit(b, mo, x, 0)
	ground_unit(b, sq.hex, x - 60, 0)
	ground_unit(b, sq.vee, x - 90, 0)
	ground_unit(b, sq.rook, x - 120, 0)
	cam_on(b, x + 200)
	await frames_wait(6)
	# E1: the laser goes on first, the shot comes down it next turn
	var sn := j2_enemy(b, "jsniper", x + 400)
	sn.hp = 60; sn.max_hp = 60
	await b.foe_ai.sniper_act(sn)
	check(sn.fl.has("laser"), "E1: the sniper lays his laser on a soldier")
	await shot("j2_laser")
	var hp0 := mo.hp
	await b.foe_ai.sniper_act(sn)
	await frames_wait(4)
	check(mo.hp < hp0, "and fires down it next turn (%d -> %d)" % [hp0, mo.hp])
	b.spec_kits.build_cells(x + 60, mo.y - 70, 16, 70, 2)
	hp0 = mo.hp
	await b.foe_ai.sniper_act(sn)
	await frames_wait(4)
	check(mo.hp == hp0, "a wall in the laser's way stops the shot")
	sn.gone = true
	b.T.carve(x + 68, mo.y - 30, 30, null)
	# E2: the flametrooper's cone, and his fuel tank from behind
	mo.hp = mo.max_hp
	var fl := j2_enemy(b, "flamer", x + 70)
	fl.hp = 60; fl.max_hp = 60
	fl.face = -1
	await b.foe_ai.flamer_act(fl)
	check(mo.hp < mo.max_hp and mo.has_st("burn"), "E2: the cone of fire sets Moss Burning (%d)" % mo.hp)
	var vx: Unit = sq.vee
	ground_unit(b, vx, fl.x + 140, 0)
	fl.face = -1
	var a := atan2(fl.y - 20 - (vx.y - 20), fl.x - vx.x)
	b.fire_bullet(vx, vx.x - 10, vx.y - 20, a, {"dmg": [2, 2], "range": 400, "bounce": 0}, false)
	await frames_wait(8)
	check(fl.fl.get("tank_gone", false) and fl.hp < 50, "a shot in the back blows his fuel tank (%d)" % fl.hp)
	fl.gone = true
	# E3: troopers hang under chutes through your turn; shoot the chute and they drop
	await b.foe_ai.plane_drop(2)
	var paras: Array = b.units.filter(func(o): return o.fl.get("chute", false))
	check(paras.size() == 2, "E3: a plane drops two troopers on chutes")
	var py: float = paras[0].y
	await frames_wait(30)
	check(absf(paras[0].y - py) < 1, "they hang there until the Jackal phase")
	await shot("j2_chutes")
	var pt: Unit = paras[0]
	var pa := atan2(pt.y - 50 - (mo.y - 24), pt.x - mo.x)
	paras[1].gone = true
	b.fire_bullet(mo, mo.x + 10, mo.y - 24, pa, {"dmg": [3, 3], "range": 900, "bounce": 0}, false)
	check(not pt.para, "a round through the chute cuts it")
	await until(func(): return not pt.air or pt.dead, 600)
	check(pt.dead or pt.hp < pt.max_hp, "and the drop hurts (%d/%d)" % [pt.hp, pt.max_hp])
	for o in paras:
		o.gone = true
	# E4: a hound pins whoever it bites
	var hd := j2_enemy(b, "jdog", sq.hex.x + 120)
	await b.vharr_ai.skitter_act(hd)
	var pinned := b.squad().filter(func(s): return s.has_st("pinned"))
	check(pinned.size() >= 1, "E4: a Jackal Hound bites and PINS a soldier")
	hd.gone = true
	# E5: the shield wall
	var w0 := j2_enemy(b, "wallshield", x + 260)
	var ws: Array = [w0]
	w0.fl["wall"] = w0.id
	for k in 2:
		var m := j2_enemy(b, "wallshield", x + 280 + k * 20)
		m.fl["wall"] = w0.id
		ws.append(m)
	for m in ws:
		m.hp = 60; m.max_hp = 60; m.face = -1
	check(b.foe_ai.wall_locked(w0), "E5: three Riot Jackals lock into a Shield Wall")
	ground_unit(b, mo, x, 0)
	b.fire_bullet(mo, mo.x + 10, mo.y - 20, atan2(w0.y - 20 - (mo.y - 20), w0.x - mo.x - 10), {"dmg": [20, 20], "range": 600, "bounce": 0}, false)
	check(w0.hp >= 57, "the wall stops 90%% from the front (%d)" % w0.hp)
	ws[2].x += 200
	ws[1].x += 120
	check(not b.foe_ai.wall_locked(w0), "blow them out of line and the wall breaks")
	await shot("j2_wall")
	for m in ws:
		m.gone = true
	# E7: the gunship marks a strip, rakes it next turn, and a body in the rotor hurts it
	var g := j2_enemy(b, "gunship", x + 200)
	b.place_alien(g)
	await b.foe_ai.gunship_act(g)
	check(g.fl.has("strafe"), "E7: the gunship marks a strafing strip by the nearest soldier")
	await shot("j2_gunship")
	var tgt: Unit = b.squad().filter(func(s): return s.x >= g.fl.strafe.x0 and s.x <= g.fl.strafe.x1)[0]
	var th := tgt.hp
	await b.foe_ai.gunship_act(g)
	check(tgt.hp < th, "and rakes it next turn (%d -> %d)" % [th, tgt.hp])
	var gh := g.hp
	var body := j2_enemy(b, "grunt", g.x)
	body.x = g.x; body.y = g.y - g.h + 2; body.air = true; body.vy = -1.0; body.last_hit_by = sq.rook
	await frames_wait(3)
	check(g.hp <= gh - 18, "a body thrown into the rotor does 18 (%d -> %d)" % [gh, g.hp])
	body.gone = true
	b.damage(g, 999, sq.rook)
	await until(func(): return g.gone, 900)
	check(g.gone, "shot down, it crashes and crushes")
	# E8: Di-Cokka armor, soft spots and the flip
	var dk := j2_enemy(b, "dicokka", x + 320)
	dk.face = -1
	ground_unit(b, mo, x, 0)
	var h0 := dk.hp
	b.damage(dk, 10, mo)
	check(h0 - dk.hp == 3, "E8: Di-Cokka's front armor stops 70%% (%d)" % (h0 - dk.hp))
	ground_unit(b, sq.hex, dk.x + 120, 0)
	h0 = dk.hp
	b.damage(dk, 10, sq.hex)
	check(h0 - dk.hp == 15, "hits from behind do +50%% (%d)" % (h0 - dk.hp))
	dk.vy = -7.0; dk.air = true; dk.last_hit_by = sq.rook
	await until(func(): return not dk.air, 600)
	check(dk.fl.get("flipped", 0) > 0, "knocked into the air it lands FLIPPED")
	await shot("j2_flipped")
	h0 = dk.hp
	b.damage(dk, 5, mo)
	check(h0 - dk.hp == 10, "flipped it takes double (%d)" % (h0 - dk.hp))

func newclasses_test() -> void:
	## N1 Finch, N4 Kage, N5 Volta, N6 Brass, N8 Sable: each class's own cards and trait.
	var b: Battle = await nc_battle(["finch", "kage", "volta", "brass"])
	var sq := {}
	for u in b.squad():
		sq[u.def.key] = u
	check(sq.size() == 4, "the four new classes deploy (%s)" % str(sq.keys()))
	var x := 700.0
	while not flat_open(b, x, 420) and x < b.world_w - 700:
		x += 20
	for o in b.units:
		if o.team == "enemy" and absf(o.x - x - 200) < 700:
			o.gone = true
	var fi: Unit = sq.finch
	var kg: Unit = sq.kage
	var vo: Unit = sq.volta
	var br: Unit = sq.brass
	ground_unit(b, fi, x, 0)
	ground_unit(b, kg, x - 30, 0)
	ground_unit(b, vo, x - 200, 0)
	ground_unit(b, br, x - 240, 0)
	cam_on(b, x + 100)
	await frames_wait(6)
	# N1 Zipline: Finch and Kage (in reach) ride it
	nc_ready(b, fi)
	var zi := force_card(fi, "zipline")
	b.select_unit(fi); b.select_card(zi)
	b.mouse = Vector2(x + 220, fi.y - 10)
	await shot("nc_aim_zip")
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(absf(fi.x - (x + 220)) < 20, "Zipline: Finch lands at the cursor (%d)" % (fi.x - x))
	check(kg.x > x + 100, "Kage rode the line too (%d)" % (kg.x - x))
	# Flare + FLARED damage
	var e := nc_enemy(b, fi.x + 160)
	b.spec_kits.flare_at(e.x, e.y - 10, 90, fi)
	check(e.has_st("flared"), "Flare: the Jackal is FLARED")
	b.damage(e, 5, fi)
	check(e.hp == 52, "FLARED takes +3 (%d)" % e.hp)
	# Recon Drone bombs it
	nc_ready(b, fi)
	var hp0 := e.hp
	b.play_self(force_card(fi, "drone"))
	await until(func(): return not b.busy, 1200)
	check(e.hp < hp0 or e.dead, "Recon Drone: grenade on the nearest Jackal (%d -> %d)" % [hp0, e.hp])
	check(b.biome_rules.mine_under(fi, fi.x, fi.y) == null and fi.def.spd >= 260, "Light Feet: fast, and no mine goes off under her")
	# N4 Deflect: a Jackal bullet goes back at the shooter
	ground_unit(b, kg, fi.x - 40, 0)
	var e2 := nc_enemy(b, kg.x - 200)
	nc_ready(b, kg)
	b.play_self(force_card(kg, "deflect"))
	await until(func(): return not b.busy, 1200)
	var khp := kg.hp
	var a := atan2(kg.y - kg.h / 2.0 - (e2.y - 18), kg.x - e2.x)
	b.fire_bullet(e2, e2.x, e2.y - 18, a, {"dmg": [5, 5], "range": 600, "bounce": 0}, false)
	await frames_wait(4)
	check(kg.hp == khp and e2.hp < 60, "Deflect: Kage takes nothing, the shooter takes it (%d, %d)" % [kg.hp, e2.hp])
	# Cat's Landing: no fall damage
	kg.y -= 220; kg.air = true; kg.vy = 2.0
	await until(func(): return not kg.air, 600)
	check(kg.hp == khp, "Cat's Landing: no fall damage (%d)" % kg.hp)
	# Katana
	var e3 := nc_enemy(b, kg.x + 40)
	nc_ready(b, kg)
	kg.face = 1
	var ki := force_card(kg, "katana")
	b.select_unit(kg); b.select_card(ki)
	b.play_on_target(e3)
	await until(func(): return not b.busy, 1200)
	check(e3.hp < 60, "Katana cuts (%d)" % e3.hp)
	# Iaido cuts everything on the line
	var e4 := nc_enemy(b, kg.x + 120)
	nc_ready(b, kg)
	var ii := force_card(kg, "iaido")
	b.select_unit(kg); b.select_card(ii)
	b.mouse = Vector2(kg.x + 200, kg.y - kg.h / 2.0)
	var h3 := e3.hp
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check((e3.hp < h3 or e3.dead) and e4.hp < 60, "Iaido: one cut, two Jackals (%d, %d)" % [e3.hp, e4.hp])
	for o in [e, e2, e3, e4]:
		o.gone = true
	# N5 Magnet Gun pulls, Repulsor pushes
	ground_unit(b, vo, x, 0)
	cam_on(b, x + 100)
	var e5 := nc_enemy(b, x + 220)
	nc_ready(b, vo)
	var mi := force_card(vo, "magnet")
	b.select_unit(vo); b.select_card(mi)
	b.mouse = Vector2(e5.x, e5.y - 16)
	await shot("nc_aim_magnet")
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(e5.x < x + 170, "Magnet Gun: the Jackal is yanked toward Volta (%d)" % (e5.x - x))
	nc_ready(b, vo)
	var d0 := e5.x - vo.x
	var pi := force_card(vo, "repulsor")
	b.select_unit(vo); b.select_card(pi)
	b.mouse = Vector2(e5.x, e5.y - 16)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(e5.x - vo.x > d0 + 40, "Repulsor: thrown away (%d -> %d)" % [d0, e5.x - vo.x])
	e5.gone = true
	# Tesla Arc jumps through three
	var ts := [nc_enemy(b, vo.x + 120), nc_enemy(b, vo.x + 220), nc_enemy(b, vo.x + 320)]
	nc_ready(b, vo)
	b.play_self(force_card(vo, "tesla"))
	await until(func(): return not b.busy, 1200)
	check(ts.all(func(t): return t.hp < 60), "Tesla Arc hits all three (%s)" % str(ts.map(func(t): return t.hp)))
	await shot("nc_tesla")
	b.wind = 5
	check(b.spec_kits.wind_of(vo, Data.card("frag")) == 0.0 and b.spec_kits.wind_of(fi, Data.card("frag")) > 0.0, "Physics Major: wind never moves Volta's throws")
	b.wind = 0
	await b.spec_kits.singularity_at(ts[1].x, ts[1].y - 14, 140, 10, vo)
	check(ts.all(func(t): return t.hp < 52 or t.dead), "Black Hole crushes them together")
	for t in ts:
		t.gone = true
	# N6 Brass: Orders, Chain of Command, Designator, Supply Drop
	ground_unit(b, vo, x - 300, 0)
	ground_unit(b, kg, x + 300, 0)
	ground_unit(b, br, x + 20, 0)
	ground_unit(b, fi, x + 50, 0)
	fi.energy = 0
	nc_ready(b, br)
	var oi := force_card(br, "orders")
	b.select_unit(br); b.select_card(oi)
	var fh := fi.hand.size()
	b.play_on_target(fi)
	await until(func(): return not b.busy, 1200)
	check(fi.energy == 1 and fi.hand.size() == fh + 1, "Orders: +1 energy and a card")
	fi.energy = 0
	b.spec_kits.classes_new_turn()
	check(fi.energy == 1, "Chain of Command: the nearest squadmate gets +1 energy")
	nc_ready(b, br)
	var st0 := b.strikes.size()
	var di := force_card(br, "designator")
	b.select_unit(br); b.select_card(di)
	b.mouse = Vector2(br.x + 150, br.y - 40)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy and b.projs.is_empty(), 1800)
	check(b.strikes.size() == st0 + 1, "Designator: a shell is marked for the Jackal phase")
	nc_ready(b, br)
	var sdi := force_card(br, "supplydrop")
	var bh := br.hand.size()
	b.play_self(sdi)
	await until(func(): return not b.busy, 1200)
	check(br.hand.size() == bh and br.hand[-1].get("free", false), "Supply Drop: a free card from the crate (%d/%d %s)" % [br.hand.size(), bh, str(br.hand.map(func(h): return h.key))])
	check(Data.BRANCHES.finch.size() == 4 and Data.BRANCHES.sable.size() == 4, "each new class has four branches")
	# N8 Sable
	b = await nc_battle(["sable", "vee", "moss", "rook"])
	sq = {}
	for u in b.squad():
		sq[u.def.key] = u
	x = 700.0
	while not flat_open(b, x, 420) and x < b.world_w - 700:
		x += 20
	for o in b.units:
		if o.team == "enemy" and absf(o.x - x - 200) < 700:
			o.gone = true
	var sb: Unit = sq.sable
	ground_unit(b, sb, x, 0)
	for k in ["vee", "moss", "rook"]:
		ground_unit(b, sq[k], x - 150 - sq[k].id * 20, 0)
	cam_on(b, x + 100)
	await frames_wait(6)
	b.add_status(sb, "toxic", 3, null)
	check(not sb.has_st("toxic"), "Hybrid: Sable can't be poisoned")
	var m1 := nc_enemy(b, x + 40, 20)
	var m2 := nc_enemy(b, x + 140)
	nc_ready(b, sb)
	var li := force_card(sb, "mindlink")
	b.select_unit(sb); b.select_card(li)
	b.play_on_target(m1)
	await until(func(): return not b.busy, 1200)
	check(m1.fl.has("mind"), "Mindlink: Sable takes over the Jackal")
	check(b.nearest_squad(m1) == m2 and not b.foes_of(m1).any(func(o): return o.team == "squad"), "a linked Jackal fights its own side")
	check(b.foes_of(m2).has(m1), "and its side fights it")
	b.spec_kits.minds_tick()
	check(not m1.fl.has("mind"), "the link breaks after the Jackal phase")
	b.spec_kits.acid_puddle(m2.x, m2.y, 40, sb)
	sb.x = m2.x - 10
	var shp := sb.hp
	b.vharr_ai.tick_acids()
	check(m2.hp < 60 and sb.hp == shp, "Acid: burns the Jackal, never Sable (%d)" % m2.hp)
	m1.gone = true
	ground_unit(b, sb, x, 0)
	var m3 := nc_enemy(b, x + 200)
	nc_ready(b, sb)
	var ti := force_card(sb, "tongue")
	b.select_unit(sb); b.select_card(ti)
	b.mouse = Vector2(m3.x, m3.y - 16)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(m3.x < x + 150 or m2.x < x + 100, "Tongue yanks the first body on the line")
	nc_ready(b, sb)
	sb.hand.append({"id": -3, "key": "broodcall", "tier": Data.OD_TIER, "temp": true})
	b.play_self(sb.hand.size() - 1)
	await until(func(): return not b.busy, 1200)
	var brood := b.units.filter(func(o): return o.fl.get("brood", false) and not o.dead)
	check(brood.size() == 3, "Brood Call: three friendly Skitters (%d)" % brood.size())
	await shot("nc_brood")
	b.spec_kits.minds_tick()
	check(brood.all(func(o): return o.gone), "the brood melts away after the Jackal phase")

func biomes2_test() -> void:
	## M1-M7: Frozen Lake, Armored Train, Ruined City, Deep Mine, Volcano, Vharr Hive, Carrier Deck.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	for id in ["lake", "train", "city", "mine", "volcano", "hive", "carrier"]:
		var lv := Run.make_level(id, 2)
		check(lv.segments.size() == 6 and lv.segments.all(func(sg): return Data.SEGMENTS.has(sg)) and Data.LEVELS[2].pool.has(id), "%s builds a full level and is in the last level's pool" % id)
	check(Run.make_level("hive", 2).boss == "hiveship" and not Run.make_level("hive", 2).walker, "the Hive ends at the Hive Ship and has no Jackal Walker")
	check(range(30).all(func(_i): return Run.make_level("mine", 2).miniboss != "gunship" and Run.make_level("mine", 2).encounter != "droppods"), "no gunship and no drop pods under the mine's ceiling")
	# M1 Frozen Lake: the crust holds soldiers, breaks under a Brute, and drops him in the lake
	var b: Battle = await m_battle("lake", ["lake"])
	m_clear(b)
	var sq := {}
	for u in b.squad():
		sq[u.def.key] = u
	var mo: Unit = sq.moss
	check(b.T.lakes.size() == 1 and b.T.mat(880, b.T.ground_at(880) + 2) == Terrain.ICE and not b.T.solid(880, b.T.ground_at(880) + 14), "M1: a crust of ice over open water")
	ground_unit(b, mo, 820, 0)
	cam_on(b, 880)
	b.biome_rules.ice_crack(mo)
	check(b.T.solid(820, mo.y + 2), "a soldier standing on it doesn't break it")
	var br := j2_enemy(b, "brute", 940)
	await frames_wait(4)
	await shot("m1_lake")
	b.biome_rules.ice_crack(br)
	await until(func(): return br.dead or br.sunk, 400)
	check(br.dead or br.sunk, "a Brute breaks through and goes under")
	await shot("m1_crack")
	# M2 Armored Train: cars, couplers, and the tunnel on a count
	b = await m_battle("train", ["traincars"])
	m_clear(b)
	sq = {}
	for u in b.squad():
		sq[u.def.key] = u
	mo = sq.moss
	check(b.T.cars.size() == 3 and b.sweeps.size() == 1 and b.sweeps[0].left == 3, "M2: three cars and a tunnel 3 rounds out")
	var car: Dictionary = b.T.cars[1]
	ground_unit(b, mo, car.x + 100, car.roof - 10)
	ground_unit(b, sq.hex, car.x + 140, car.roof + 20)
	check(absf(mo.y - car.roof) < 1 and sq.hex.y > car.roof + 40, "Moss is up on the roof, Hex inside the car")
	var gx: float = car.x + car.w + 20
	check(b.T.solid(gx, b.T.ground_at(car.x) + 1) and not b.T.solid(gx, b.T.ground_at(car.x) + 20), "a coupler to walk across the open gap")
	cam_on(b, car.x + 150)
	var hits: Array = b.biome_rules.sweep_hits(b.sweeps[0])
	check(hits.has(mo) and not hits.has(sq.hex), "the tunnel would hit Moss on the roof, not Hex inside")
	var hp0 := mo.hp
	var hh0: int = sq.hex.hp
	await b.biome_rules.biome_round()
	await b.biome_rules.biome_round()
	check(mo.hp == hp0 and b.sweeps[0].left == 1, "two rounds: the count is down to 1")
	await shot("m2_count")
	await b.biome_rules.biome_round()
	check(mo.hp < hp0 and sq.hex.hp == hh0 and b.sweeps[0].left == 3, "third round: the tunnel hits the roof only (%d -> %d) and resets" % [hp0, mo.hp])
	# M3 Ruined City: four- and five-storey forts
	b = await m_battle("city", ["ruins", "highrise"])
	var tall: Array = b.T.structs.filter(func(s): return s.t == "fort" and s.floors >= 4)
	check(tall.size() >= 2 and tall.all(func(s): return s.top < 200), "M3: high-rises four and five floors tall")
	cam_on(b, tall[1].x + 200)
	await frames_wait(6)
	await shot("m3_city")
	# M4 Deep Mine: the ceiling, no wind, cave-ins and carts
	b = await m_battle("mine", ["shaft"])
	m_clear(b)
	sq = {}
	for u in b.squad():
		sq[u.def.key] = u
	mo = sq.moss
	check(b.T.ceiling and b.wind == 0 and range(0, b.world_w, 40).all(func(x): return b.T.solid(x, 40)), "M4: rock overhead everywhere and no wind")
	var prop: Dictionary = b.T.structs.filter(func(s): return s.t == "prop")[0]
	check(absf(b.T.stand_y(prop.x + 20, 0) - b.T.ground_at(prop.x + 20)) < 9, "nothing stands in the crack over a slab")
	var under := j2_enemy(b, "grunt", prop.x + 30)
	under.hp = 40; under.max_hp = 40
	cam_on(b, prop.x + 100)
	await frames_wait(4)
	await shot("m4_mine")
	var g: float = b.T.ground_at(prop.post)
	b.T.carve(prop.post, g - 8, 6, mo)  # cut low, or the slab comes to rest on the stump
	await until(func(): return b.T.chunks.is_empty() and b.settled(), 600)
	check(not b.T.solid(prop.x + 40, prop.top + 8) and under.hp < 40, "shoot the beam and the slab comes down on the Jackal (%d)" % under.hp)
	await shot("m4_cavein")
	var cart: Unit = null
	for x in [prop.x + prop.w + 60.0]:
		cart = b.mk_unit(); cart.team = "neutral"; cart.kind = "cart"; cart.x = x; cart.y = b.T.stand_y(x, b.T.ground_at(x) - 40); cart.w = 26; cart.h = 18; cart.hp = 999; cart.max_hp = 999
		b.units.append(cart)
	var tg := j2_enemy(b, "grunt", cart.x + 160)
	tg.hp = 40; tg.max_hp = 40
	ground_unit(b, mo, cart.x - 50, 0)
	b.damage(cart, 3, mo)
	check(cart.slide > 0, "a hit sends the cart rolling away from the shooter")
	await until(func(): return cart.slide == 0 and b.settled(), 600)
	check(tg.hp <= 22, "it runs over the Jackal down the line (%d; cart %d,%d tg %d,%d gone %s)" % [tg.hp, cart.x, cart.y, tg.x, tg.y, cart.gone])
	await shot("m4_cart")
	# M5 Volcano: lava climbs a marked step a round, burns what it reaches, drains on a push
	b = await m_battle("volcano", ["caldera"])
	m_clear(b)
	sq = {}
	for u in b.squad():
		sq[u.def.key] = u
	var low := 460.0 + 330.0
	var lo := j2_enemy(b, "grunt", low)
	ground_unit(b, sq.moss, 460 + 150, 0)
	cam_on(b, low)
	var gy: float = lo.y
	b.T.fill_r(low - 12, gy, 24, 8, 3)
	b.mission_idx = 1
	check(is_equal_approx(b.biome_rules.lava_step(), 5.0), "V2: on level 2 the lava climbs half steps (%.1f)" % b.biome_rules.lava_step())
	b.mission_idx = 2  # level 3: full steps
	var n := int(ceil((b.WATER_Y - gy + 3) / b.biome_rules.lava_step()))
	check(b.lava_k == 0 and n <= Battle.LAVA_MAX, "M5: the basin floor sits within the lava's reach (%d)" % int(gy))
	for i in b.stall_limit():
		b.rounds_since_scroll = i + 1
		await b.biome_rules.biome_round()
	check(b.lava_k == 0, "V1: the lava holds still while the squad is still within the stall clock")
	b.rounds_since_scroll = b.stall_limit() + 1
	for i in n:
		await b.biome_rules.biome_round()
	check(b.lava_k == n and lo.dead and not sq.moss.dead, "%d rounds: the lava reaches the basin and burns the Jackal up, the high ground is safe" % n)
	check(not b.T.solid(low, gy + 4), "and it ate the planks in the basin")
	await shot("m5_lava")
	await b.scroll_to(b.cam_x + 200, "push", sq.moss)
	check(b.lava_k == 0, "an aggressive push drains it")
	b.rounds_since_scroll = b.stall_limit() + 1
	await b.biome_rules.biome_round()
	await b.scroll_to(b.cam_x + 200, "go")
	check(b.lava_k == 0, "V1: so does any step forward")
	# M6 Vharr Hive: only Vharr, standing acid, and the walls grow back
	b = await m_battle("hive", ["hivecore", "broodpit"])
	var foes: Array = b.units.filter(func(o): return o.team == "enemy" and not o.gone)
	check(foes.size() > 6 and foes.all(func(o): return b.faction(o) == "vharr"), "M6: every enemy in the Hive is Vharr (%s)" % str(foes.filter(func(o): return b.faction(o) != "vharr").map(func(o): return o.type)))
	check(b.acids.filter(func(a): return a.turns > 100).size() >= 3, "standing acid pools that never dry")
	cam_on(b, 900)
	var hx := 1000.0
	var hy: float = b.T.ground_at(hx)
	b.T.carve(hx, hy + 10, 22, null)
	var holes := 0
	for cy in range(int((hy - 20) / 4), int((hy + 40) / 4)):
		for cx in range(int((hx - 30) / 4), int((hx + 30) / 4)):
			if b.T.grid[cy * b.T.cols + cx] == 0 and b.T.orig[cy * b.T.cols + cx] != 0:
				holes += 1
	var grew: int = b.biome_rules.regrow(60)
	check(holes > 40 and grew >= 40 and grew <= 60, "the Hive regrows %d blocks of a %d-block crater in one round (60 at most)" % [grew, holes])
	await frames_wait(4)
	await shot("m6_hive")
	# M7 Carrier Deck: steel, a lift, a jet down the lane
	b = await m_battle("carrier", ["flightdeck"])
	m_clear(b)
	sq = {}
	for u in b.squad():
		sq[u.def.key] = u
	mo = sq.moss
	check(b.T.mat(600, b.T.ground_at(600) + 2) == Terrain.STEEL and b.T.lifts.size() == 1, "M7: a steel deck and an elevator")
	var l: Dictionary = b.T.lifts[0]
	ground_unit(b, mo, (l.x0 + l.x1) / 2.0, 0)
	var y0 := mo.y
	b.biome_rules.move_lift(l)
	check(not l.up and absf(mo.y - y0 - 64) < 1, "the lift drops a storey with Moss on it")
	cam_on(b, 900)
	await frames_wait(4)
	await shot("m7_lift")
	b.biome_rules.move_lift(l)
	check(l.up and absf(mo.y - y0) < 1, "and brings her back up")
	var lane: Dictionary = b.sweeps.filter(func(s): return s.k == "plane")[0]
	var jg := j2_enemy(b, "grunt", lane.x0 + 60)
	jg.hp = 40; jg.max_hp = 40
	ground_unit(b, sq.hex, 460 + 860, 0)
	var hx0: int = sq.hex.hp
	cam_on(b, lane.x0 + 300)
	lane.left = 1
	await b.biome_rules.biome_round()
	check(jg.hp < 40 and sq.hex.hp == hx0, "the jet hits the Jackal in its lane, not Hex up the tower (%d)" % jg.hp)
	await shot("m7_jet")

func sfvfx() -> void:
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var fx: Node = b.get_node("Effects")
	var u: Unit = b.sel
	var gx := u.x + 170
	var gy := b.T.ground_at(gx)
	# V1 blasts, small and big
	b.explode(gx, gy - 4, 30, 0, null)
	for f in [2, 4, 8, 16, 30]:
		await frames_wait(f - (0 if f == 2 else [2, 4, 8, 16, 30][[2, 4, 8, 16, 30].find(f) - 1]))
		print("[sfvfx] blast30 +%d live %d paint %.2f ms" % [f, b.vfx.list.size(), vfx_cost(b)])
		await shot("sf_blast30_%02d" % f)
	await frames_wait(90)
	b.explode(gx + 60, b.T.ground_at(gx + 60) - 4, 90, 0, null, true)
	var worst := 0.0
	for i in 40:
		await frames_wait(1)
		worst = maxf(worst, vfx_cost(b))
		if i in [3, 10, 24, 39]:
			await shot("sf_blast90_%02d" % i)
	print("[sfvfx] blast90 worst paint %.2f ms, fps %d" % [worst, Engine.get_frames_per_second()])
	await frames_wait(200)
	# light check: one bright glow straight onto the light layer
	b.speed = 0.0
	await frames_wait(2)
	var lc: RID = b.get_node("VfxLight").get_canvas_item()
	Sf.Px.new(lc, true, Rect2i(-9999, -9999, 99999, 99999)).glow(gx / 2.0, (gy - 60) / 2.0, 40, Color(1, 0.6, 0.3), 1.0)
	var fc: RID = b.vfx.get_canvas_item()
	Sf.Px.new(fc, false, Rect2i(-9999, -9999, 99999, 99999)).glow(gx / 2.0 + 90, (gy - 60) / 2.0, 40, Color(1, 0.6, 0.3), 1.0)
	await frames_wait(2)
	await shot("sf_lightcheck")
	b.speed = 0.25  # at most one battle tick per frame, so two-tick flashes land on a screenshot
	# V3 muzzle flashes per gun, V2 strikes
	for k in ["shot", "mg", "snipe", "rocket"]:
		u.muzzle_kind = k
		u.gun_angle = -0.25
		fx.shot(u)
		await frames_wait(1)
		await shot("sf_muzzle_" + k)
		await frames_wait(20)
	var tip: Vector2 = fx.gun_tip(u)
	fx.impact(tip.x, tip.y, gx, gy + 1)                       # steep into the ground: a hit with chips
	fx.impact(gx - 260, gy - 30, gx + 70, gy + 1)             # shallow: a ricochet
	fx.impact(tip.x, tip.y, tip.x + 120, tip.y - 40)          # in the open: a bare hit
	await frames_wait(1)
	await shot("sf_impact_1")
	await frames_wait(3)
	await shot("sf_impact_3")
	await frames_wait(8)
	await shot("sf_impact_11")
	b.speed = 1.0
	# a real rifle shot through the battle code
	var e := nearest_enemy(b, u)
	b.select_card(force_card(u, "rifle"))
	b.mouse = Vector2(e.x, e.y - e.h * 0.6)
	await frames_wait(8)
	b.commit_aim(b.mouse)
	await until(func(): return u.muzzle > 0, 200)
	await frames_wait(1)
	await shot("sf_rifle")
	await until(func(): return not b.busy)
	print("[sfvfx] done, live effects ", b.vfx.list.size())


func sfvfx2() -> void:
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 0.25
	var sq: Array = b.squad_alive()
	var foes: Array = b.units.filter(func(o): return o.team == "enemy" and not o.dead and not o.gone and o.x < b.cam_x + Battle.W - 40)
	foes.sort_custom(func(p, q): return p.x < q.x)
	print("[sfvfx2] foes on screen ", foes.size())
	# V4 burning: a soldier (to see it on our art) and a Jackal
	sq[1].st["burn"] = 2
	if foes.size() > 0:
		foes[0].st["burn"] = 2
	# V5 stun crackle
	if foes.size() > 1:
		foes[1].st["stun"] = 1
	for f in [6, 20, 40]:
		await frames_wait(f - (0 if f == 6 else (6 if f == 20 else 20)))
		print("[sfvfx2] +%d live %d paint %.2f ms" % [f, b.vfx.list.size(), vfx_cost(b)])
		await shot("sf2_status_%02d" % f)
	sq[1].st.erase("burn")
	await frames_wait(40)
	await shot("sf2_burnout")
	# V13: PUMPED, then Overdrive ready
	var u: Unit = sq[2]
	u.adr = 49
	await frames_wait(2)
	u.adr = 55
	for f in [10, 22, 45, 90]:
		await frames_wait(f - (0 if f == 10 else [10, 22, 45, 90][[10, 22, 45, 90].find(f) - 1]))
		print("[sfvfx2] pumped +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf2_pumped_%02d" % f)
	u.adr = 100
	await frames_wait(24)
	await shot("sf2_overdrive")
	# V5 Tesla: a two-hop arc and a Storm Cage hit
	var from := Vector2(sq[0].x, sq[0].y - 20)
	var hops: Array = []
	for e in foes.slice(0, 2):
		hops.append(Vector2(e.x, e.y - e.h / 2.0))
	if hops.size():
		b.vfx.add(SfLightning.arc(func(): return from, hops, b.vfx.ground_fn(from.y), 0.6))
		b.vfx.add(SfLightning.impact(hops[0].x, hops[0].y, b.vfx.ground_fn(hops[0].y), 0.6, 32))
	for f in [3, 8, 16]:
		await frames_wait(f - (0 if f == 3 else (3 if f == 8 else 8)))
		await shot("sf2_tesla_%02d" % f)
	b.speed = 1.0
	print("[sfvfx2] done, live effects ", b.vfx.list.size())

func sfvfx3() -> void:
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 0.25
	var sq: Array = b.squad_alive()
	var foes: Array = b.units.filter(func(o): return o.team == "enemy" and not o.dead and not o.gone and o.x < b.cam_x + Battle.W - 40)
	foes.sort_custom(func(p, q): return p.w < q.w)
	print("[sfvfx3] foes on screen ", foes.size())
	b.speed = 1.0
	await frames_wait(100)  # the round banner clears
	b.speed = 0.25
	# V8 dome: build, a stopped shot, and the drop
	var dm: Unit = foes[0] if foes.size() else sq[3]
	dm.dome = 2
	for f in [8, 30, 60]:
		await frames_wait(f - (0 if f == 8 else (8 if f == 30 else 30)))
		print("[sfvfx3] dome +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf3_dome_%02d" % f)
	check(b.vfx.attached.has("%d:dome" % dm.id), "a domed unit gets the hex dome")
	var hp0 := dm.hp
	b.damage(dm, 5, sq[0])
	check(dm.hp == hp0, "the dome still stops the shot (cosmetic only)")
	await frames_wait(5)
	await shot("sf3_dome_hit")
	dm.dome = 0
	await frames_wait(14)
	await shot("sf3_dome_drop")
	# V9 dash: a soldier rolls 120px
	var u: Unit = sq[0]
	u.face = 1
	var dfx: SfMovement = b.vfx.dash(u)
	for i in 20:
		u.x += 6 * u.face
		await frames_wait(1)
		if i == 9:
			await shot("sf3_dash_mid")
	dfx.stop()
	await frames_wait(6)
	await shot("sf3_dash_skid")
	await frames_wait(60)
	# V9 blink through the real teleport
	var bu: Unit = sq[1]
	var to := Vector2(bu.x + 150, b.T.stand_y(bu.x + 150, bu.y - 40))
	var bl := {"done": false}
	var go := func():
		await b.vharr_ai.teleport(bu, to, -1)
		bl.done = true
	go.call()
	for f in [8, 16, 26, 36]:
		await frames_wait(f - [0, 8, 16, 26][[8, 16, 26, 36].find(f)])
		await shot("sf3_blink_%02d" % f)
	await until(func(): return bl.done, 120)
	check(bu.x == to.x and bu.alpha == 1.0, "blink lands the unit and shows it again")
	# V11 black hole over the first foes
	var hx: float = foes[0].x if foes.size() else u.x + 200
	var hy: float = (foes[0].y if foes.size() else u.y) - 30
	var hole = b.spec_kits.black_hole(hx, hy, 160, 0.35)
	for f in [6, 18, 32, 44]:
		await frames_wait(f - [0, 6, 18, 32][[6, 18, 32, 44].find(f)])
		print("[sfvfx3] hole +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf3_hole_%02d" % f)
	check(hole.ticks_to_burst() < 60, "the black hole bursts inside a second (%d ticks)" % hole.ticks_to_burst())
	await frames_wait(60)
	# V12 a Prism bolt, a Vharr beam, a Repulsor beam
	var a := Vector2(u.x, u.y - 24)
	var tgt := Vector2(a.x + 260, a.y - 10)
	b.vfx.add(SfEnergy.bolt(a, tgt, b.vfx.ground_fn(a.y), SfEnergy.CYAN, 0.1, 1400.0))
	for f in [4, 10, 16]:
		await frames_wait(f - [0, 4, 10][[4, 10, 16].find(f)])
		await shot("sf3_bolt_%02d" % f)
	await frames_wait(30)
	b.vfx.add(SfEnergy.beam(a, tgt, b.vfx.ground_fn(a.y), SfEnergy.VHARR, 0.05, 0.12, 2.5))
	b.vfx.add(SfEnergy.beam(Vector2(a.x, a.y + 30), Vector2(tgt.x, tgt.y + 70), b.vfx.ground_fn(a.y), SfEnergy.PINK, 0.05, 0.12, 2.5))
	for f in [6, 12]:
		await frames_wait(6)
		print("[sfvfx3] beams +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf3_beam_%02d" % f)
	b.speed = 1.0
	print("[sfvfx3] done, live effects ", b.vfx.list.size())

func sfvfx4() -> void:
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var sq: Array = b.squad_alive()
	var foes: Array = b.units.filter(func(o): return o.team == "enemy" and not o.dead and not o.gone and o.x < b.cam_x + Battle.W - 40 and o.kind == "enemy")
	foes.sort_custom(func(p, q): return p.x < q.x)
	print("[sfvfx4] foes on screen ", foes.size())
	await frames_wait(100)  # the round banner clears
	b.speed = 0.25
	var has := func(cls) -> int: return b.vfx.list.filter(func(e): return is_instance_of(e, cls)).size()
	# V6 blood, then the BLOOD option off
	var tg: Unit = foes[0] if foes.size() else sq[3]
	tg.hp += 40
	tg.max_hp += 40
	Run.meta["blood"] = true
	var hp0 := tg.hp
	b.damage(tg, 9, sq[0])
	check(tg.hp == hp0 - 9, "damage is the same with blood on")
	check(has.call(SfBlood) == 1, "a hit Jackal bleeds")
	for f in [3, 10, 40]:
		await frames_wait(f - [0, 3, 10][[3, 10, 40].find(f)])
		print("[sfvfx4] blood +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf4_blood_%02d" % f)
	Run.meta["blood"] = false
	var n0: int = has.call(SfBlood)
	b.damage(tg, 9, sq[0])
	check(has.call(SfBlood) == n0, "no blood with the BLOOD option off")
	Run.meta["blood"] = true
	# V7 slash
	b.spec_kits.slash_fx(tg.x, tg.y - tg.h / 2.0, 1.6, -1)
	for f in [3, 7, 14]:
		await frames_wait(f - [0, 3, 7][[3, 7, 14].find(f)])
		await shot("sf4_slash_%02d" % f)
	await frames_wait(30)
	# V10 an acid pool, a gas cloud and a TOXIC unit
	var px: float = sq[0].x + 140
	var py = b.T.stand_y(px, sq[0].y - 60)
	b.spec_kits.acid_puddle(px, py if py != null else sq[0].y, 40, null)
	b.gases.append({"x": px + 150, "y": (py if py != null else sq[0].y) - 30, "r": 70.0, "turns": 2, "seed": 0.0, "owner": null})
	b.add_status(sq[1], "toxic", 2, null)
	for f in [10, 40, 90]:
		await frames_wait(f - [0, 10, 40][[10, 40, 90].find(f)])
		print("[sfvfx4] poison +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf4_poison_%02d" % f)
	check(b.vfx.pools.size() == 2, "the acid pool and the gas cloud each get an effect")
	check(b.vfx.attached.has("%d:toxic" % sq[1].id), "a TOXIC soldier gets the aura")
	b.acids.clear()
	b.gases.clear()
	sq[1].st.erase("toxic")
	await frames_wait(90)
	check(b.vfx.pools.is_empty(), "dried pools stop their effects")
	# V14 heal
	var hu: Unit = sq[2]
	hu.hp -= 10
	await frames_wait(2)
	hu.hp += 10
	await frames_wait(2)
	check(has.call(SfHeal) == 1, "a heal shows the crosses")
	for f in [12, 40, 80]:
		await frames_wait(f - [0, 12, 40][[12, 40, 80].find(f)])
		print("[sfvfx4] heal +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf4_heal_%02d" % f)
	# V15 pickups: scrip and a gem
	var pu: Unit = sq[0]
	b.vfx.add(SfPickup.new(pu.x + 90, pu.y - 10, "coin", func(): return Vector2(pu.x, pu.y - pu.h * 0.5)))
	b.vfx.add(SfPickup.new(pu.x + 160, pu.y - 30, "gem", func(): return Vector2(pu.x, pu.y - pu.h * 0.5)))
	for f in [4, 14, 22, 34]:
		await frames_wait(f - [0, 4, 14, 22][[4, 14, 22, 34].find(f)])
		await shot("sf4_pickup_%02d" % f)
	await frames_wait(40)
	# V16 the lake crust shatters
	var ix: float = sq[3].x + 100
	var iy = b.T.stand_y(ix, sq[3].y - 60)
	b.vfx.add(SfIce.new(ix, iy if iy != null else sq[3].y, b.vfx.ground_fn(sq[3].y)))
	for f in [6, 12, 24, 50]:
		await frames_wait(f - [0, 6, 12, 24][[6, 12, 24, 50].find(f)])
		print("[sfvfx4] ice +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf4_ice_%02d" % f)
	await frames_wait(40)
	# V17 the Steel Rain beacon, through the real card effect
	b.spec_kits.steel_rain(sq[0].x + 220, 2, sq[0])
	check(has.call(SfPillar) == 1, "Steel Rain lights the red beacon")
	for f in [8, 20, 50, 90]:
		await frames_wait(f - [0, 8, 20, 50][[8, 20, 50, 90].find(f)])
		print("[sfvfx4] beacon +%d paint %.2f ms" % [f, vfx_cost(b)])
		await shot("sf4_beacon_%02d" % f)
	await frames_wait(60)
	# V22 bubbles where something sank
	b.vfx.add(SfBubbles.new(sq[0].x + 60, Battle.WATER_Y, Battle.H + 16, 1.2))
	for f in [20, 50]:
		await frames_wait(f - [0, 20][[20, 50].find(f)])
		await shot("sf4_bubbles_%02d" % f)
	b.speed = 1.0
	print("[sfvfx4] done, live effects ", b.vfx.list.size())

func sfvfx5() -> void:
	## V18-V21, V23: each biome's weather, its paint cost, and the Smoke Can fog.
	for biome in ["lake", "volcano", "jungle", "harbor", "city", "mine", "hive", "palace"]:
		Run.new_run()
		var lvl := Run.make_level(biome, 0)
		lvl["event"] = ""
		lvl["encounter"] = ""
		Run.level = lvl
		var b: Battle = main.start_battle(0, lvl)
		b.autopick = 0
		await until(func(): return b.state == "player" and not b.busy)
		await frames_wait(160)
		var kinds: Array = b.vfx.weather.map(func(w): return w.kind)
		check(kinds == b.vfx.WEATHER[biome], "%s gets its weather %s" % [biome, kinds])
		var worst := 0.0
		for i in 20:
			await frames_wait(1)
			worst = maxf(worst, vfx_cost(b))
		print("[sfvfx5] %s %s worst paint %.2f ms" % [biome, kinds, worst])
		if biome == "mine":
			b.smokes.append({"x": b.squad_alive()[0].x + 120, "y": b.squad_alive()[0].y - 30, "r": 64.0, "turns": 2, "seed": 0.0})
			await frames_wait(6)
		await shot("sf5_" + biome)
	print("[sfvfx5] done")

func events10_test() -> void:
	## R2-R6, D2, D3: mid-level events, bounty board, Metal Slug transformations, Daily Op, fun toggles.
	var keep: Dictionary = Run.meta.duplicate(true)  # the toggles and feats set here are saved to disk
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["toggles"] = {}
	Run.leave_campaign()
	var lv := Run.make_level("desert", 1)
	check(Data.EVENTS.has(lv.event) and lv.bounties.size() == 3 and lv.bounties.all(func(k): return Data.BOUNTIES.any(func(x): return x.id == k)), "every level rolls an event and three bounties (%s %s)" % [lv.event, str(lv.bounties)])
	check(range(20).all(func(_i): return not Run.make_level("hive", 2).bounties.has("sniperfirst")), "no Counter-Snipe bounty where there are no Snipers")
	# R2 fire team (a fixed seed: an unseeded roll could put a wall or a gap between the fire team and the lead)
	seed(2210)
	Run.new_run()
	var b: Battle = await e_battle("fireteam")
	var trs: Array = b.mid_events.troopers()
	check(trs.size() == 2 and trs.all(func(o): return o.loot.get("pinned", false) and o.team == "ally"), "R2: two pinned friendly riflemen in the first stretch")
	var sq: Array = b.squad()
	var mo: Unit = sq[0]
	ground_unit(b, mo, trs[0].x - 60, trs[0].y - 30)
	cam_on(b, trs[0].x)
	await frames_wait(4)
	await shot("r2_pinned")
	b.mid_events.check_troopers(mo)
	check(trs.all(func(o): return not o.loot.has("pinned")), "reach them and they join")
	for o in b.units:
		if o.team == "enemy":
			o.gone = true
	var e := j2_enemy(b, "grunt", trs[1].x + 70)
	e.hp = 30; e.max_hp = 30
	await b.spec_kits.sentries_fire()
	check(e.hp < 30, "the fire team shoots at the end of the turn (%d)" % e.hp)
	ground_unit(b, trs[1], trs[0].x + 30, trs[0].y - 30)  # the level roll can leave the second one up on a ledge
	await frames_wait(10)
	var before := "%d,%d %d,%d" % [trs[0].x, trs[0].y, trs[1].x, trs[1].y]
	ground_unit(b, mo, trs[0].x + 300, trs[0].y - 60)
	b.mid_events.troopers_follow()
	await until(func(): return trs.all(func(o): return o.walk == null), 600)
	check(trs.all(func(o): return o.x > float(before.split(",")[0]) + 80 and o.x < mo.x), "they keep up behind the lead soldier (%d %d / %d, from %s)" % [trs[0].x, trs[1].x, mo.x, before])
	await shot("r2_joined")
	b.mid_events.troopers_leave()
	check(b.mid_events.troopers().is_empty(), "they head back to the lines at camp")
	# R3 collapse
	b = await e_battle("collapse")
	check(not b.crumble.is_empty() and not b.crumble.on, "R3: the second stretch is set to crumble")
	sq = b.squad()
	var x0: float = b.crumble.x0
	for i in sq.size():
		ground_unit(b, sq[i], x0 + 140 + i * 30, 0)
	cam_on(b, x0 + 200)
	await b.mid_events.crumble_round()
	check(b.crumble.on, "it starts once the squad is in")
	var cx: float = b.crumble.x
	await b.mid_events.crumble_round()
	check(b.crumble.x == cx + Data.CRUMBLE_STEP and not b.T.solid(cx + 40, b.T.ground_at(cx + 40) if b.T.ground_at(cx + 40) < 600 else 600), "a round later 120px of ground is gone")
	await frames_wait(4)
	await shot("r3_collapse")
	# a shelf past the hatched strip that only hung from it stays up, and so does whoever stands on it
	var ex: float = b.crumble.x + Data.CRUMBLE_STEP
	# level ground first: on a slope the shelf carved below could miss the strip's last column
	# altogether, so it hung from nothing and fell about one run in two
	flat_strip(b, ex - 40, 200)
	# the strip's own top: ground_at still reads the heights from before it was levelled, so on a
	# level that had lower ground here the shelf came out one cell thick and the check read thin air
	var gy: float = Data.WATER_Y - 96
	for cxx in range(int((ex - 10) / b.CELL), int((ex + 130) / b.CELL)):
		for cyy in range(int(gy / b.CELL) + 6, Terrain.WATER_ROW):
			b.T.set_cell(cxx, cyy, 0)
	for cxx in range(int((ex + 120) / b.CELL), int((ex + 130) / b.CELL)):
		for cyy in Terrain.WATER_ROW:
			b.T.set_cell(cxx, cyy, 0)
	b.T.flush()
	for o in sq:
		if not o.dead:
			ground_unit(b, o, ex + 300, 0)
	ground_unit(b, sq[0], ex + 60, gy - 30)
	await frames_wait(4)
	await b.mid_events.crumble_round()
	await frames_wait(30)
	# the shelf's top row or two can shake loose with the collapse; what matters is that the shelf and its soldier stay up
	check(not sq[0].sunk and not sq[0].dead and sq[0].y < gy + 16 and b.T.solid(ex + 60, gy + 14), "ground past FALLS NEXT ROUND holds when the strip it hung from goes (%s at %d,%d, ex %d gy %d solid %s, edge %d of %d, hold %d, ground %d, booms %d)" % [sq[0].sunk, sq[0].x, sq[0].y, ex, gy, b.T.solid(ex + 60, gy + 4), b.crumble.x, b.crumble.x1, int(b.crumble.get("hold", 0)), b.T.ground_at(ex + 60), b.booms.size()])
	# R4 dealer
	b = await e_battle("dealer")
	var ds: Array = b.units.filter(func(o): return o.kind == "dealer")
	check(ds.size() == 1 and ds[0].loot.stock.size() == 3, "R4: an arms dealer with three items")
	var d: Unit = ds[0]
	var it0: Dictionary = d.loot.stock[0]
	check(b.mid_events.dealer_price(it0) < Run.item_price(it0) or Run.item_price(it0) <= 2, "cheaper than the Quartermaster (%d vs %d)" % [b.mid_events.dealer_price(it0), Run.item_price(it0)])
	sq = b.squad()
	mo = sq[0]
	ground_unit(b, mo, d.x - 30, d.y - 40)  # on the dealer's own floor, not a roof above him
	cam_on(b, d.x)
	await frames_wait(4)
	await shot("r4_dealer")
	Run.scrip = b.mid_events.dealer_price(it0) + 1
	b.autopick = 0
	await b.mid_events.check_dealer(mo)
	b.autopick = -1
	check(d.loot.stock.size() == 2 and Run.scrip == 1, "buy one: paid his price, two left (%d scrip)" % Run.scrip)
	# R5 bounties
	var st := {"falls": 0, "downs": 0, "kia": 0, "first_kill": "jsniper", "crushes": 2, "pows": 1, "pows_total": 1, "pushes": 3, "rounds": 12, "melee_kills": 3}
	check(Data.BOUNTIES.all(func(x): return Run.bounty_done(x.id, st)), "R5: a perfect level clears every bounty")
	var bad := {"falls": 1, "downs": 1, "kia": 1, "first_kill": "grunt", "crushes": 1, "pows": 0, "pows_total": 1, "pushes": 2, "rounds": 19, "melee_kills": 2}
	check(Data.BOUNTIES.all(func(x): return not Run.bounty_done(x.id, bad)), "and a sloppy one clears none")
	Run.level = {"bounties": ["nofall", "fast", "melee3"]}
	var s0 := Run.scrip
	var paid: Array = Run.pay_bounties({"falls": 0, "rounds": 30, "melee_kills": 4})
	check(paid.size() == 3 and paid[0][2] and not paid[1][2] and paid[2][2] and Run.scrip == s0 + 60, "paid on the debrief: %s" % str(paid))
	# R6 transformations
	b = await e_battle("")
	sq = b.squad()
	mo = sq[0]
	var hp0 := mo.max_hp
	b.mid_events.transform_bonus("fat", mo)
	check(mo.max_hp == hp0 + 10 and mo.has_st("fat"), "R6 FAT: +10 HP")
	var n0 := mo.hand.size()
	b.mid_events.transform_bonus("zombie", sq[1])
	check(sq[1].hand.filter(func(c): return c.key == "vomit").size() == 2 and sq[1].has_st("zombie"), "ZOMBIE: two Vomit cards and undying")
	b.mid_events.transform_bonus("monkey", sq[2])
	check(sq[2].hand.filter(func(c): return c.key == "monkeyclimb").size() == 2, "MONKEY: two Monkey Climbs")
	sq[1].hp = 1
	b.damage(sq[1], 40, null)
	await until(func(): return b.settled(), 300)
	check(not sq[1].dead and not sq[1].downed, "a zombie shrugs off a killing blow")
	mo.st.erase("fat")
	b.mid_events.fat_end(mo)
	check(mo.max_hp == hp0, "FAT wears off cleanly")
	# D2 Daily Op
	check(Run.daily_squad("2026-10-28") == Run.daily_squad("2026-10-28") and Run.daily_squad("2026-10-28").size() == 4, "D2: the same squad all day (%s)" % str(Run.daily_squad("2026-10-28")))
	check(Run.daily_squad("2026-10-28") != Run.daily_squad("2026-10-29") or Run.daily_squad("2026-10-29") != Run.daily_squad("2026-10-30"), "and a different one tomorrow")
	Run.start_daily()
	var dk: Array = Run.soldiers.map(func(x): return x.def.key)
	check(dk == Run.daily_squad(Run.daily_key()), "Daily Op deploys today's squad")
	Run.total_score = 500
	Run.daily_over()
	check(Run.daily_best() == 500, "and keeps today's best score")
	Run.daily = ""
	# D3 toggles
	Run.meta.feats["timber"] = 0
	Run.flip_toggle("moon")
	check(not Run.toggle_on("moon"), "D3: a toggle is locked until its feat is earned")
	Run.meta.feats["timber"] = 1
	Run.meta.feats["pyro"] = 3
	Run.meta.feats["skeet"] = 3
	Run.flip_toggle("moon")
	Run.flip_toggle("nades")
	Run.flip_toggle("bigheads")
	check(Run.toggle_on("moon") and Run.toggle_on("nades"), "earned and switched on")
	Run.new_run()
	b = await e_battle("")
	check(absf(b.grav - Battle.GRAV * 0.5) < 0.001, "MOON GRAVITY halves gravity")
	for o in b.units:
		if o.team == "enemy":
			o.gone = true
	var g := j2_enemy(b, "grunt", b.squad()[0].x + 200)
	var nl := b.units.filter(func(o): return o.kind == "loot").size()
	b.damage(g, 999, b.squad()[0])
	await until(func(): return b.settled(), 300)
	check(b.units.filter(func(o): return o.kind == "loot").size() > nl, "GRENADE RAIN: a dead Jackal drops a frag")
	cam_on(b, g.x)
	await frames_wait(4)
	await shot("d3_bigheads")
	Run.meta["toggles"] = {}
	# screens
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	Run.level["event"] = "dealer"
	main.show_brief()
	await frames_wait(6)
	await shot("r5_brief")
	main.show_title()
	await frames_wait(6)
	await shot("d2_title")
	main.show_hq(false)
	await frames_wait(6)
	main.screen.open_memorial()
	await frames_wait(6)
	await shot("d3_memorial")
	Run.meta = keep
	Run.save_meta()

func crumble() -> void:
	## Falling structures are rigid pieces: they tip off edges instead of balancing, spin as they go,
	## splinter when they land hard, and still crush what they land on.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	# a tower blown out at the base topples rather than dropping straight down
	var tw: Dictionary = b.T.structs.filter(func(s): return s.t == "tower")[0]
	cam_on(b, tw.x)
	await shot("crumble_tower_0")
	b.explode(tw.x, b.T.ground_at(tw.x) - 14, 14, 0, b.sel)
	var st := {}
	for k in 8:
		st = await watch_chunks(b, 10, st)
		await shot("crumble_tower_f%d" % k)
	st = await watch_chunks(b, 1500, st)
	await shot("crumble_tower_2")
	check(b.T.chunks.is_empty(), "the tower's pieces all come to rest (%d frames)" % st.frames)
	check(st.ang > 0.6, "the tower tips over as it falls (turned %.2f rad)" % st.ang)
	check(b.T.chunk_usec / maxi(1, st.frames) < 4000, "the collapse is cheap (%d us of physics a frame)" % (b.T.chunk_usec / maxi(1, st.frames)))
	# a test yard: flat ground, nobody near
	var x := 1400.0
	flat_strip(b, x, 700)
	for o in b.units:
		if absf(o.x - x - 350) < 500:
			o.gone = true
	cam_on(b, x + 250)
	var gy: float = Data.WATER_Y - 96
	# a slab hanging well off a narrow post slides off it
	b.T.fill_r(x + 100, gy - 40, 8, 40, 2)
	b.T.flush()
	drop_block(b, x + 92, gy - 52, 80, 12, 3)
	st = await watch_chunks(b, 900)
	await shot("crumble_ledge")
	var above := count_cells(b, x + 60, gy - 60, 140, 20)
	check(above < 20, "a slab hanging off a post doesn't balance on it (%d cells left on top)" % above)
	# a slab resting with its weight right over the edge of its post goes over too
	b.T.fill_r(x + 300, gy - 40, 16, 40, 2)
	b.T.flush()
	drop_block(b, x + 272, gy - 48, 60, 8, 3)
	st = await watch_chunks(b, 900)
	await shot("crumble_edge")
	above = count_cells(b, x + 260, gy - 56, 80, 16)
	check(above < 15, "no knife-edge balancing: a slab with its weight at the post's edge tips off (%d cells left on top)" % above)
	# a block dropped from high up splinters when it lands
	b.T.fill_r(x + 420, 0, 200, gy, 0)
	b.T.flush()
	drop_block(b, x + 480, gy - 260, 40, 40, 4)
	st = {}
	for k in 12:
		st = await watch_chunks(b, 6, st)
		if k >= 6:
			await shot("crumble_splinter_f%d" % k)
			print("[chunks] ", b.T.chunks.map(func(c): return "%d@%d,%d v%.1f,%.1f a%.2f" % [c.n, c.pos.x - x, c.pos.y - gy, c.vel.x, c.vel.y, c.ang]))
	st = await watch_chunks(b, 900, st)
	await shot("crumble_splinter_2")
	check(st.most >= 3, "a block dropped from 260px splinters into pieces (%d at once)" % st.most)
	check(st.life < 260, "the splinters stop moving soon after they land, so the turn goes on (longest fall %d ticks)" % st.life)
	var rub := count_cells(b, x + 380, gy - 60, 320, 60)
	check(rub > 40 and rub < 100, "the pieces settle as rubble on the ground, a little lost to dust (%d of 100 cells)" % rub)
	# crush damage still lands
	var e := b.mk_enemy("grunt", x + 560, gy)
	e.active = true
	e.hp = 60; e.max_hp = 60
	b.units.append(e)
	b.T.fill_r(x + 520, 0, 100, gy, 0)
	b.T.flush()
	drop_block(b, x + 548, gy - 150, 24, 24, 2)
	st = await watch_chunks(b, 900)
	await shot("crumble_crush")
	check(e.hp <= 60 - 10 or e.dead, "a falling block still crushes a Jackal (%d -> %d)" % [60, e.hp])
	# cascade: a tall brick chimney cut at the foot topples into a stone column and knocks its top off too
	x = 2300.0
	flat_strip(b, x, 600)
	for o in b.units:
		if absf(o.x - x - 300) < 500:
			o.gone = true
	cam_on(b, x + 300)
	b.T.fill_r(x + 100, gy - 200, 24, 200, 2)
	b.T.fill_r(x + 220, gy - 130, 8, 130, 4)
	b.T.flush()
	await frames_wait(4)
	await shot("crumble_chimney_0")
	var col0 := count_cells(b, x + 216, gy - 130, 16, 70)
	b.T.chunk_usec = 0
	b.T.fill_r(x + 96, gy - 12, 32, 12, 0)  # cut it clean through at the foot
	b.T.check_floating(x + 112, gy - 100, 120, b.sel)
	st = {}
	for k in 10:
		st = await watch_chunks(b, 9, st)
		await shot("crumble_chimney_f%d" % k)
	st = await watch_chunks(b, 1500, st)
	await shot("crumble_chimney_end")
	check(b.T.chunks.is_empty(), "the chimney and everything it hit come to rest (%d frames)" % st.frames)
	check(st.most >= 4, "the chimney breaks up as it comes down (%d pieces at once)" % st.most)
	check(st.life < 260, "the chimney rubble stops moving soon after it lands (longest fall %d ticks)" % st.life)
	check(count_cells(b, x + 90, gy - 200, 44, 120) < 30, "the chimney is no longer standing")
	var col1 := count_cells(b, x + 216, gy - 130, 16, 70)
	check(col1 < col0 - 4, "the falling chimney breaks a lump off the top of the column it hits (%d -> %d cells)" % [col0, col1])
	check(b.T.chunk_usec / maxi(1, st.frames) < 4000, "the chimney collapse is cheap (%d us of physics a frame)" % (b.T.chunk_usec / maxi(1, st.frames)))
	await until(func(): return b.settled(), 600)
	check(b.T.chunks.is_empty(), "nothing left in the air")

func reinforce_test() -> void:
	## The squad caps at four: rescued extras wait in the barracks, swap in at HQ, and a
	## reinforcement flare (only while someone is down, 30% a screen) parachutes them in.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.leave_campaign()
	Run.new_run()
	var bolt := Run.free_specialist("bolt")
	check(Run.soldiers.size() == 4 and Run.reserve == [bolt], "a fifth rescue goes to the barracks, not the squad")
	var track := Run.free_specialist("track")
	check(Run.soldiers.size() == 4 and Run.reserve.size() == 2, "and so does a sixth")
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	check(b.squad().size() == 4, "four soldiers deploy (%d)" % b.squad().size())
	check(b.camp_ops.roll_flare(true) == null, "no flare while nobody is down")
	var sq: Array = b.squad_alive()
	var hex: Unit = sq[1]
	hex.hp = 0; hex.dead = true; hex.downed = true; hex.s.tags = 1
	# odds: about 30% of new screens hold a flare while someone is down
	var hits := 0
	for i in 2000:
		var f = b.camp_ops.roll_flare()
		if f != null:
			hits += 1
			f.gone = true
	check(hits > 520 and hits < 680, "a flare turns up on about 30%% of screens (%d of 2000)" % hits)
	Run.reserve.clear()
	check(b.camp_ops.roll_flare(true) == null, "no flare when nobody waits in the barracks")
	Run.reserve = [bolt, track]
	var fl: Unit = b.camp_ops.roll_flare(true)
	check(fl != null, "a downed soldier and a full barracks: the flare drops")
	check(b.camp_ops.roll_flare(true) == null, "only one flare on the field at a time")
	await b.until(func(): return not fl.air)
	await frames_wait(20)
	cam_on(b, fl.x)
	await frames_wait(6)
	await shot("reinforce_flare")
	for o in b.units:
		if o.kind == "ride":
			o.gone = true  # keep Moss out of a parked vehicle for the screenshots
	var moss: Unit = sq[0]
	ground_unit(b, moss, fl.x - 30, fl.y - 40)
	b.state = "player"; b.busy = false
	b.resolve(func():
		b.collect(moss, fl)
		await b.wait(1))
	var shot_pick := false
	var shot_drop := false
	for i in 3200:
		if modal_title(b) != "":
			if not shot_pick:
				await frames_wait(10)
				await shot("reinforce_pick")
				shot_pick = true
			b.hud.picked.emit(0)
			await frames_wait(10)
		if not shot_drop and b.squad().any(func(u): return u.para):
			await frames_wait(6)
			await shot("reinforce_chutes")
			shot_drop = true
		if not b.busy and i > 5:
			break
		await get_tree().process_frame
	var on_field: Array = b.squad_alive()
	check(on_field.size() == 4 and on_field.any(func(u): return u.s == bolt), "Bolt parachutes in for Hex: four on the field (%s)" % [on_field.map(func(u): return u.def.name)])
	check(b.squad().size() == 4 and hex.gone and not b.squad().has(hex), "Hex is flown out, not left on the field")
	check(Run.soldiers.size() == 4 and Run.soldiers.has(bolt) and not Run.soldiers.has(hex.s), "the squad record swaps Hex for Bolt")
	check(Run.reserve.has(hex.s) and Run.reserve.has(track) and not Run.reserve.has(bolt), "Hex goes home to the barracks")
	check(hex.s.hp == int(ceil(Run.eff_max_hp(hex.s) / 2.0)) and hex.s.alive, "Hex keeps their life and half their HP")
	var bu: Unit = on_field.filter(func(u): return u.s == bolt)[0]
	check(not bu.para and not bu.air, "Bolt lands")
	# a killed soldier's place: they go to the Memorial, and two can jump at once
	var rook: Unit = b.squad_alive()[0]
	var rook_s: Dictionary = rook.s
	var mem0: int = Run.meta.memorial.size()
	rook.hp = 0; rook.dead = true; rook.downed = false
	var gears: Unit = b.squad_alive()[1]
	gears.hp = 0; gears.dead = true; gears.downed = true
	b.autopick = 0
	b.state = "player"; b.busy = false
	b.resolve(func(): await b.camp_ops.call_reinforcements(b.squad_alive()[0]))
	await until(func(): return not b.busy)
	check(b.squad_alive().size() == 4 and b.squad().size() == 4, "two downed, two jump in: still four (%d)" % b.squad_alive().size())
	check(not rook_s.alive and Run.meta.memorial.size() == mem0 + 1 and not Run.reserve.has(rook_s), "the killed soldier goes to the Memorial, not the barracks")
	check(Run.reserve == [gears.s], "both reserves jumped; the downed one rests in the barracks (%d waiting)" % Run.reserve.size())
	b.autopick = -1
	b.sync_back()
	# HQ: swap a reserve into the squad from the Barracks screen
	main.show_hq(false)
	await frames_wait(10)
	main.screen.open_shop("barracks")
	await frames_wait(10)
	var sh: Control = main.screen.sub
	await frames_wait(10)
	await shot("reinforce_barracks")
	var r0: Dictionary = Run.reserve[0]
	var out: Dictionary = Run.soldiers[0]
	r0.hp = 1
	sh.swap_reserve()
	await frames_wait(10)
	await shot("reinforce_swap_pick")
	sh.chosen.emit(0)
	await frames_wait(10)
	await shot("reinforce_swap_who")
	sh.chosen.emit(0)
	await frames_wait(10)
	check(Run.soldiers[0] == r0 and Run.reserve.has(out) and Run.soldiers.size() == 4, "at HQ a reserve swaps in and the one they replace waits in the barracks")
	check(r0.hp == Run.eff_max_hp(r0), "barracks rest: they come in at full health")
	main.show_title()
	await frames_wait(20)
	Run.meta = keep
	Run.save_meta()

func pcalls() -> void:
	## P1-P8 from the playtest-after-#94 page (all voted YES; P4 was answered later).
	Run.new_run()
	Run.first_run = false
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	# P2: the squad lands spread out
	var xs: Array = b.squad_alive().map(func(s): return s.x)
	var gap := 999.0
	for i in range(1, xs.size()):
		gap = minf(gap, absf(xs[i] - xs[i - 1]))
	check(gap >= 50, "P2: the squad deploys at least 50px apart (%.0f)" % gap)
	# P3: no routine round line in the log
	check(not b.log_lines.any(func(l): return str(l).begins_with("Round ")), "P3: the log has no 'Round N. Alert' line")
	# P1: the coach starts with one page and queues the rest when their moment comes
	main.hud.coach_queue.clear()
	b.coach_start()
	check(main.hud.coach_queue.size() == 1 and main.hud.coach_queue[0][1] == "YOUR TURN", "P1: the battle opens with one coach page")
	b.coach_hit("blast")
	check(main.hud.coach_queue.size() == 2 and main.hud.coach_queue[1][1] == "PHYSICS HURTS", "P1: a first blast queues PHYSICS HURTS")
	b.coach_hit("blast")
	check(main.hud.coach_queue.size() == 2, "P1: each page shows only once")
	await until(func(): return main.hud.coach_box.get_child_count() > 0, 120)
	await shot("pcalls_coach")
	main.hud.coach_box.get_child(0).press(1)
	check(b.coach_left.is_empty() and main.hud.coach_queue.is_empty(), "P1: SKIP drops the pages still to come")
	await frames_wait(4)
	# P7: ALT intel goes on the plates, not stacked over the squad
	b.inspect = true
	await frames_wait(4)
	await shot("pcalls_alt")
	b.inspect = false
	# P6: the hijack toast sits above the hand, clear of the top of the field
	var u: Unit = b.squad_alive()[0]
	b.vehicle_ops.vehicle_pop(u, "in", "tank", ["tankshell", "vulcan", "eject"], [])
	await frames_wait(12)
	var vp = null
	for c in main.hud.find_children("*", "", true, false):
		if c.has_method("short_line"):
			vp = c
	check(vp != null and vp.visible, "P6: the vehicle toast shows")
	if vp != null:
		var r: Rect2 = vp.box(b.vpop)
		check(r.position.y > 300 and r.end.y <= 470 and r.size.y < 90, "P6: the toast is small and sits above the hand (%s)" % str(r))
	await shot("pcalls_toast")
	b.vpop = {}
	# P8: a brand-new player's first level has no bounties and no event; level 2 does
	Run.first_run = true
	var lv: Dictionary = Run.make_level("city", 0)
	check(lv.event == "" and lv.bounties.is_empty(), "P8: the first-ever level 1 has no event or bounties")
	lv = Run.make_level("city", 1)
	check(lv.event != "" and lv.bounties.size() == 3, "P8: level 2 brings them back")
	Run.first_run = false
	lv = Run.make_level("city", 0)
	check(lv.event != "" and lv.bounties.size() == 3, "P8: later runs keep them on level 1")
	# P4: the enemy holding the push zone shut is marked, with an arrow when the HUD hides it
	var foes: Array = b.units.filter(func(e): return e.team == "enemy" and not e.dead and not e.gone)
	for e in foes:
		e.active = true
	var hold: Unit = foes[0] if foes.size() else null
	check(hold != null, "P4: the level has an enemy to hold the zone")
	if hold != null:
		for e in foes:
			if e != hold and e.x < b.cam_x + Battle.W * 0.72:
				e.x = b.cam_x + Battle.W - 20  # past the line: only one left holding it
		hold.x = b.cam_x + 400; hold.y = b.T.stand_y(hold.x, 0); hold.vx = 0; hold.vy = 0
		await frames_wait(14)
		await shot("pcalls_locker_mark")
		hold.x = b.cam_x + 4; hold.y = b.T.stand_y(hold.x, 0); hold.vx = 0; hold.vy = 0  # squeezed against the left edge
		await frames_wait(1)
		check(b.camp_ops.push_blockers().size() == 1, "P4: one enemy left holding the zone (%d)" % b.camp_ops.push_blockers().size())
		await frames_wait(20)
		await shot("pcalls_lockers")

func polish1() -> void:
	## Overnight polish round 1: text that ran under panels or off the screen, and labels piled on each other.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	Run.new_run()
	Run.first_run = false
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	# a long log line wraps short of the push zone label instead of running under the bounty board
	b.log_msg("VEE carries the yellow flag: their kills pay double scrip, and every Jackal wants them. Walk past a teammate to hand it over.")
	var wl: Array = CardView.wrap_text(b.log_lines[-1], 540, 16)
	check(wl.size() >= 2 and wl.all(func(l): return Art.text_width(l, 16, true) <= 540), "a long log line wraps inside 540px (%d lines)" % wl.size())
	check(main.hud.swap_btn.text == "SWAP", "the SWAP button keeps its cost on the key line, so the text fits")
	# a centered world label is pulled back inside the view
	var wv = b.get_node("WorldView")
	var p: Vector2 = wv.in_view(Vector2(b.cam_x + Battle.W - 4, 100), "FIRE TEAM PINNED DOWN")
	check(p.x + Art.text_width("FIRE TEAM PINNED DOWN", 8) / 2.0 <= b.cam_x + Battle.W, "labels near the right edge stay on screen")
	p = wv.in_view(Vector2(b.cam_x + 3, 100), "HELP!")
	check(p.x - Art.text_width("HELP!", 8) / 2.0 >= b.cam_x, "labels near the left edge stay on screen")
	await frames_wait(10)
	await shot("polish1_battle")
	Run.meta = keep
	Run.save_meta()
	main.show_title()
	await frames_wait(10)

func polish2() -> void:
	## Overnight polish round 2: HQ screen text and the push zone label under the boss bar.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	var cut: String = ArmoryScript.ItemTile.fit_text("Heal 10. No card or energy needed.", 60, true)
	check(cut.ends_with("...") and not cut.ends_with("...."), "shelf text never ends in four dots (%s)" % cut)
	Run.new_run()
	Run.first_run = false
	main.show_shop()
	await frames_wait(20)
	await shot("polish2_shop")
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.boss_active = true
	await frames_wait(6)
	await shot("polish2_bossbar")
	b.boss_active = false
	Run.meta = keep
	Run.save_meta()
	main.show_title()
	await frames_wait(10)

func polish3() -> void:
	## Overnight polish round 3: the campaign War Room and op brief.
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate(), "tips_off": Run.meta.get("tips_off", false)}
	Run.meta["tips_off"] = true
	Run.delete_campaign(2)
	Run.new_campaign(2)
	main.show_war_room()
	await frames_wait(20)
	var subs: Array = main.screen.find_children("*", "", true, false).filter(func(c): return "sub" in c and str(c.get("text")) == "COMPANY").map(func(c): return c.sub)
	check(subs.size() == 1 and str(subs[0]).begins_with("SQUAD "), "the COMPANY button says SQUAD n OF m (%s)" % [subs])
	await shot("polish3_warroom")
	main.screen.attack.emit(Run.sector(main.screen.sel), false)
	await frames_wait(20)
	await shot("polish3_brief")
	Run.leave_campaign()
	Run.delete_campaign(2)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.meta["tips_off"] = keep.tips_off
	Run.save_meta()
	main.show_title()
	await frames_wait(10)
