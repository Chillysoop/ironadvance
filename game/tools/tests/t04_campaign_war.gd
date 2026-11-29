extends "res://tools/tests/t03_detours_picks.gd"
## Test scenarios, part 4: newplayer8, kpicks, bossbot, bcalls, campsweep, campaignplay, campfix, wardeep, warplus, warpeople, warstory, warfront, warpincer, warmap, company, drowncamp, worms. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


func newplayer8() -> void:
	## New-player playtest 8 (2026-11-28) fixes: DONE stamp, JET vs hint strip, coach after boot camp,
	## shop "suits" faces, supply drop FOUND, pinned fire team label.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	var keep_trained = Run.meta.get("trained", null)
	# ---- jet lesson: boots full, no move left, nothing in hand -> not stamped DONE
	main.start_training(5)
	var b: Battle = await lesson_battle(5)
	var u: Unit = b.sel
	u.move_left = 0
	check(u.fuel_max > 0 and u.fuel == u.fuel_max, "the jet lesson's soldier wears full Jet Boots")
	var tag = load("res://scripts/hud.gd").Tag.new()
	check(tag.jets_ready(u), "full Jet Boots count as something left to do on the squad tag (no DONE stamp)")
	u.fuel = 0
	check(not tag.jets_ready(u), "empty boots: the tag may stamp DONE again")
	u.fuel = u.fuel_max
	tag.free()
	b.toggle_jet()
	await frames_wait(3)
	var h: String = main.hud.hint_text()
	check(h.begins_with("JET BOOTS"), "arming the boots shows the JET hint (%s)" % h)
	await shot("np8_jet_hint")
	b.jet_armed = false
	# ---- hop hint in boot camp doesn't talk about the push zone
	main.start_training(3)
	b = await lesson_battle(3)
	b.card_idx = 0
	await frames_wait(2)
	check(not main.hud.hint_text().contains("push zone"), "boot camp's Hop hint leaves the push zone out (%s)" % main.hud.hint_text())
	b.card_idx = -1
	# ---- the first op's coach skips what boot camp taught
	Run.meta["trained"] = true
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	b = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	b.coach_start()
	check(not b.coach_left.has("start") and not b.coach_left.has("card") and not b.coach_left.has("walk") and b.coach_left.has("end") and b.coach_left.has("blast"), "after boot camp the coach keeps only ENEMY TURN and PHYSICS (%s)" % [b.coach_left.keys()])
	Run.meta.erase("trained")
	b.coach_start()
	check(b.coach_left.has("card") and b.coach_left.has("walk"), "without boot camp every page is still there")
	if keep_trained != null:
		Run.meta["trained"] = keep_trained
	main.hud.coach_queue.clear()
	# ---- a pinned fire team's call is drawn late, over crates and bodies
	var wv = b.get_node("WorldView") if b.has_node("WorldView") else null
	if wv == null:
		for c in b.get_children():
			if c.get("late_words") != null:
				wv = c
	check(wv != null and wv.get("late_words") is Array, "the world view keeps a late-drawn word list")
	# ---- supply drop: nobody is marked FOUND
	var it: Dictionary = {"id": Data.ITEMS.keys()[0], "tier": 1}
	var gp = load("res://scripts/gear_pick.gd").new()
	gp.title = "SUPPLY DROP: TEST"
	check(gp.title.begins_with("SUPPLY DROP"), "a supply drop's gear panel title starts SUPPLY DROP, which hides FOUND")
	gp.free()
	# ---- QM: the faces under a card explain themselves on hover
	Run.new_run()
	main.show_shop()
	await frames_wait(4)
	var zs: Array = Tip.zones.get(main.screen.get_instance_id(), [])
	check(zs.any(func(z): return str(z.title).begins_with("SUITS ")), "the QM's faces under a card have a SUITS hover (%d zones)" % zs.size())
	await shot("np8_shop")

func kpicks() -> void:
	## K1-K4, K6-K8 from the thorough playtest page (2026-11-27).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# ---- K1: a boardwalk cracks, sags, warns, and only then drops
	var T := Terrain.new(null)
	var W: Dictionary = {}
	for sd in range(900, 940):
		Run.seed_val = sd
		var lvl := Run.make_level("delta", 1)
		T = Terrain.new(null)
		T.build(lvl)
		var far: Array = T.walks.filter(func(w): return w.x0 > T.firm_x1 + 100)
		if far.size():
			W = far[0]
			break
	check(not W.is_empty(), "K1: a Delta level has boardwalks over its pits")
	if not W.is_empty():
		var mx: float = (W.x0 + W.x1) / 2.0
		var py: float = W.y0 + 2
		check(W.hp == Terrain.WALK_HP and T.solid(mx, py), "K1: a fresh boardwalk is whole")
		T.carve(mx, py, 4, null)
		check(W.hp == Terrain.WALK_HP and T.solid(mx, py), "K1: a bullet chip doesn't wear it")
		T.carve(mx, py, 30, null)
		check(W.hp == Terrain.WALK_HP - 1 and T.solid(mx, py), "K1: a blast cracks it, and the planks hold (%d)" % W.hp)
		T.carve(mx - 10, py, 30, null)
		T.carve(mx + 10, py, 30, null)
		check(W.hp == 0 and T.solid(mx, py), "K1: three blasts and it's about to go, but still there (%d)" % W.hp)
		T.drop_walk(W)
		check(not T.solid(mx, py) and W.hp < 0, "K1: then it drops")
	# in battle: the warning, then the drop when the enemy moves
	Run.seed_val = 901
	var lv := Run.make_level("delta", 1)
	lv["event"] = ""; lv["encounter"] = ""
	lv.erase("remix"); lv.erase("rare"); lv.erase("road")
	Run.level = lv
	var b: Battle = main.start_battle(1, lv)
	await until(func(): return b.state == "player" and not b.busy)
	var walks: Array = b.T.walks.filter(func(w): return w.x0 > 300)
	if walks.size():
		var w: Dictionary = walks[0]
		var wx: float = (w.x0 + w.x1) / 2.0
		cam_on(b, wx)
		for k in Terrain.WALK_HP:
			b.T.carve(wx + (k - 1) * 8, w.y0 + 2, 28, null)
		await frames_wait(20)
		await shot("kpicks_walk_warn")
		check(int(w.hp) == 0 and b.T.solid(wx, w.y0 + 2), "K1: in battle it shows FALLS NEXT ROUND and holds through your turn")
		await b.drop_walks()
		check(not b.T.solid(wx, w.y0 + 2), "K1: it gives way at the start of the enemy phase")
	main.clear()
	# ---- K2: the volcano's bedrock floor
	Run.seed_val = 905
	var vl := Run.make_level("volcano", 2)
	var VT := Terrain.new(null)
	VT.build(vl)
	check(VT.floor_row > 0, "K2: the volcano has a bedrock floor")
	var fx := 0.0
	for x in range(700, 3000, 40):
		var pit := false
		for p in VT.pits:
			if x >= p[0] - 20 and x < p[1] + 20:
				pit = true
		if not pit and VT.solid(x, Data.WATER_Y - 10):
			fx = x
			break
	check(fx > 0, "K2: found solid ground over the floor")
	for k in 12:
		VT.carve(fx, VT.ground_at(fx) + 4, 34, null)
	check(VT.solid(fx, Data.WATER_Y - 10) and VT.solid(fx, VT.floor_row * Terrain.CELL + 2), "K2: a dozen blasts can't dig through it (ground now %d)" % int(VT.ground_at(fx)))
	# ---- K3: campaign Act III on gets the floor; Act I and quick runs don't
	var dl := Run.make_level("desert", 1)
	var DT := Terrain.new(null)
	DT.build(dl)
	check(DT.floor_row == 0, "K3: a quick-run desert has no floor (Worms rules)")
	dl["act"] = 1
	DT = Terrain.new(null); DT.build(dl)
	check(DT.floor_row == 0, "K3: nor does Act II")
	dl["act"] = 2
	DT = Terrain.new(null); DT.build(dl)
	check(DT.floor_row > 0, "K3: Act III does")
	# ---- K4: the bosses evened out
	check(Data.RAIL_DMG == 18 and Data.BROOD_PHASE1 == 1, "K4: rail shot 18, one Skitter a hatch in phase 1")
	check(absf(float(Data.ETYPES.stormcrow.hp_k) - 1.56) < 0.01 and absf(float(Data.ETYPES.serpent.hp_k) - 1.32) < 0.01, "K4: Stormcrow and the Serpent +20%% HP")
	# ---- K7: run order cards explain their terms
	var terms: Array = Data.run_terms_in(Run.run_order_text("ironwill")).map(func(k): return k.name)
	check(terms.has("DOG TAG"), "K7: IRON WILL explains DOG TAG (%s)" % str(terms))
	terms = Data.run_terms_in(Run.run_order_text("warchest")).map(func(k): return k.name)
	check(terms.has("SCRIP"), "K7: WAR CHEST explains SCRIP (%s)" % str(terms))
	Run.new_run()
	Run.run_order_offer = ["warchest", "ironwill", "medics"]
	main.show_orders()
	await frames_wait(10)
	var scr: Array = [main.screen] if main.screen != null and main.screen.get("mode") == "orders" else []
	if scr.size():
		var r: Rect2 = scr[0].order_card(1)
		Input.warp_mouse((r.position + r.size / 2.0) * 1.5)
		await frames_wait(12)
		check(scr[0].order_tip != null, "K7: hovering an order card shows the bubbles")
		await shot("kpicks_orders_tip")
	else:
		check(false, "K7: the orders screen opens")
	main.clear()
	# ---- K8: holds field a grenadier, not a mortar crew
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate()}
	Run.delete_campaign(2)
	Run.new_campaign(2)
	b = await op_battle("hold")
	var mc := b.mk_enemy("mortarcrew", b.world_w * 0.6, b.T.ground_at(b.world_w * 0.6))
	b.units.append(mc)
	b.camp_ops.place_job()
	check(not b.units.any(func(e): return e.type == "mortarcrew" and not e.dead), "K8: a hold op has no mortar crew")
	check(b.units.any(func(e): return e.type == "nade" and absf(e.x - b.world_w * 0.6) < 2), "K8: a grenadier stands in its place")
	main.clear()
	Run.leave_campaign()
	Run.delete_campaign(2)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq

func bossbot() -> void:
	## The autoplayer against each epic boss: a short level (start + the boss arena) in a biome
	## whose pool has that boss, the squad levelled as if it cleared the levels before (--start=N,
	## default 1 = level 2). One [bb] JSON line per fight. --boss=a,b --seed=N --runs=K
	playtest_debug = true
	var pool := {}
	for bio in Data.BOSS_POOLS:
		for bs in Data.BOSS_POOLS[bio]:
			if not pool.has(bs):
				pool[bs] = bio
	var list: Array = Array(boss_arg.split(",")) if boss_arg != "" else pool.keys()
	var tier := maxi(1, start_arg)
	for bs in list:
		for r in runs_arg:
			seed(seed_arg * 1000 + r)
			Run.new_run()
			Run.first_run = false
			for x in Run.soldiers:
				for k in 4 * tier:
					x.lvl += 1
					x.xp = Run.xp_floor(x)
					var opts := Run.level_options(x)
					Run.apply_option(x, opts[randi() % opts.size()])
				x.hp = Run.eff_max_hp(x)
			Run.mission = tier
			var lv := Run.make_level(biome_arg if biome_arg != "" else pool.get(bs, "desert"), tier)
			lv.boss = bs
			lv.segments = [lv.segments[0], lv.segments.back()]
			lv.detours = []
			Run.level = lv
			var ms0 := Time.get_ticks_msec()
			var ok := await bot(tier, 40, false, lv)
			var row := bot_stats.duplicate()
			row.erase("round_hp")
			row.merge({"boss": bs, "biome": lv.biome, "seed": seed_arg, "run": r, "won": ok, "secs": (Time.get_ticks_msec() - ms0) / 1000.0})
			print("[bb] ", JSON.stringify(row))
			await shot("bb_%s_s%d_r%d" % [bs, seed_arg, r])

func bcalls() -> void:
	## B1-B6 from the balance pass page (all voted YES). B6 is the bot itself: see bot() and bot_shop().
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	# B1: a softer level 1 Boar; later levels keep theirs
	check(Data.LEVELS[0].boss_hp == 100 and Data.LEVELS[0].plate == 30, "B1: the level 1 Boar has 100 HP and 30 plate")
	check(Data.LEVELS[1].boss_hp == 160 and Data.LEVELS[2].boss_hp == 210, "B1: the level 2 and 3 Boars are unchanged")
	Run.new_run()
	Run.mission = 0
	Run.level = Run.make_level("jungle", 0)
	check(int(Run.level.boss_hp) == 100 and int(Run.level.plate) == 30, "B1: a level 1 jungle builds the softer Boar")
	# B2 + B3 in a real battle (with the plain Boar: V5's Mortar Boar fires smaller shells)
	Run.level.boar_kit = "standard"
	var b: Battle = main.start_battle(0, Run.level)
	await frames_wait(20)
	var sq := b.squad_alive()
	var xp0: Array = sq.map(func(u): return int(u.s.xp))
	var foe: Unit = b.units.filter(func(o): return o.team == "enemy" and not o.dead and o.type != "boss" and not o.heavy)[0]
	b.damage(foe, 999, sq[0])
	await frames_wait(5)
	check(foe.dead, "B3: the %s is down" % foe.type)
	check(int(sq[0].s.xp) > xp0[0], "B3: the killer gets the kill's XP")
	var shared := true
	for i in range(1, sq.size()):
		shared = shared and int(sq[i].s.xp) >= xp0[i] + 1
	check(shared, "B3: every other soldier still standing gets a share (%s -> %s)" % [xp0, sq.map(func(u): return int(u.s.xp))])
	check(int(sq[1].s.xp) - xp0[1] < int(sq[0].s.xp) - xp0[0], "B3: the share is smaller than the killer's XP")
	var bo: Unit = b.units.filter(func(o): return o.type == "boss")[0]
	bo.x = b.cam_x + 560
	bo.y = b.T.stand_y(bo.x, 0)
	sq[0].x = b.cam_x + 300
	sq[0].y = b.T.stand_y(sq[0].x, 0)
	b.alert = 10
	b.vharr_ai.boss_act(bo)
	await until(func(): return b.projs.any(func(pr): return pr.kind == "shell" and pr.owner == bo), 400)
	var sh_p: Array = b.projs.filter(func(pr): return pr.kind == "shell" and pr.owner == bo)
	check(sh_p.size() > 0 and int(sh_p[0].dmg) == 11, "B2: the Boar's shell stays at 11 at alert 10 (%s)" % [sh_p.map(func(pr): return pr.dmg)])
	await shot("bcalls_boar")
	main.show_title()
	await frames_wait(10)
	# B4: Mudflat Landing is plain; the rest of Act I keeps its mini-boss rolls and events
	Run.delete_campaign(6)
	Run.new_campaign(6)
	for i in 5:
		Run.start_op(Run.sector("d1"))
		check(not Run.level.walker and Run.level.event == "", "B4: Mudflat Landing has no mini-boss and no event (try %d)" % i)
	var ev := 0
	for i in 10:
		var lv := Run.make_op(Run.sector("d2"))
		ev += 1 if lv.event != "" else 0
	check(ev == 10, "B4: other Act I sectors still roll an event (%d of 10)" % ev)
	# M1-M3: Mudflat Landing meets the level 1 Boar after a second camp, and never the river's mortar crew
	for i in 12:
		var lv := Run.make_op(Run.sector("d1"))
		check(lv.boss_hp == Data.LEVELS[0].boss_hp and lv.plate == Data.LEVELS[0].plate, "M1: Mudflat's Boar is %d / %d" % [lv.boss_hp, lv.plate])
		check(lv.segments.size() == 7 and lv.segments.count("camp") == 2 and lv.segments[5] == "camp", "M2: the full layout with a camp before the Boar %s" % str(lv.segments))
		check(not lv.segments.has("river"), "M3: no river stretch %s" % str(lv.segments))
	var lv2 := Run.make_op(Run.sector("d3"))
	check(lv2.boss_hp == Data.ACTS[0].boss_hp and lv2.segments.size() == 6, "other Act I sectors keep their short layout and numbers")
	check(not Data.LEVELS[1].pool.has("volcano") and Data.LEVELS[2].pool.has("volcano"), "V3: no volcano until level 3")
	Run.leave_campaign()
	Run.delete_campaign(6)
	# B5: the Drill Sergeant trains a soldier who is behind, picked like a level-up
	Run.new_run()
	Run.scrip = 500
	Run.soldiers[0].lvl = 5
	Run.soldiers[0].xp = Run.xp_floor(Run.soldiers[0])
	check(not Run.drill_ok(Run.soldiers[0]) and Run.drill_ok(Run.soldiers[1]), "B5: only soldiers below the squad's top level can be drilled")
	main.show_hq(false)
	await frames_wait(10)
	main.screen.open_shop("barracks")
	await frames_wait(10)
	await shot("bcalls_barracks")
	var sh: Control = main.screen.sub
	var l1: int = Run.soldiers[1].lvl
	sh.drill()
	await frames_wait(10)
	check(sh.chooser != null, "B5: the drill asks who")
	sh.chosen.emit(1)
	await frames_wait(10)
	await shot("bcalls_drill_pick")
	check(sh.chooser != null, "B5: then shows level-up options")
	sh.chosen.emit(0)
	await frames_wait(10)
	check(Run.soldiers[1].lvl == l1 + 1 and Run.scrip == 500 - Services.price(Data.DRILL_PRICE), "B5: one level for %d scrip (lv %d, scrip %d)" % [Data.DRILL_PRICE, Run.soldiers[1].lvl, Run.scrip])
	check(Run.soldiers[1].xp == Run.xp_floor(Run.soldiers[1]), "B5: XP sits at the new level's floor")
	await shot("bcalls_drilled")
	# B6: the bot spends at HQ
	Run.new_run()
	Run.scrip = 900
	Run.soldiers[0].lvl = 6
	Run.soldiers[2].tags = 0
	var spent := bot_shop()
	check(spent.tags == 2 and spent.drill > 0 and spent.cards > 0, "B6: the bot buys tags, drills and cards (%s)" % [spent])
	main.show_title()
	await frames_wait(5)
	Run.meta = keep
	Run.save_meta()

func campsweep() -> void:
	## Balance pass: the bot plays a fresh campaign op by op (stronghold as soon as it opens, else the
	## first open sector) and prints one [cp] JSON line per op. --seed=N --runs=K (K = ops). Slots 6-8,
	## one per seed, so three sweeps can run side by side.
	playtest_debug = true
	seed(seed_arg * 1000)
	var slot := 6 + seed_arg % 3
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate()}
	Run.delete_campaign(slot)
	Run.new_campaign(slot)
	for n in runs_arg:
		if Run.camp.get("done", false):
			break
		var open: Array = Run.act().sectors.filter(func(sc): return Run.sector_open(sc) and not Run.sector_held(sc.id))
		if open.is_empty():
			break
		var fort: Array = open.filter(func(sc): return sc.get("stronghold", false))
		var sc: Dictionary = fort[0] if fort.size() else open[0]
		var act0 := int(Run.camp.act)
		var scrip0 := Run.scrip
		Run.start_op(sc)
		Run.roll_intel()
		var lv: Dictionary = Run.current_mission()
		pt_tag = "cp_s%d_o%d" % [seed_arg, n]
		var ms0 := Time.get_ticks_msec()
		var won := await bot(int(Run.act().tier), 70, false, lv)
		var row := bot_stats.duplicate()
		row.erase("round_hp")
		row.merge({"seed": seed_arg, "op": n, "act": act0, "sector": sc.id, "job": lv.get("job", ""), "biome": lv.get("biome", ""), "stronghold": sc.get("stronghold", false),
			"secs": (Time.get_ticks_msec() - ms0) / 1000.0, "scrip_in": scrip0, "scrip_out": Run.scrip, "lv": Run.soldiers.map(func(x): return x.lvl),
			"hp_out": Run.soldiers.map(func(x): return x.hp if x.alive else -1)})
		print("[cp] ", JSON.stringify(row))
		var st: Dictionary = Run.history[-1] if Run.history.size() else {"won": won}
		main.campaign_home(st)
		await frames_wait(10)
		bot_shop()
	print("[cp] done act %d ops %d held %d" % [int(Run.camp.act), int(Run.camp.ops), Run.camp.held.size()])
	Run.leave_campaign()
	Run.delete_campaign(slot)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.save_meta()

func campaignplay() -> void:
	## Autoplays a whole campaign through the real screens: War Room, brief, the bot's op, the
	## result, HQ news and pick queue, salvage spent on the upgrade board, act by act to the ending.
	## A sector the bot loses three times is booked as taken so the war keeps moving ([forced]).
	## One [cp] JSON line per op. --seed=N
	playtest_debug = true
	seed(seed_arg)
	var slot := 5 + seed_arg
	Run.delete_campaign(slot)
	var keep := Run.meta.duplicate(true)
	Run.new_campaign(slot)
	main.show_hq(false)
	await frames_wait(20)
	await shot("cp_hq_start")
	var losses := {}
	var shots := {}
	var ms_war := Time.get_ticks_msec()
	for n in 80:
		if Run.camp.get("done", false):
			break
		main.show_war_room()
		await frames_wait(8)
		var A: Dictionary = Run.act()
		if not shots.has("room%d" % int(Run.camp.act)):
			shots["room%d" % int(Run.camp.act)] = true
			await shot("cp_room_act%d" % int(Run.camp.act))
		var open: Array = A.sectors.filter(func(sc): return Run.sector_open(sc))
		var bon: Array = A.sectors.filter(func(sc): return Run.sector_held(sc.id) and Run.bonus_at(sc) != "")
		var sc: Dictionary
		var forts: Array = open.filter(func(x): return x.get("stronghold", false))
		if forts.size():
			sc = forts[0]
		elif bon.size() and randf() < 0.5:
			sc = bon[0]
		elif open.size():
			sc = open[randi() % open.size()]
		else:
			print("[cp] stuck: nothing open in act %d" % int(Run.camp.act))
			break
		var key := Run.sec_key(sc.id)
		if int(losses.get(key, 0)) >= 3 and Run.bonus_at(sc) == "":
			print("[forced] %s" % key)
			Run.start_op(sc)
			var res := Run.op_over(true)
			Run.after_op({"won": true, "op": res})
			losses.erase(key)
			continue
		main.screen.attack.emit(sc, false)
		await frames_wait(6)
		var lv: Dictionary = Run.current_mission()
		var before := {"scrip": Run.scrip, "sal": int(Run.meta.salvage), "co": Run.company().size()}
		pt_tag = "cp%d_op%d" % [seed_arg, n]
		var ms0 := Time.get_ticks_msec()
		var ok := await bot(int(A.tier), 70, false, lv)
		await frames_wait(6)
		var st: Dictionary = Run.history.back() if Run.history.size() else {}
		if not shots.has("res%d" % int(Run.camp.act)):
			shots["res%d" % int(Run.camp.act)] = true
			await shot("cp_result_act%d" % int(Run.camp.act))
		if not ok:
			losses[key] = int(losses.get(key, 0)) + 1
		main.campaign_home(st)
		await frames_wait(10)
		if main.screen is WarRoomScriptRef.PickQueue:
			if not shots.has("picks"):
				shots["picks"] = true
				await shot("cp_picks")
			while main.screen is WarRoomScriptRef.PickQueue and Run.pending_picks().size():
				main.screen.pick(randi() % main.screen.opts.size())
				await frames_wait(2)
			await frames_wait(4)
		# spend salvage on the upgrade board, cheapest first
		var bought := []
		for _i in 6:
			var bs: Array = Run.hq_buildings().filter(func(B): return Run.hq(B.id) < 3 and int(Run.meta.salvage) >= Data.HQ_COST[Run.hq(B.id)])
			if bs.is_empty():
				break
			bs.sort_custom(func(a, b): return Run.hq(a.id) < Run.hq(b.id))
			Run.hq_upgrade(bs[0].id)
			bought.append(bs[0].id)
		var row := {"n": n, "act": int(Run.camp.act), "sec": sc.id, "job": lv.get("job", ""), "bonus": lv.get("bonus", ""), "won": ok,
			"rounds": bot_stats.get("rounds", 0), "kills": bot_stats.get("kills", 0), "downs": bot_stats.get("downs", 0), "fallen": bot_stats.get("fallen", []),
			"secs": (Time.get_ticks_msec() - ms0) / 1000.0, "scrip": [before.scrip, Run.scrip], "sal": [before.sal, int(Run.meta.salvage)],
			"co": [before.co, Run.company().size()], "bought": bought, "op": st.get("op", {}), "news": main.screen.get("news") if main.screen.get("news") != null else [],
			"ranks": Run.company().map(func(s): return Run.rank(s)), "lv": Run.company().map(func(s): return s.lvl), "decks": Run.soldiers.map(func(s): return s.deck.size()),
			"stash": Run.stash.size(), "mem": Run.meta.memorial.size()}
		print("[cp] ", JSON.stringify(row))
		if not shots.has("home%d" % int(Run.camp.act)):
			shots["home%d" % int(Run.camp.act)] = true
			await frames_wait(20)
			await shot("cp_home_act%d" % int(Run.camp.act))
	print("[cp] war over done=%s ops=%d mins=%.1f" % [Run.camp.get("done", false), int(Run.camp.ops), (Time.get_ticks_msec() - ms_war) / 60000.0])
	if Run.camp.get("done", false):
		main.show_ending()
		await frames_wait(20)
		await shot("cp_ending")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(slot)
	Run.meta = keep
	Run.save_meta()

func campfix() -> void:
	## Bugs from the 2026-10-29 campaign autoplay: the Slug rolling into the water froze the enemy
	## phase, and a campaign paradrop could put a second soldier of one class in the squad.
	var keep := Run.meta.duplicate(true)
	Run.new_run()
	var b: Battle = main.start_battle(0)
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	b.vtech.call_slug(b.squad()[0])
	var sl: Unit = b.units.back()
	await until(func(): return not sl.air, 600)
	var done := {"v": false}
	(func(): await b.vtech.slug_act(sl); done.v = true).call()
	await frames_wait(2)
	sl.y = Battle.WATER_Y + 3  # off the lip and into the water mid-rush
	var ok := await until(func(): return done.v, 600)
	check(ok and sl.sunk, "a Slug that rolls into the water ends its attack (sunk %s)" % sl.sunk)
	main.show_title()
	await frames_wait(5)
	# campaign paradrop: the bench only sends a class the squad is missing
	Run.delete_campaign(9)
	Run.new_campaign(9)
	var twin: Dictionary = Run.soldiers[0].duplicate(true)
	twin.def = twin.def.duplicate()
	twin.def.name = "TWIN"
	Run.roster.append(twin)
	b = main.start_battle(0)
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var sq: Array = b.squad()
	var other: Unit = sq.filter(func(u): return u.s.key != twin.key)[0]
	b.kill(other, null)
	await until(func(): return other.dead, 120)
	await b.camp_ops.call_reinforcements(b.squad_alive()[0])
	var keys: Array = Run.soldiers.map(func(x): return x.key)
	check(not Run.soldiers.has(twin), "no bench soldier of a class already in the squad jumps in (%s)" % [keys])
	var same: Unit = b.squad().filter(func(u): return u.s.key == twin.key and not u.gone)[0]
	b.kill(same, null)
	await until(func(): return same.dead, 120)
	await b.camp_ops.call_reinforcements(b.squad_alive()[0])
	keys = Run.soldiers.map(func(x): return x.key)
	check(Run.soldiers.has(twin), "the bench soldier jumps in for a downed soldier of their own class")
	var uniq := {}
	for k in keys:
		uniq[k] = true
	check(uniq.size() == keys.size(), "the squad is still one of each class (%s)" % [keys])
	# an escort's truck rolling counts as moving the line; digging in on a hold is not a stall
	b = await op_battle("escort")
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var tr = b.camp_ops.truck()
	b.rounds_since_scroll = 5
	var tx0: float = tr.x
	await b.camp_ops.job_round()
	check(tr.x > tx0 and b.rounds_since_scroll == 0, "the truck rolling resets the stall clock (x %d -> %d, stall %d)" % [int(tx0), int(tr.x), b.rounds_since_scroll])
	b = await op_battle("hold")
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	b.job_st["on"] = true
	b.job_st["left"] = 4
	b.rounds_since_scroll = 1
	await b.foe_ai.enemy_phase()
	check(b.rounds_since_scroll == 1, "holding the far end doesn't stall the line (%d)" % b.rounds_since_scroll)
	# a radio call still going when the War Room opens moves off the sector panel
	main.show_hq(false)
	main.call_in(Run.radio_after({"won": true}))
	await frames_wait(10)
	main.show_war_room()
	await frames_wait(40)
	var oc: Control = main.call_layer.get_child(0)
	await shot("cf_room_call")
	check(not oc.get_global_rect().intersects(Rect2(690, 80, 254, 396)), "the radio call sits clear of the War Room's sector panel (%s)" % oc.get_global_rect())
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func wardeep() -> void:
	## Campaign ideas W1, W4, W6, W12: two ways into every act, fortifying held sectors, new bonus
	## ops, and the War Book's act challenges.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	for a in Data.ACTS.size():
		var lz_links: Array = Data.ACTS[a].sectors.filter(func(sc): return sc.links.has("lz"))
		check(lz_links.size() >= 2, "act %d has two ways in (%s)" % [a + 1, lz_links.map(func(sc): return sc.id)])
	# W4: fortify an income sector and a perk sector
	Run.camp.held.append(Run.sec_key("d1"))
	Run.camp.held.append(Run.sec_key("d2"))
	check(Run.income().scrip == 20, "Mudflat Landing pays 20 before fortifying (%s)" % [Run.income()])
	Run.scrip = 2000
	check(Run.fortify(Run.sector("d1")) and Run.scrip == 2000 - Data.FORTIFY_COST[0], "fortifying costs %d scrip (%d left)" % [Data.FORTIFY_COST[0], Run.scrip])
	check(Run.income().scrip == 30, "rank 1 pays half again (%s)" % [Run.income()])
	Run.fortify(Run.sector("d1"))
	Run.fortify(Run.sector("d1"))
	check(Run.income().scrip == 50 and Run.fort("0:d1") == 3, "rank 3 pays 50 (%s)" % [Run.income()])
	check(not Run.fortify(Run.sector("d1")) and Run.fortify_block(Run.sector("d1")) == "FULLY FORTIFIED", "three ranks at most")
	check(Run.fortify_block(Run.sector("j1")) == "HOLD IT FIRST", "only held sectors can be fortified")
	check(Run.perk_power("aid") == 1 and Run.hq("mess") == 1, "Rice Terraces' Field Hospital works in act I")
	main.show_war_room()
	await frames_wait(5)
	main.screen.sel = "d1"
	main.screen.build()
	await frames_wait(10)
	await shot("wd_room_fort")
	check(main.screen.fort_btn != null and main.screen.fort_btn.disabled, "the War Room shows a maxed FORTIFY button on a held sector")
	main.screen.sel = "d2"
	main.screen.build()
	await frames_wait(5)
	main.screen.fort_btn.pressed.emit()
	await frames_wait(5)
	await shot("wd_room_perk")
	check(Run.fort("0:d2") == 1, "the FORTIFY button fortifies the selected sector")
	Run.camp.act = 1
	check(Run.perk_power("aid") == 1 and Run.hq("mess") == 1, "a fortified perk lasts into act II")
	Run.camp.fort["0:d2"] = 2
	check(Run.hq("mess") == 3, "rank 2 Field Hospital is worth Mess Hall rank 3 (%d)" % Run.hq("mess"))
	Run.camp.fort["0:d2"] = 3
	check(Run.income().salvage >= 1, "rank 3 perk sector pays salvage (%s)" % [Run.income()])
	Run.camp.act = 0
	# W6: the new bonus ops pay their own way
	for kind in ["yard", "column", "crash"]:
		Run.camp.bonus = {"sec": Run.sec_key("d1"), "kind": kind, "left": 2}
		Run.start_op(Run.sector("d1"))
		check(Run.level.bonus == kind and Run.level.job == Data.BONUS_OPS[kind].job, "%s is a %s op" % [kind, Run.level.job])
	Run.camp.bonus = {"sec": Run.sec_key("d1"), "kind": "yard", "left": 2}
	Run.start_op(Run.sector("d1"))
	var b: Battle = main.start_battle(0, Run.level)
	b.mission_over.disconnect(main._on_mission_over)
	await until(func(): return b.state == "player" and not b.busy)
	var sal := int(Run.meta.salvage)
	b.camp_ops.job_reward()
	var job_pay: int = Data.ELITE_SALVAGE if b.job() in ["demolish", "hold"] else 0  # S1: the job's old Bio-parts are salvage now
	check(int(Run.meta.salvage) == sal + Data.BONUS_SALVAGE + job_pay, "a salvage yard pays %d salvage (+%d for the job)" % [Data.BONUS_SALVAGE, job_pay])
	Run.camp.bonus = {"sec": Run.sec_key("d1"), "kind": "column", "left": 2}
	Run.start_op(Run.sector("d1"))
	b.mission = Run.level
	var n0 := Run.company().size()
	b.camp_ops.job_reward()
	check(Run.company().size() == n0 + 1 and Run.company().back().get("spec", "") == "defector", "a defector column brings a Jackal Defector into the company")
	main.show_title()
	await frames_wait(5)
	Run.load_campaign(9)
	Run.camp.bonus = {"sec": Run.sec_key("d1"), "kind": "crash", "left": 2}
	Run.start_op(Run.sector("d1"))
	var k0 := Run.tech_kills("blinker")
	Run.after_op({"won": true, "rounds": 30, "downed_by": {"moss": true}, "kinds": {"blinker": 3}, "op": Run.op_over(true)})
	check(Run.tech_kills("blinker") == k0 + 6, "a crash site counts alien kills double (%d -> %d)" % [k0, Run.tech_kills("blinker")])
	# W12: challenges
	Run.start_op(Run.sector("j1"))
	var stash0 := Run.stash.size() + Run.belt.size()
	var inc := Run.after_op({"won": true, "rounds": 8, "downed_by": {"moss": false}, "op": Run.op_over(true)})
	check(inc.challenges.size() == 2 and Run.camp.chal.has("0:clean") and Run.camp.chal.has("0:fast"), "a quick clean win completes CLEAN SWEEP and BLITZ (%s)" % [inc.challenges])
	check(Run.stash.size() + Run.belt.size() == stash0 + 2, "each challenge puts a Legendary item in the stash")
	Run.start_op(Run.sector("j2"))
	inc = Run.after_op({"won": true, "rounds": 8, "downed_by": {}, "op": Run.op_over(true)})
	check(inc.challenges.is_empty(), "a challenge pays only once")
	for id in ["d3", "j3"]:
		Run.camp.held.append(Run.sec_key(id))
	Run.start_op(Run.sector("boss"))
	inc = Run.after_op({"won": true, "rounds": 20, "downed_by": {"moss": true}, "op": Run.op_over(true)})
	check(Run.camp.chal.has("0:sweep"), "holding every act I sector before the Boar's Den falls completes TOTAL CONTROL (%s)" % [inc.challenges])
	main.show_war_room()
	await frames_wait(5)
	main.screen.book_open = true
	Run.camp.act = 0
	main.screen.build()
	await frames_wait(10)
	await shot("wd_book")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func warplus() -> void:
	## Campaign ideas W2, W8, W10: the act-end ceremony with its MVP's field promotion, the war
	## journal in the War Book and on the ending screen, and the company token driving the map.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	var sq: Array = Run.soldiers.duplicate()
	var st_for := func(won: bool, kills: Dictionary, op: Dictionary) -> Dictionary:
		var xp := {}
		for s in sq:
			xp[s.key] = 10
		return {"won": won, "kills": kills.values().reduce(func(a, b): return a + b, 0), "kills_by": kills, "rounds": 14, "xp": xp, "downed_by": {}, "fallen": [], "op": op}
	# W10: the token drives from the landing zone to the sector before the op starts
	main.show_war_room()
	await frames_wait(5)
	var w = main.screen
	w.sel = "d1"
	w.build()
	var t0: Vector2 = w.tok
	w.go_btn.pressed.emit()
	await frames_wait(8)
	await shot("wp_drive")
	check(w.tok != t0 and w.tok_path.size() > 0, "the company token drives toward the sector (%s -> %s)" % [t0, w.tok])
	var ok := await until(func(): return main.screen != w, 400)
	check(ok and main.screen.get("mode") == "brief", "the op starts when the token arrives")
	main.show_hq(false)
	await frames_wait(3)
	Run.level = {}
	# W8: ops go into the journal
	Run.start_op(Run.sector("d1"))
	Run.after_op(st_for.call(true, {sq[0].key: 9, sq[1].key: 2}, Run.op_over(true)))
	Run.start_op(Run.sector("d2"))
	Run.after_op(st_for.call(false, {sq[0].key: 3}, Run.op_over(false)))
	var j: Array = Run.camp.get("journal", [])
	check(j.size() == 2 and j[0].sec == "MUDFLAT LANDING" and j[0].won and not j[1].won and j[0].squad.size() == 4, "each op is written in the journal (%s)" % [j])
	check(Run.camp.tried.has("0:d2") and not Run.sector_held("d2"), "a failed sector is remembered as fought over")
	main.show_war_room()
	await frames_wait(5)
	check(main.screen.tok == main.screen.node_pos(Run.sector("d2")) or main.screen.tok == main.screen.lz_pos(), "the token waits where the company last went")
	main.screen.book_open = true
	main.screen.book_tab = 1
	main.screen.build()
	await frames_wait(10)
	await shot("wp_journal")
	# W2: the stronghold falls and the act gets its ceremony
	for id in ["d2", "d3"]:
		Run.camp.held.append(Run.sec_key(id))
	Run.start_op(Run.sector("boss"))
	var rk0 := Run.rank(sq[0])
	var st: Dictionary = st_for.call(true, {sq[0].key: 6, sq[2].key: 1}, Run.op_over(true))
	main.campaign_home(st)
	await frames_wait(140)
	await shot("wp_act_end")
	check(main.screen is WarRoomScriptRef.ActEndScreen, "beating the stronghold opens the act-end ceremony")
	check(main.screen.mvp == sq[0] and int(sq[0].get("field", 0)) == 1, "the act's top killer is its MVP with a field promotion (%s)" % main.screen.mvp.def.name)
	main.screen.done.emit()
	await frames_wait(5)
	check(main.screen is WarRoomScriptRef.PickQueue, "the field promotion is picked after the ceremony")
	var offers := Run.promo_offers(sq[0])
	check(offers == Data.PROMO_OFFERS[clampi(Run.rank(sq[0]), 1, 4)], "a field promotion offers the current rank's picks (%s)" % [offers])
	await shot("wp_field_promo")
	while main.screen is WarRoomScriptRef.PickQueue and Run.pending_picks().size():
		main.screen.pick(0)
		await frames_wait(2)
	check(not sq[0].has("field") and not sq[0].has("promo") and Run.rank(sq[0]) == rk0, "the field promotion is used up without changing rank")
	# the ending screen shows the journal too
	Run.camp.done = true
	main.show_ending()
	await frames_wait(5)
	main.screen.show_j = true
	main.screen.build()
	await frames_wait(10)
	await shot("wp_ending_journal")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func warpeople() -> void:
	## Campaign ideas W3, W5, W7: nemesis officers who get away and come back, personal orders with
	## titles, and battle buddies.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	# W3: the hunt's target survives the op and gets away
	Run.camp.held.append(Run.sec_key("d1"))
	var sc: Dictionary = Run.sector("d2").duplicate()
	sc["job"] = "hunt"
	Run.level = Run.make_op(sc)
	var b: Battle = main.start_battle(0, Run.level)
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var q: Array = b.units.filter(func(e): return e.fl.has("quarry"))
	check(q.size() == 1, "a hunt has its named target (%s)" % [q.map(func(e): return e.fl.quarry)])
	var qname: String = q[0].fl.quarry
	b.mission_over.emit(false)
	await frames_wait(5)
	var st: Dictionary = Run.history.back()
	check(st.get("nemesis_escaped", {}).get("name", "") == qname, "the target still standing gets away (%s)" % [st.get("nemesis_escaped")])
	main.campaign_home(st)
	await frames_wait(10)
	var nem := Run.next_nemesis()
	check(nem.get("name", "") == qname and int(nem.rank) == 1, "they're on the books as a nemesis (%s)" % [nem])
	check(main.screen.get("news") != null and main.screen.news.any(func(l): return l.contains(qname)), "HQ news says they got away")
	# they come back on the next op, tougher
	Run.start_op(Run.sector("d1"), false)
	check(Run.level.get("nemesis", {}).get("name", "") == qname, "the next op has the nemesis waiting")
	Run.start_op(Run.sector("d1"), true)
	check(not Run.level.has("nemesis"), "a patrol doesn't")
	Run.start_op(Run.sector("d3"))
	main.show_brief()
	await frames_wait(10)
	await shot("pp_brief_nemesis")
	b = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var n: Array = b.units.filter(func(e): return e.fl.has("nemesis"))
	check(n.size() == 1 and n[0].fl.quarry.contains("THE SCARRED") and n[0].elite != "", "the nemesis is back with a scar and an elite trick (%s %s hp %d)" % [n[0].fl.quarry if n.size() else "-", n[0].elite if n.size() else "", n[0].hp if n.size() else 0])
	cam_on(b, n[0].x - 300)
	await frames_wait(30)
	await shot("pp_nemesis_field")
	b.kill(n[0], b.squad()[0])
	check(b.stats.get("nemesis_killed", "") == qname, "killing them is booked")
	var named: Array = b.loot.filter(func(l): return l.get("type", "") == "item" and l.item.get("named", "") != "") if "loot" in b else []
	b.mission_over.emit(true)
	await frames_wait(5)
	st = Run.history.back()
	main.campaign_home(st)
	await frames_wait(5)
	check(Run.next_nemesis().is_empty(), "a dead nemesis stays dead")
	# W5: an order at Corporal, progress from kills, a title and its bonus when done
	var s0: Dictionary = Run.soldiers[0]
	s0.erase("order")
	Run.svc(s0).ops = 1
	s0.rank = 0
	var xp := {}
	for x in Run.soldiers:
		xp[x.key] = 5
	var out := Run.book_service({"won": true, "xp": xp, "kills_by": {}, "downed_by": {}})
	check(Run.rank(s0) == 1 and s0.has("order"), "a new Corporal gets a personal order (%s)" % [s0.get("order")])
	check(out.orders.any(func(l): return l.contains(s0.def.name)), "the news names the order")
	s0.order = {"id": "brawler", "n": 4}
	b = main.start_battle(0, Run.make_op(Run.sector("d1")))
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var me: Unit = b.squad().filter(func(u): return u.s == s0)[0]
	var foe: Unit = b.units.filter(func(e): return e.team == "enemy" and not e.dead and not b.is_boss(e))[0]
	b.act_type = "MELEE"
	b.kill(foe, me)
	check(not s0.has("order") and s0.orders_done.has("brawler"), "a melee kill finishes BRUISER")
	check(int(Run.gear_bonus(s0).get("hp", 0)) >= 10 and Run.title_line(s0) == "BRUISER", "the title's bonus counts like gear (%s)" % Run.title_line(s0))
	main.show_hq(false)
	await frames_wait(20)
	main.screen.open_dossier(0)
	await frames_wait(20)
	await shot("pp_dossier")
	main.show_hq(false)
	await frames_wait(5)
	# W7: five ops together make buddies
	var bonds := []
	for i in Data.BOND_OPS:
		bonds.append_array(Run.book_service({"won": true, "xp": xp, "kills_by": {}, "downed_by": {}}).bonds)
	check(Run.buddies(Run.soldiers[0]).size() == Data.BOND_MAX and bonds.size() >= 2, "squadmates become battle buddies, two each at most (%s)" % [bonds])
	check(Run.buddy_deployed(Run.soldiers[0]), "a buddy in the squad counts")
	var talk := Run.radio_after({"won": true})
	check(talk.any(func(l): return Data.RADIO_BOND.any(func(r): return l.text == r.format({"mate": l.text.get_slice(",", 0)}) or l.text.contains("Same as always") or l.text.contains("owe me") or l.text.contains("covered") or l.text.contains("drinks"))), "buddies get a radio line about each other")
	b = main.start_battle(0, Run.make_op(Run.sector("d1")))
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var e1: Unit = b.squad().filter(func(u): return u.s == Run.soldiers[0])[0]
	check(e1.energy >= 4, "a soldier with a buddy deployed starts with +1 energy (%d)" % e1.energy)
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func warstory() -> void:
	## Campaign ideas W11 and W13: held ground looks liberated, and Varga's last stand in Act IV.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	# W11: a patrol on held ground has company posts and green flags
	Run.camp.held.append(Run.sec_key("d1"))
	Run.start_op(Run.sector("d1"), true)
	check(Run.level.get("liberated", false), "a patrol is on liberated ground")
	var b: Battle = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var dec = b.get_node_or_null("Decor")
	check(dec != null and dec.liberated and dec.posts.size() >= 2, "the company's sandbag posts stand on held ground (%d)" % (dec.posts.size() if dec else -1))
	cam_on(b, dec.posts[1].x if dec and dec.posts.size() > 1 else 0)
	await frames_wait(30)
	await shot("st_liberated")
	Run.start_op(Run.sector("d2"))
	check(not Run.level.get("liberated", false), "a new sector isn't")
	# W13: the last stand opens off the Paper Bridge in Act IV
	Run.camp.act = 3
	Run.camp.held.clear()
	var v: Dictionary = Run.sector("v1")
	check(not v.is_empty() and v.get("story", "") == "varga", "Act IV has Varga's Fort")
	check(not Run.sector_open(v), "it's sealed until the bridge is held")
	Run.camp.held.append(Run.sec_key("p3"))
	check(Run.sector_open(v), "holding the Paper Bridge opens it")
	var held0 := Run.held_count()
	Run.start_op(v)
	check(Run.level.get("story", "") == "varga" and Run.level.get("guest", "") == "varga", "the op is the story op with Varga fighting alongside")
	main.show_brief()
	await frames_wait(10)
	await shot("st_brief")
	b = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	check(b.squad().any(func(u): return u.s.has("guest")), "Varga deploys")
	var n0 := Run.roster.size()
	b.mission_over.emit(true)
	await frames_wait(5)
	var st: Dictionary = Run.history.back()
	check(st.get("varga_alive", false), "Varga made it (%s)" % st.get("varga_alive"))
	main.campaign_home(st)
	await frames_wait(10)
	check(Run.camp.get("varga", "") == "joined" and Run.roster.size() > n0, "he joins the company for good (%s, %d -> %d)" % [Run.camp.get("varga"), n0, Run.roster.size()])
	var vs: Array = Run.roster.filter(func(s): return s.def.name == "VARGA")
	check(vs.size() == 1 and not vs[0].has("guest") and vs[0].deck.map(func(c): return c.key) == Data.VARGA_DECK, "as a full soldier with his own deck (%d)" % vs.size())
	check(Run.held_count() == held0, "the story sector doesn't count toward the stronghold")
	check(main.screen.get("news") != null and main.screen.news.any(func(l): return l.contains("Varga")), "HQ news says so")
	await shot("st_joined")
	Run.start_op(Run.sector("p1"))
	check(not Run.level.has("guest"), "no second Varga on later ops")
	# and if he falls, he stays fallen
	Run.camp.erase("varga")
	Run.roster.erase(vs[0])
	Run.start_op(v)
	var st2 := {"won": true, "varga_alive": false}
	check(Run.varga_stand(st2).contains("fell") and Run.camp.varga == "fell", "a fallen Varga is booked")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func warfront() -> void:
	## Campaign idea W14: a Second Tour fights Acts II to IV on other fronts.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	check(Run.act(1).name == "THE BREACH", "the first war runs the home fronts")
	var vet: Dictionary = Run.roster[0]
	Run.second_tour(vet)
	check(int(Run.camp.tour) == 2 and Run.act(0).name == "OIL COAST" and Run.act(4).name == "SHUT THE GATE", "T8: a Second Tour lands on the oil coast, and still ends at Iron Harbor")
	check([0, 1, 2, 3].all(func(i): return Run.act(i).name == Data.ALT_ACTS[i].name), "and fights Acts I to IV on their other fronts (%s)" % [[0, 1, 2, 3].map(func(i): return Run.act(i).name)])
	var f2: Array = Run.camp.fronts.duplicate()
	var f3 := Run.pick_fronts(3, f2)
	check(f3 != f2 and int(f3[4]) == 0, "a third tour never replays the last map exactly (%s)" % [f3])
	# every alt sector sets up a real op
	var bad := []
	for a in [0, 1, 2, 3]:
		Run.camp.act = a
		Run.camp.held.clear()
		check(Run.act().sectors.filter(func(sc): return Run.sector_open(sc)).size() >= 2, "Act %s %s opens through two sectors" % [Run.act().roman, Run.act().name])
		for sc in Run.act().sectors:
			for l in sc.links:
				if l != "lz" and Run.sector(l).is_empty():
					bad.append("%s->%s" % [sc.id, l])
			Run.start_op(sc)
			var b: Battle = main.start_battle(0, Run.current_mission())
			b.autopick = 0
			await until(func(): return b.state == "player" and not b.busy)
			var lv: Dictionary = Run.level
			var ok := true
			match str(lv.job):
				"rescue": ok = b.units.filter(func(u): return u.kind == "pow" and u.fl.get("job", false)).size() == 3
				"demolish": ok = b.units.filter(func(u): return u.kind == "dump").size() == 3
				"escort": ok = b.camp_ops.truck() != null
				"hunt": ok = b.units.any(func(u): return u.fl.has("quarry"))
			if not ok or b.squad().is_empty():
				bad.append("%s %s %s pow%d" % [sc.id, sc.biome, lv.job, b.units.filter(func(u): return u.kind == "pow").size()])
			if sc.id == "t1" or sc.id == "y1":
				cam_on(b, 700)
				await frames_wait(20)
				await shot("wf_op_" + sc.id)
		Run.camp.held.append(Run.sec_key(Run.act().sectors[0].id))
		main.show_war_room()
		await frames_wait(20)
		await shot("wf_map_%d" % a)
	check(bad.is_empty(), "every alt sector links up and sets up its job (%s)" % [bad])
	check(Run.sector("c3", 2).get("varga", false) and Run.sector("v1", 3).get("story", "") == "varga", "Varga's garrison and last stand are on the new fronts too")
	Run.camp.act = 1
	var esc := 0
	for i in 40:
		if Run.op_job(Run.sector("k1"), true) == "escort":
			esc += 1
	check(esc == 0, "no truck escort on the ice")
	Run.save_campaign()
	main.show_slots()
	await frames_wait(10)
	await shot("wf_slots")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func warpincer() -> void:
	## Campaign idea W9: Iron Harbor goes in as a two-squad pincer once the company has eight.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	Run.camp.act = 4
	Run.start_op(Run.sector("boss"))
	check(not Run.level.get("pincer", false), "a small company storms the harbor as one squad")
	while Run.company().size() < Data.PINCER_COMPANY:
		Run.enlist(Run.recruit_offers(1)[0])
	Run.start_op(Run.sector("boss"))
	check(Run.level.get("pincer", false) and Run.wing_b().size() == 4, "a company of eight goes in as two squads (%d)" % Run.wing_b().size())
	check(Run.wing_b().all(func(s): return not Run.soldiers.has(s)), "squad B comes off the bench")
	main.show_brief()
	await frames_wait(10)
	await shot("pc_brief")
	var b: Battle = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var wa: Array = b.squad().filter(func(u): return b.wing(u) == "a")
	var wb: Array = b.squad().filter(func(u): return b.wing(u) == "b")
	check(wa.size() == 4 and wb.size() == 4 and wb.all(func(u): return u.x > b.world_w - 300), "squad A lands left, squad B at the far right (%d %d)" % [wa.size(), wb.size()])
	check(b.pincer.get("on", false) and b.pincer.view == "a", "the camera starts on squad A")
	check(b.units.any(func(e): return e.team == "enemy" and e.active and e.x > b.world_w - Battle.W), "enemies on squad B's side are live too")
	check(b.units.any(func(e): return e.team == "enemy" and not e.active and e.x > Battle.W + 100 and e.x < b.world_w - Battle.W - 100), "the middle stays quiet until someone gets there")
	await shot("pc_a")
	b.camp_ops.switch_wing()
	await frames_wait(10)
	check(b.pincer.view == "b" and b.sel == wb[0] and b.cam_x >= b.world_w - Battle.W - 1, "G jumps to squad B (cam %d)" % b.cam_x)
	check(b.camp_ops.bar_squad() == wb, "the squad bar shows the half on screen")
	await frames_wait(20)
	await shot("pc_b")
	# a B soldier advancing west drags B's view along
	var u: Unit = wb[3]
	var cam0 := b.cam_x
	u.x = b.cam_x + 120
	u.y = b.T.stand_y(u.x, 0)
	await b.check_push(u)
	check(b.cam_x < cam0 and b.pincer.view == "b", "squad B's view follows them west (%d -> %d)" % [cam0, b.cam_x])
	# picking an A soldier jumps back, and A's camera is where it was
	b.sel = wa[0]
	await frames_wait(5)
	check(b.pincer.view == "a" and b.cam_x < Battle.W, "selecting squad A jumps back to their side")
	# an enemy phase plays both halves
	b.end_turn(true)
	await until(func(): return b.state != "player", 300)
	var views := {}
	while not (b.state == "player" and not b.busy) and b.round_n < 3:
		views[b.pincer.get("view", "-")] = true
		await frames_wait(1)
		if Engine.get_frames_drawn() > 1 << 30:
			break
	check(views.has("b") and views.has("a"), "the camera visits both halves in the enemy phase (%s)" % [views.keys()])
	check(b.round_n == 2 and b.squad_alive().size() > 0, "an enemy phase plays both halves and hands the turn back (r%d %s busy %s alive %d)" % [b.round_n, b.state, b.busy, b.squad_alive().size()])
	# the halves meet: B's view reaches A's
	u = b.squad_alive().filter(func(x): return b.wing(x) == "b")[0]
	for x in b.squad_alive().filter(func(x): return b.wing(x) == "b"):
		x.hp = x.max_hp
	u.x = b.pincer.a_cam + Battle.W * 0.9
	u.y = b.T.stand_y(u.x, 0)
	b.sel = u
	await frames_wait(5)
	await b.check_push(u)
	await frames_wait(60)
	check(not b.pincer.get("on", false) and b.pincer.get("met", false), "when the windows meet the pincer closes (%s cam %d ux %d)" % [b.pincer, b.cam_x, u.x])
	check(b.squad().all(func(x): return b.wing(x) == "a"), "and it's one squad of eight")
	await shot("pc_met")
	# service books every soldier, even two of a class
	for x in b.squad():
		x.kills = 1
	b.mission_over.emit(true)
	await frames_wait(5)
	var st: Dictionary = Run.history.back()
	check(st.get("by", {}).size() == 8, "the op books all eight by roster slot (%d)" % st.get("by", {}).size())
	Run.book_service(st)
	check(Run.wing_b().all(func(s): return int(Run.svc(s).kills) >= 1), "squad B's kills land on their own records")
	# the autoplayer plays a few rounds of it without hanging
	Run.start_op(Run.sector("boss"))
	for s0 in Run.company():
		s0.hp = Run.eff_max_hp(s0)
	await bot(0, 5, false, Run.current_mission())
	check(true, "the autoplayer got through %d rounds of the pincer (%s)" % [int(bot_stats.get("rounds", 5)), bot_stats.get("alive", "-")])
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func warmap() -> void:
	## Campaign step 1: save slots, a separate base, the War Room, sector income and perks, the
	## stronghold, act two, and a real op played by the bot.
	main.show_title()
	await frames_wait(20)
	await shot("wm_title")
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate()}
	Run.meta.salvage = 77
	Run.meta.hq = {"gate": 2}
	Run.save_meta()
	for i in Data.CAMP_SLOTS:
		Run.delete_campaign(i)
	main.show_slots()
	await frames_wait(10)
	await shot("wm_slots_empty")
	Run.new_campaign(0)
	check(Run.campaign(), "a new campaign is loaded")
	check(int(Run.meta.salvage) == 0 and Run.meta.hq.is_empty(), "the campaign starts with its own empty base (salvage %d)" % int(Run.meta.salvage))
	check(int(Run.run_base.salvage) == 77, "the standard run's salvage is put aside")
	check(Run.scrip == Data.CAMP_START_SCRIP, "war chest starts at %d" % Run.scrip)
	var j = JSON.parse_string(FileAccess.get_file_as_string(Run.META_PATH))
	check(int(j.salvage) == 77, "meta.json keeps the run's salvage while a campaign is loaded (%s)" % j.salvage)
	main.show_hq(false)
	await frames_wait(30)
	await shot("wm_hq")
	main.show_war_room()
	await frames_wait(20)
	await shot("wm_room_start")
	var open: Array = Run.act().sectors.filter(func(sc): return Run.sector_open(sc)).map(func(sc): return sc.id)
	check(open == ["d1", "d2"], "only the two sectors next to the landing zone are open (%s)" % [open])
	check(not Run.sector_open(Run.sector("boss")), "the stronghold starts sealed")
	Run.start_op(Run.sector("d1"))
	# M2 (#142): the act's opener plays the full layout with a second camp before the Boar
	check(Run.level.segments.size() == 7 and Run.level.segments.count("camp") == 2, "the opener op has the full layout, two camps (%s)" % [Run.level.segments])
	check(Run.level.biome == "delta" and Run.level.name == "MUDFLAT LANDING", "the op is in the sector's biome")
	# the bot plays the first op for real
	Run.roll_intel()
	var lv: Dictionary = Run.current_mission()
	var won := await bot(int(Run.act().tier), 70, false, lv)
	await frames_wait(10)
	await shot("wm_result")
	print("[warmap] op 1 won=%s scrip=%d alive=%d" % [won, Run.scrip, Run.alive_count()])
	check(main.screen != null and main.screen.get("mode") in ["op_won", "op_lost"], "the op ends on a campaign result screen")
	check(int(Run.camp.ops) == 1, "the op is counted")
	if won:
		check(Run.sector_held("d1"), "winning takes the sector")
	else:
		check(not Run.sector_held("d1") and Run.sector_open(Run.sector("d1")), "a lost op leaves the sector open")
		Run.camp.held.append(Run.sec_key("d1"))
	var hurt: Dictionary = Run.soldiers[0]
	hurt.hp = 1
	hurt.tags = 0
	var dead: Dictionary = Run.soldiers[3]
	dead.alive = false
	var scrip0 := Run.scrip
	main.campaign_home()
	await frames_wait(40)
	await shot("wm_home_news")
	check(Run.scrip == scrip0 + 20, "Mudflat Landing pays 20 scrip after the op (%d -> %d)" % [scrip0, Run.scrip])
	check(hurt.hp == Run.eff_max_hp(hurt) and hurt.tags == Data.DOG_TAGS, "everyone is patched up with their tags back")
	check(Run.soldiers[3].alive and Run.alive_count() == 4, "Command fills the empty slot with a rookie")
	# take the rest of act I on paper
	for id in ["d2", "d3"]:
		check(Run.sector_open(Run.sector(id)), "%s opens next to Mudflat Landing" % id)
		Run.start_op(Run.sector(id))
		Run.op_over(true)
	check(Run.camp_perk("aid") and Run.hq("mess") >= 1, "Rice Terraces gives the Field Hospital perk (mess %d)" % Run.hq("mess"))
	check(Run.sector_open(Run.sector("boss")), "three sectors open the stronghold")
	check(Run.sector_open(Run.sector("j2")) and not Run.sector_open(Run.sector("j3")), "Temple Trail still needs Signal Ridge")
	var sal0 := int(Run.meta.salvage)
	Run.after_op()
	check(int(Run.meta.salvage) == sal0 + 2, "Ferry Docks pays 2 salvage")
	# patrol a held sector: half pay, nobody dies
	Run.start_op(Run.sector("d1"), true)
	check(Run.level.patrol and Run.level.banner == "PATROL", "patrol op")
	Run.op_over(true)
	main.show_war_room()
	await frames_wait(10)
	main.screen.sel = "boss"
	main.screen.build()
	await frames_wait(10)
	await shot("wm_room_fort")
	Run.start_op(Run.sector("boss"))
	check(Run.level.stronghold and Run.level.segments.size() == 7, "the stronghold is a full-length level")
	var res := Run.op_over(true)
	check(res.get("act_done", "") == "LANDFALL" and int(Run.camp.act) == 1, "beating the fort clears act I")
	check(not Run.camp_perk("aid"), "act I's perks stay in act I")
	check(Run.income().scrip == 20, "act I's income keeps paying in act II (%s)" % [Run.income()])
	check(Run.act().sectors.filter(func(sc): return Run.sector_open(sc)).size() == 2, "act II starts with two open sectors (W1)")
	# save, leave, load
	Run.soldiers[1].lvl = 5
	Run.soldiers[1].deck.append(Run.new_card("frag", 2, "shop"))
	var deck_n: int = Run.soldiers[1].deck.size()
	Run.scrip = 999
	main.show_title()
	check(not Run.campaign() and int(Run.meta.salvage) == 77 and int(Run.meta.hq.gate) == 2, "leaving puts the run's base back")
	main.show_slots()
	await frames_wait(10)
	await shot("wm_slots_saved")
	check(Run.load_campaign(0), "the campaign loads")
	check(Run.scrip == 999 and Run.soldiers[1].lvl == 5 and typeof(Run.soldiers[1].lvl) == TYPE_INT, "scrip and levels come back as they were")
	check(Run.soldiers[1].deck.size() == deck_n, "the deck comes back")
	check(int(Run.camp.act) == 1 and Run.camp.held.has("0:d1"), "the war map comes back")
	check(int(Run.meta.salvage) != 77, "the campaign's own salvage comes back")
	main.show_hq(false)
	await frames_wait(20)
	await shot("wm_hq_act2")
	main.show_war_room()
	await frames_wait(20)
	await shot("wm_room_act2")
	main.show_title()
	await frames_wait(5)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.save_meta()

func company() -> void:
	## Campaign step 2: the roster and squad pick, service records, medals, ranks and promotion
	## picks, bench training, legacy decks for the fallen, a Captain's aura, and save links.
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate()}
	Run.delete_campaign(1)
	Run.new_campaign(1)
	check(Run.roster.size() == 4 and Run.soldiers.size() == 4, "the company starts as the squad of four")
	check(is_same(Run.roster[0], Run.soldiers[0]), "squad and roster are the same people")
	var hired: Array = []
	for i in 3:
		hired.append(Run.enlist(Run.recruit_offers(1)[0]))
	check(Run.company().size() == 7 and Run.soldiers.size() == 4 and Run.bench().size() == 3, "recruits join the company on the bench")
	var dup: Dictionary = hired.filter(func(h): return true)[0]
	var same_cls: Dictionary = Run.soldiers.filter(func(x): return x.key == dup.key)[0]
	check(Run.toggle_squad(dup) == "" and Run.soldiers.has(dup) and not Run.soldiers.has(same_cls), "picking a benched %s swaps out the squad's %s" % [dup.def.name, same_cls.def.name])
	Run.toggle_squad(same_cls)
	check(Run.soldiers.has(same_cls) and Run.soldiers.size() == 4, "and swaps back")
	check(Run.toggle_squad(Run.soldiers[3]) == "" and Run.soldiers.size() == 3, "a soldier can sit out")
	Run.fill_squad()
	check(Run.soldiers.size() == 4, "the squad tops up from the bench")
	var keys := {}
	for x in Run.soldiers:
		keys[x.key] = true
	check(keys.size() == Run.soldiers.size(), "one of each class in the squad")
	# an op: Moss kills 6, Hex goes down and they still win; everyone already has one op on record
	var moss: Dictionary = Run.soldiers.filter(func(x): return x.key == "moss")[0]
	var hex: Dictionary = Run.soldiers.filter(func(x): return x.key == "hex")[0]
	for x in Run.soldiers:
		Run.svc(x).ops = 1
	var benched: Dictionary = Run.bench()[0]
	var bxp: int = benched.xp
	var mhp: int = hex.max_hp
	var mdodge: int = moss.bonus.dodge
	var st := {"won": true, "xp": {"moss": 60, "hex": 60, "vee": 60, "rook": 60}, "kills_by": {"moss": 6}, "downed_by": {"hex": true}}
	var inc := Run.after_op(st)
	check(int(Run.svc(moss).ops) == 2 and int(Run.svc(moss).kills) == 6, "the service record counts ops and kills")
	check(Run.svc(moss).medals.has("marksman") and moss.bonus.dodge == mdodge + 3, "5 kills earn the Marksman Medal (+3 dodge)")
	check(Run.svc(hex).medals.has("heart") and hex.max_hp == mhp + 3, "going down and winning earns the Purple Heart (+3 max HP)")
	check(Run.rank(moss) == 1 and int(moss.get("promo", 0)) == 1, "two ops make a Corporal with a promotion pick waiting")
	check(benched.xp == bxp + 30, "the bench trains on half the squad's XP (%d -> %d)" % [bxp, benched.xp])
	# #141: Run.merge_news folds the four promotions into one line
	check(inc.promos.size() == 1 and ["MOSS", "HEX", "VEE", "ROOK"].all(func(n): return n in str(inc.promos[0])) and inc.medals.size() == 2, "the news lists promotions and medals (%s %s)" % [inc.promos, inc.medals])
	var picks := Run.pending_picks()
	check(picks.filter(func(p): return p.kind == "promo").size() == 4, "four promotion picks wait")
	main.show_picks(func(): pass)
	await frames_wait(20)
	await shot("co_promotion")
	var pq = main.screen
	var mv: int = picks[0].s.bonus.move
	var spins := 0
	while Run.pending_picks().size() and spins < 20:
		var k := 0
		if pq.cur.kind == "promo":
			k = pq.opts.map(func(o): return o.id).find("move")
		pq.pick(maxi(k, 0))
		spins += 1
		await frames_wait(2)
	check(Run.pending_picks().is_empty(), "every pick is made")
	check(picks[0].s.bonus.move == mv + 40, "FLEET gives +40 movement")
	# a veteran falls: their best cards go to the next recruit
	var vet: Dictionary = Run.soldiers.filter(func(x): return x.key == "vee")[0]
	vet.deck.append(Run.new_card("mortar", 4, "shop"))
	vet.alive = false
	Run.memorialize(vet)
	Run.after_op({})
	check(not Run.roster.has(vet) and not Run.soldiers.has(vet), "the fallen leave the roster")
	check(not Run.legacy_deck().is_empty(), "their cards wait on the Memorial")
	var heir := Run.enlist(Run.recruit_offers(1)[0])
	check(heir.get("legacy_from", "") == vet.def.name and heir.deck.any(func(c): return c.key == "mortar" and Data.tier_of(c) == 4), "the next recruit inherits %s's Legendary Mortar" % vet.def.name)
	check(Run.legacy_deck().is_empty(), "the legacy is claimed once")
	# a Captain steadies the squad
	var cap: Dictionary = Run.soldiers[0]
	cap.rank = 4
	var b: Battle = main.start_battle(0, Run.make_op(Run.sector("d1")))
	await frames_wait(5)
	var u0 = b.squad().filter(func(u): return u.s == Run.soldiers[1])[0]
	check(u0.dodge == Run.soldiers[1].def.dodge + Run.soldiers[1].bonus.dodge + int(u0.g("dodge")) + Data.CAPTAIN_DODGE, "a Captain gives the squad +%d dodge" % Data.CAPTAIN_DODGE)
	main.clear()
	await frames_wait(5)
	# the War Room's company overlay
	main.show_war_room()
	await frames_wait(5)
	main.screen.company_open = true
	main.screen.build()
	await frames_wait(20)
	await shot("co_company")
	# save and practice snapshots keep the squad linked to the roster
	var snap := Run.snapshot()
	Run.restore(snap)
	check(is_same(Run.roster[Run.roster.find(Run.soldiers[0])], Run.soldiers[0]), "a practice-range restore keeps the squad linked")
	Run.save_campaign()
	var n_squad := Run.soldiers.size()
	main.show_title()
	await frames_wait(3)
	Run.load_campaign(1)
	var linked := Run.soldiers.all(func(x): return Run.roster.any(func(r): return is_same(r, x)))
	check(linked and Run.soldiers.size() == n_squad, "a loaded campaign keeps the squad linked to the roster (%d of %d)" % [Run.soldiers.size(), n_squad])
	check(Run.company().size() == 7, "the company comes back (%d)" % Run.company().size())
	main.show_hq(false)
	await frames_wait(20)
	main.screen.open_dossier(0, "sheet")
	await frames_wait(20)
	await shot("co_dossier")
	main.show_title()
	await frames_wait(3)
	Run.delete_campaign(1)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.save_meta()

func drowncamp() -> void:
	## A soldier who drowned and is revived at camp has to come back as a normal body: the update loop
	## skips sunk units, so a revived one still marked sunk froze the turn on its first walk.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	b.autopick = 0
	var s: Unit = b.squad()[1]
	# drown them the way the fall physics does
	s.y = Battle.WATER_Y + 3; s.sunk = true
	b.kill(s, null)
	await until(func(): return s.dead or s.downed, 120)
	print("[drowncamp] %s sunk %s dead %s downed %s" % [s.def.key, s.sunk, s.dead, s.downed])
	var c: Dictionary = b.T.camps[0]
	c.used = true
	await b.camp_ops.make_camp(c)
	b.state = "player"; b.busy = false
	b.select_unit(s)
	b.do_move(s, s.x + 40)
	var ok := await until(func(): return not b.busy and s.walk == null, 600)
	print("[drowncamp] revived at %d,%d sunk %s walked %s" % [int(s.x), int(s.y), s.sunk, ok])

func worms() -> void:
	## Worms rules from the 2026-10-28 playtest: the ground stops at the waterline, a shaft dug down into
	## the water drowns whoever drops in, a Hop always clears the lip of a hole, and the aim line shows
	## a ricochet coming back at the shooter.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	b.autopick = 0
	var under := 0
	for cx in b.T.cols:
		if b.T.grid[(Battle.WATER_Y / Terrain.CELL + 1) * b.T.cols + cx] != 0:
			under += 1
	print("[worms] solid cells just under the waterline: %d of %d columns" % [under, b.T.cols])
	# a shaft bored straight down through the ground into the sea
	var sq := b.squad()
	var a: Unit = sq[0]
	b.T.bore(a.x, Battle.WATER_Y + 30, a.y - 40, 11)
	b.T.flush()
	await until(func(): return a.sunk or (not a.air and a.y > Battle.WATER_Y - 20), 300)
	print("[worms] dropped down the shaft: y %d sunk %s dead %s" % [int(a.y), a.sunk, a.dead or a.downed])
	# a hole far deeper than a Hop used to clear, with its floor still above the water
	var h: Unit = sq[2]
	var top := h.y
	var floor_y := minf(top + 120, Battle.WATER_Y - 12)
	b.T.bore(h.x, floor_y - 11, top - 40, 11)
	b.T.flush()
	await until(func(): return not h.air and h.y > top + 40, 300)
	await frames_wait(20)
	print("[worms] %s sits in a hole %dpx deep" % [h.def.key, int(h.y - top)])
	b.state = "player"; b.busy = false
	b.select_unit(h)
	force_card(h, "hop")
	await play_hop(b, h, Vector2(3, -6))
	print("[worms] hop out of the hole: y %d (lip %d) out %s" % [int(h.y), int(top), h.y < top + 12])
	# a pistol round fired straight into stone comes right back
	var r: Unit = sq[3]
	cam_on(b, r.x)
	b.T.fill_r(r.x + 50, r.y - 60, 16, 60, 2)
	b.T.flush()
	b.select_unit(r)
	var pi := force_card(r, "pistol")
	b.select_card(pi)
	b.mouse = Vector2(r.x + 49, r.y - r.h * 0.6)
	await frames_wait(8)
	var aa := b.aim_angle(r, Data.card(r.hand[pi]), b.mouse)
	var tr := b.trace_bullet(aa.mx, aa.my, aa.a, 9999.0, 2, r, false)
	print("[worms] ricochet comes back into the shooter: %s" % tr.hits.any(func(hh): return hh.u == r))
	await shot("worms_ricochet")
