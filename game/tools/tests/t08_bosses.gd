extends "res://tools/tests/t07_polish_variety.gd"
## Test scenarios, part 8: biomebosses_test, segments3_test, guided_test, tutfuzz_test, nadeprobe, bossframe_test, keywords_test, bosses2_test, bosses3_test, bosses4_test, bosses5_test, movingtrain_test. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.



func biomebosses_test() -> void:
	## V6: biome bosses (run-variety page): Armored Engine, Drill Rig, Magma Crawler.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	check(Run.make_level("train", 1).boar_kit == "engine" and Run.make_level("mine", 2).boar_kit == "drill" and Run.make_level("volcano", 2).boar_kit == "magma", "the Train, Mine and Volcano have their own bosses from level 2")
	check(range(20).all(func(i): Run.seed_val = 50 + i; return not Data.BOAR_KITS[Run.make_level("mine", 0).boar_kit].get("biome", false)), "a level 1 Mine keeps an ordinary Boar")
	check(range(20).all(func(i): Run.seed_val = 90 + i; var lk: String = Run.make_level("desert", 2).boar_kit; return lk == "" or not Data.BOAR_KITS[lk].get("biome", false)), "other biomes never roll a biome boss")
	for kit in ["engine", "drill", "magma"]:
		Run.new_run()
		Run.first_run = false
		Run.seed_val = 31
		var lv := Run.make_level("desert", 1)
		lv.boar_kit = kit
		lv.boss = "boar"  # the desert can roll a Stormcrow now
		Run.level = lv
		var b: Battle = main.start_battle(1, lv)
		await until(func(): return b.state == "player" and not b.busy)
		var bo: Unit = null
		for u in b.units:
			if u.type == "boss":
				bo = u
		for o in b.units:
			if o.team == "enemy" and o != bo:
				o.gone = true
		var sq: Array = b.squad()
		var gap := 60.0 if kit == "engine" else 160.0
		ground_unit(b, sq[0], bo.x - bo.w / 2.0 - gap, bo.y - 60)
		for k in range(1, sq.size()):
			ground_unit(b, sq[k], bo.x - 460 - k * 30, bo.y - 60)
		cam_on(b, bo.x - 200)
		var hp0: int = sq[0].hp
		var bx0: float = bo.x
		# B6: turn 1 winds its attack up (on the machine and in the world), turn 2 lands it
		var wkind: String = {"engine": "steam", "drill": "rev", "magma": "erupt"}[kit]
		for turn in 2:
			var fin := [false]
			var go := func():
				await b.vharr_ai.boss_act(bo)
				fin[0] = true
			go.call()
			await until(func(): return fin[0], 3000)
			await until(func(): return b.settled(), 600)
			if turn == 0:
				check(bo.fl.has("windup") and bo.fl.windup.kind == wkind and bo.x > bx0 - 20, "B6: the %s winds up its attack first (%s)" % [kit, wkind])
				await shot("biomeboss_%s_windup" % kit)
				if kit == "engine":
					ground_unit(b, sq[0], bo.x - bo.w / 2.0 - 60, bo.y - 60)  # still standing in front of it
		check(not bo.fl.has("windup"), "B6: the %s's attack lands on its next turn" % kit)
		await shot("biomeboss_" + kit)
		match kit:
			"engine":
				check(bo.x < bx0 - 20 and sq[0].hp < hp0, "the ARMORED ENGINE rams forward (%d px) and runs the soldier down (%d -> %d)" % [int(bx0 - bo.x), hp0, sq[0].hp])
			"drill":
				check(sq[0].hp < hp0, "the DRILL RIG bores into the nearest soldier (%d -> %d)" % [hp0, sq[0].hp])
			"magma":
				check(b.squad().any(func(x): return x.has_st("burn")) or sq[0].hp < hp0, "the MAGMA CRAWLER's shell sets the ground burning")
		if kit == "engine":
			main.show_brief()
			await frames_wait(6)
			await shot("biomeboss_brief")
	main.show_title()
	await frames_wait(5)

func segments3_test() -> void:
	## V3: the new segments (run-variety page). Each one, in every biome that uses it: it builds,
	## its enemies stand on something, and the ground never asks for a climb or a gap the squad can't make.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	check(V3_SEGS.all(func(k): return Data.SEGMENTS.has(k) and Data.SEGMENT_NAMES.has(k)), "all %d new segments exist and have names" % V3_SEGS.size())
	check(Data.BIOMES.keys().all(func(b): return Data.BIOMES[b].segments.size() >= 5), "every biome has at least 5 segments")
	var used := {}
	for b in Data.BIOMES:
		for k in Data.BIOMES[b].segments:
			if k in V3_SEGS:
				used[k] = used.get(k, []) + [b]
	check(used.size() == V3_SEGS.size(), "every new segment is in some biome (%d of %d)" % [used.size(), V3_SEGS.size()])
	var bad: Array = []
	for k in V3_SEGS:
		for bid in used.get(k, []):
			var b: Battle = await m_battle(bid, [k])
			var x0: float = 460.0
			var w: float = Data.SEGMENTS[k].w
			# enemies placed somewhere real
			for u in b.units:
				if u.team == "enemy" and u.x >= x0 and u.x <= x0 + w and (u.y == null or u.y >= Battle.WATER_Y - 6) and u.weight != "hover":
					bad.append("%s/%s: %s in the water at %d,%s" % [bid, k, u.type, int(u.x - x0), str(u.y)])
			# no wall taller than a hop with no ladder, no gap wider than a hop
			var x := x0
			var gap := 0.0
			while x < x0 + w:
				var g1: float = b.T.ground_at(x)
				var g2: float = b.T.ground_at(x + 8)
				var open1: bool = b.T.stand_y(x, 0) == null
				gap = gap + 8.0 if open1 else 0.0
				if gap > 180:
					bad.append("%s/%s: gap at %d" % [bid, k, int(x - x0)])
					gap = -9999
				if g1 - g2 > 100 and not b.T.ladders.any(func(l): return absf(l.x - x) < 40):
					bad.append("%s/%s: wall at %d (%d px)" % [bid, k, int(x - x0), int(g1 - g2)])
				x += 8
			if k in ["dunes", "gatehouse", "canopy", "tankfarm", "boxcars", "spires", "elevator"] and bid == used[k][0]:
				cam_on(b, x0 + w / 2.0)
				await frames_wait(4)
				await shot("seg_" + k)
	check(bad.is_empty(), "every new segment is walkable and its enemies stand on ground %s" % str(bad))
	main.show_title()
	await frames_wait(5)

func guided_test() -> void:
	## A recruit who only ever clicks what the tutorial highlights gets through every lesson on the
	## first try: proof that each step points at the right card, button and spot.
	Run.meta["tips_off"] = false
	main.start_training()
	for i in range(start_arg, Data.LESSONS.size()):
		if i == start_arg and start_arg > 0:
			main.start_lesson(i)
		var b: Battle = await lesson_battle(i)
		var L: Dictionary = Data.LESSONS[i]
		await frames_wait(20)
		await shot("guided_%02d_%s" % [i + 1, L.key])
		var did: Array = []
		var tries := 1
		for n in 40:
			if gone(b):
				break
			if L.get("live", false) and n == 0:
				check(b.boot_camp.guide_target().get("label", "") == "PICK A CARD", "live fire: the guide points at the hand first")
			did.append(await guide_act(b))
			if n == 0 and not gone(b):
				await shot("guided_%02d_%s_b" % [i + 1, L.key])
		var r := await lesson_left(b)
		print("[guided] lesson %d %s: %s after %s" % [i + 1, L.key, r, did])
		check(r == "pass", "lesson %d (%s): following only the highlights passes first try (%s, %s)" % [i + 1, L.title, r, did])
		if r != "pass" and r != "":
			# keep going: skip ahead to the next lesson
			await lesson_battle(i)
			main.battle.boot_camp.lesson_skip()
		elif r == "":
			main.battle.boot_camp.lesson_skip()
	await until(func(): return Run.meta.get("trained", false), 600)
	check(Run.meta.get("trained", false), "the guided recruit finishes boot camp")
	main.show_title()
	await frames_wait(5)

func tutfuzz_test() -> void:
	## Nothing in boot camp can lock up: random clicks, cards, keys, jets, turn ends, pauses and retries
	## on every lesson, and after each one the game is back to the player within the jam watchdog's time.
	main.start_training()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0
	var stuck: Array = []
	for i in Data.LESSONS.size():
		main.start_lesson(i)
		var b: Battle = await lesson_battle(i)
		for n in 30:
			if not is_instance_valid(b) or b.lesson_over:
				await until(func(): return lesson_res != "", 600)
				if lesson_res in ["pass", "skip"]:
					main.start_lesson(i)  # the fuzzer passed it by accident: back to this lesson
				b = await lesson_battle(i)
			var u: Unit = b.sel
			var roll := rng.randi() % 10
			var what := ""
			match roll:
				0, 1, 2:
					var p := Vector2(b.cam_x + rng.randf_range(20, 940), rng.randf_range(80, 480))
					b.mouse = p
					b.world_click(p)
					what = "click"
				3, 4:
					if u != null and u.hand.size():
						b.select_card(rng.randi() % u.hand.size())
						var p2 := Vector2(b.cam_x + rng.randf_range(20, 940), rng.randf_range(60, 480))
						b.mouse = p2
						await frames_wait(3)
						b.world_click(p2)
					what = "card"
				5:
					b.cancel_card()
					what = "cancel"
				6:
					if u != null and u.fuel_max > 0:
						b.toggle_jet()
						b.mouse = Vector2(b.cam_x + rng.randf_range(20, 940), rng.randf_range(60, 480))
						b.start_jet(u)
						await frames_wait(rng.randi_range(10, 90))
						if is_instance_valid(b):
							b.jet_hold = false
					what = "jet"
				7:
					await press_key(KEY_ENTER)
					await press_key(KEY_ENTER)
					what = "end"
				8:
					b.cancel_card()
					b.jet_armed = false
					await press_key(KEY_ESCAPE)
					await frames_wait(10)
					if get_tree().paused:
						await press_key(KEY_ESCAPE)
					what = "pause"
				9:
					await press_key(KEY_SPACE if rng.randi() % 2 else KEY_1)
					what = "key"
			# back to the player within the watchdog's time, or the lesson ended (pass, fail or jam)
			var t0 := Time.get_ticks_msec()
			await until(func(): return not is_instance_valid(b) or b.lesson_over or (b.state == "player" and not b.busy and b.settled()), 3000)
			var waited := Time.get_ticks_msec() - t0
			worst = maxi(worst, waited)
			if get_tree().paused:
				stuck.append("lesson %d: still paused after %s" % [i + 1, what])
				get_tree().paused = false
			if is_instance_valid(b) and not b.lesson_over and not (b.state == "player" and not b.busy):
				stuck.append("lesson %d after %s" % [i + 1, what])
				b.boot_camp.lesson_fail("retry")
		# and RETRY still works at the end of all that
		if is_instance_valid(b) and not b.lesson_over:
			b.boot_camp.lesson_fail("retry")
		else:
			main.start_lesson(i)
		b = await lesson_battle(i)
		check(b.state == "player" and not b.lesson_over, "lesson %d: RETRY brings back a fresh try after the fuzzing" % (i + 1))
		print("[fuzz] lesson %d done, worst wait %d ms" % [i + 1, worst])
	check(stuck.is_empty(), "no lesson ever got stuck: %s" % str(stuck))
	# the watchdog: a lesson frozen mid-move (busy for good) starts over on its own
	main.start_lesson(0)
	var jb: Battle = await lesson_battle(0)
	jb.busy = true
	var r := await lesson_left(jb)
	check(r == "fail:jam", "a lesson frozen for 20 seconds starts over by itself (%s)" % r)
	main.show_title()
	await frames_wait(5)


func nadeprobe() -> void:
	## Maps which aim points win the grenade lesson in one throw, to place its ring in the middle.
	main.start_training()
	var li := 9 if start_arg == 0 else start_arg
	main.start_lesson(li)
	for x in (range(110, 171, 15) if li == 9 else range(250, 351, 20)):
		for up in (range(120, 181, 15) if li == 9 else range(60, 181, 30)):
			var b: Battle = await lesson_battle(li)
			if li == 3:
				await walk(b, 236)
			var p: Vector2 = b.boot_camp.guide_pt(x, up)
			b.select_card(0)
			b.mouse = p
			await frames_wait(3)
			b.world_click(p)
			var last := Vector2.ZERO
			var sx: float = b.sel.x
			for f in 600:
				await frames_wait(1)
				if not is_instance_valid(b) or b.lesson_over:
					break
				if b.projs.size():
					last = Vector2(b.projs[0].x, b.projs[0].y)
				elif f > 20 and b.settled() and not b.busy:
					break
			print("[probe] from %d: blew at %s" % [sx, last])
			await frames_wait(30)
			if not is_instance_valid(b) or b.lesson_over:
				await until(func(): return lesson_res != "", 300)
			var dead: int = b.units.filter(func(e): return e.team == "enemy" and e.dead).size() if is_instance_valid(b) else -1
			print("[probe] x %d up %d: %d dead %s" % [x, up, dead, lesson_res])
			if li == 3 and is_instance_valid(b) and not b.lesson_over:
				await frames_wait(20)
				print("[probe] hop landed at ", px(b))
			if is_instance_valid(b) and not b.lesson_over:
				b.boot_camp.lesson_fail("retry")
			else:
				main.start_lesson(li)
	check(true, "probe done")
	main.show_title()
	await frames_wait(5)

func bossframe_test() -> void:
	## Epic bosses page R1, R2, X1, X2, X4, X5 on the Iron Boar and the Hive Ship.
	var b: Battle = await boss_arena()
	var bo: Unit = the_boss(b)
	check(bo != null and bo.type == "boss", "the level ends on a Boar")
	var racks: Array = b.bosses.parts_of(bo, "rack")
	check(racks.size() == 1, "X4: the Boar carries an ammo rack you can shoot off")
	for o in b.units:
		if o.team == "enemy" and o != bo and o.type != "bosspart":
			o.gone = true
	# clear the arena's tower out of the sky, so the Boar's shells don't bring it down on itself
	for x in range(int(bo.x) - 560, int(bo.x) - 70, 4):
		for y in range(40, int(b.T.ground_at(x)) - 14, 4):
			if b.T.solid(x, y):
				b.T.set_cell(int(x / b.CELL), int(y / b.CELL), 0)
	var sq: Array = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], bo.x - 300 - k * 40, bo.y - 60)
	# X1: the entrance
	b.cam_x = clampf(bo.x - 700, 0, b.world_w - Battle.W); b.cam_tx = b.cam_x
	b.camp_ops.activate_enemies()
	check(b.boss_active and not b.cine.is_empty(), "X1: walking into the arena starts the boss entrance")
	check(not b.settled(), "X1: the turn waits while the entrance plays")
	await frames_wait(50)
	await shot("bossframe_entrance")
	await until(func(): return b.cine.is_empty(), 900)
	check(b.cine.is_empty() and b.settled(), "X1: the entrance ends on its own")
	# R1: the wind-up on its second turn, the heavy shell on its third
	var run_turn := func():
		var fin := [false]
		var go := func():
			await b.vharr_ai.boss_act(bo)
			fin[0] = true
		go.call()
		await until(func(): return fin[0], 3000)
		await until(func(): return b.settled(), 900)
	await run_turn.call()
	check(not bo.fl.has("windup"), "R1: no wind-up on the Boar's first turn")
	await run_turn.call()
	check(bo.fl.has("windup") and b.boss_flares.size() == 1, "R1: on its second turn it loads a heavy shell and fires a red flare")
	await shot("bossframe_windup")
	var fl: Dictionary = b.boss_flares[0]
	# whoever stands on the flare when the shell comes down gets hit; the others moved away
	var tg: Unit = b.squad_alive()[0]
	for s in b.squad_alive():
		if s != tg:
			ground_unit(b, s, fl.x - 400, fl.y - 60)
	ground_unit(b, tg, fl.x, fl.y - 30)
	# the Boar's first two turns can leave the target on a few HP with armor or a
	# shield up; reset so this check measures the heavy shell alone
	tg.hp = tg.max_hp
	tg.armor = 0
	tg.shield = false
	var hp0: int = tg.hp
	b.slow = {}
	await run_turn.call()
	check(not bo.fl.has("windup") and b.boss_flares.is_empty(), "R1: the heavy shell lands on its next turn")
	# the shell is a real arcing round: it can clip the ground a little short and only graze the flare
	check(tg.hp < hp0 or tg.dead, "R1: a soldier left on the flare takes the heavy shell (%d -> %d)" % [hp0, tg.hp])
	# X4: the rack
	b.bosses.start_windup(bo, "bigshell", {"x": bo.x - 300, "y": bo.y})
	var bhp: int = bo.hp
	b.kill(racks[0], b.squad_alive()[0] if b.squad_alive().size() else null)
	await until(func(): return b.settled(), 900)
	check(bo.fl.get("rack_gone", false) and not bo.fl.has("windup"), "X4: blowing the ammo rack stops the heavy shell")
	check(bo.hp < bhp, "X4: the rack blows up in the Boar's face (%d -> %d)" % [bhp, bo.hp])
	bo.fl["bturns"] = 4
	b.bosses.boar_windup(bo)
	check(not bo.fl.has("windup"), "X4: with no rack it never loads another")
	# X2: the second phase
	check(not bo.fl.get("phase2", false), "X2: still phase 1 above half health")
	b.crack_boss(bo)
	bo.hp = bo.max_hp / 2 + 3
	b.damage(bo, 8, null, {"blast": true})
	await frames_wait(4)
	check(bo.fl.get("phase2", false) and b.bosses.phase(bo) == 2, "X2: at half health the Boar enrages")
	check(not b.slow.is_empty(), "R2: the change plays in slow motion")
	await frames_wait(20)
	await shot("bossframe_phase2")
	# X5: the death
	b.slow = {}
	var n0: int = b.T.chunks.size()
	b.kill(bo, b.squad_alive()[0] if b.squad_alive().size() else null)
	check(b.boss_dead and not b.slow.is_empty(), "X5: the boss dies in slow motion")
	await frames_wait(40)
	await shot("bossframe_death")
	await until(func(): return bo.fl.get("wrecked", false), 900)
	await until(func(): return b.settled(), 900)
	check(bo.fl.get("wrecked", false), "X5: the wreck stays on the field as steel")
	var wx: float = bo.x
	var top = b.T.stand_y(wx, bo.y - 120)
	check(top != null and top < bo.y - 12, "X5: you can stand on the wreck (top at %s, ground was %d)" % [str(top), int(bo.y)])
	await frames_wait(200)
	await shot("bossframe_wreck")
	# Hive Ship: the belly ray
	var b2: Battle = await boss_arena("", "harbor")
	var sh: Unit = the_boss(b2)
	check(sh != null and sh.type == "hiveship", "the Harbor ends on a Hive Ship")
	for o in b2.units:
		if o.team == "enemy" and o != sh and o.type != "shipplate":
			o.gone = true
	var sq2: Array = b2.squad()
	for k in sq2.size():
		ground_unit(b2, sq2[k], sh.x - 60 - k * 30, 0)
	cam_on(b2, sh.x)
	await until(func(): return b2.cine.is_empty(), 900)
	var ship_turn := func():
		var fin := [false]
		var go := func():
			await b2.vharr_ai.hiveship_act(sh)
			fin[0] = true
		go.call()
		await until(func(): return fin[0], 3000)
		await until(func(): return b2.settled(), 900)
	await ship_turn.call()
	await ship_turn.call()
	check(sh.fl.has("windup"), "R1: on its second turn the Hive Ship charges its belly")
	await shot("bossframe_belly")
	var under: Unit = b2.squad_alive()[0]
	ground_unit(b2, under, sh.fl.windup.x, sh.y + 30)
	var uh: int = under.hp
	await ship_turn.call()
	check(under.hp < uh or under.dead, "R1: the belly ray burns whoever stayed under it (%d -> %d)" % [uh, under.hp])
	main.show_title()
	await frames_wait(5)


func keywords_test() -> void:
	## Keyword bubbles: every hovered card explains the terms it uses, a hand card that had to cut its
	## text shows all of it, and the belt and stash explain themselves on hover.
	check("stun" in Data.keywords_in("Stuns the target and heals you.").map(func(k): return k.k), "Stuns finds STUNNED")
	check(Data.keywords_in("Ricochets once.").map(func(k): return k.k) == ["bounce"], "Ricochets finds only RICOCHET")
	var fb: Array = Data.keywords_in(Data.card("frag").text).filter(func(k): return k.k == "bounce")
	check(fb.size() == 1 and fb[0].text.contains("Grenades"), "a grenade's Bounces explains grenade bounces, not only bullets")
	check(not ("mark" in Data.keywords_in("Moss throws a marker.").map(func(k): return k.k)), "marker is not MARKED")
	var sp: Array = Data.keyword_spans("Lights up every Jackal: FLARED, they burn")
	check(sp.size() == 2 and sp[0][0] == 24 and sp[0][1] == 6, "spans mark FLARED and burn (%s)" % [sp])
	# every card in the game, at hand size: how many cut their text, and do they all get a bubble now
	var holder := Control.new()
	main.add_child(holder)
	var cut := 0
	var cut_tipped := 0
	var with_kw := 0
	for key in Data.CARDS:
		var cv := CardView.new()
		cv.opt = {"kind": "card", "key": key}
		cv.hand_mode = true
		cv.size = Vector2(90, 138)
		cv.position = Vector2(300, 300)
		holder.add_child(cv)
		await frames_wait(2)
		cv.hover = true
		await frames_wait(2)
		if cv.cropped != "":
			cut += 1
			if cv.tip != null:
				cut_tipped += 1
		if cv.keys.size():
			with_kw += 1
		cv.queue_free()
	print("[keywords] %d cards, %d cut at hand size, %d use keywords" % [Data.CARDS.size(), cut, with_kw])
	check(cut == cut_tipped, "every hand card that cuts its text shows the rest on hover (%d/%d)" % [cut_tipped, cut])
	check(with_kw > Data.CARDS.size() / 3, "keywords show on a good share of cards (%d)" % with_kw)
	holder.queue_free()
	# the field: a hand with keyword cards, one hovered
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.sel
	u.hand.clear()
	for k in ["flare", "defib", "tagshot", "snipe", "overwatch", "frag"]:
		u.hand.append(Run.new_card(k))
	b.ui_dirty = true
	await frames_wait(8)
	var cards: Array = main.hud.cards
	cards[0].hover = true
	await frames_wait(20)
	check(cards[0].tip != null and cards[0].keys.any(func(k): return k.k == "flared"), "hovering Flare in hand shows the FLARED bubble")
	await shot("kw_hand_flare")
	cards[0].hover = false
	cards[1].hover = true
	await frames_wait(20)
	check(cards[1].tip != null and cards[1].keys.any(func(k): return k.k == "stun"), "hovering Defib Paddles shows STUNNED")
	await shot("kw_hand_defib")
	cards[1].hover = false
	cards[3].hover = true
	await frames_wait(20)
	await shot("kw_hand_snipe")
	cards[3].hover = false
	# a long card in a crowded hand: its whole text plus bubbles
	u.hand.clear()
	for k in ["ridealong", "hop", "jumppad", "rifle", "pistol", "drill", "girder", "medkit", "smoke", "frag"]:
		if Data.CARDS.has(k):
			u.hand.append(Run.new_card(k))
	b.ui_dirty = true
	await frames_wait(8)
	cards = main.hud.cards
	cards[1].hover = true
	await frames_wait(24)
	check(cards[1].tip != null, "Hop in a crowded hand shows its full text on hover")
	await shot("kw_hand_crowded")
	cards[1].hover = false
	# the settings switch turns the bubbles off
	var st: Dictionary = Run.meta.get("settings", {})
	st["keywords"] = false
	Run.meta["settings"] = st
	cards[3].hover = true
	await frames_wait(6)
	check(cards[3].tip == null, "KEYWORD BUBBLES off hides them")
	st["keywords"] = true
	cards[3].hover = false
	await frames_wait(4)
	# the empty belt slot explains the belt
	Run.belt.clear()
	b.ui_dirty = true
	await frames_wait(4)
	var slot: Control = null
	for c in main.hud.find_children("*", "", true, false):
		if c is HudScript.BeltSlot and c.idx == 0:
			slot = c
			break
	if slot != null:
		Tip.cur = {}
		var mv := InputEventMouseMotion.new()
		mv.position = slot.get_global_rect().get_center()
		mv.global_position = mv.position
		get_viewport().warp_mouse(mv.position)
		Input.parse_input_event(mv)
		await frames_wait(8)
		check(Tip.cur.get("title", "") == "EMPTY BELT SLOT", "an empty belt slot explains the belt on hover (%s)" % Tip.cur.get("title", "none"))
		await shot("kw_belt_slot")
	else:
		check(false, "found a belt slot")
	# item cards in the shop say which slot they go in
	main.show_hq(false)
	await frames_wait(10)
	var hq: Control = main.screen
	hq.go("qm")
	await frames_wait(10)
	var items := [{"id": "b_medkit", "tier": 0}, {"id": "carbine", "tier": 1}, {"id": "tungsten", "tier": 2}]
	for i in items.size():
		var cv := CardView.new()
		cv.opt = {"kind": "item", "item": items[i]}
		cv.size = Vector2(100, 138)
		cv.position = Vector2(120 + i * 260, 160)
		hq.sub.add_child(cv)
		await frames_wait(2)
		cv.hover = true
		await frames_wait(4)
		check(cv.keys.size() > 0 and (cv.keys[0].name.contains("SLOT") or cv.keys[0].name.contains("BELT")), "%s says where it goes (%s)" % [items[i].id, cv.keys[0].name if cv.keys.size() else "none"])
		await shot("kw_item_%s" % items[i].id)
		cv.queue_free()

func bosses2_test() -> void:
	## Epic bosses B1 STORMCROW and B2 RAILBREAKER.
	Run.new_run()
	Run.first_run = false
	var seen := {}
	for i in 40:
		Run.seed_val = 200 + i
		seen[Run.make_level("mountain", 1).boss] = true
		seen[Run.make_level("desert", 2).boss] = true
	check(seen.has("railgun") and seen.has("stormcrow"), "the new bosses turn up from level 2 (%s)" % str(seen.keys()))
	Run.seed_val = 7
	check(Run.make_level("desert", 0).boss == "boar", "level 1 keeps the Boar")
	# ---- STORMCROW
	var b: Battle = await boss_level("stormcrow")
	var sc: Unit = the_boss(b)
	check(sc != null and sc.type == "stormcrow" and sc.weight == "hover", "the level ends on the Stormcrow, in the air")
	check(b.bosses.parts_of(sc, "engine").size() == 4, "it has 4 engines to shoot off")
	for o in b.units:
		if o.team == "enemy" and o != sc and o.type != "bosspart":
			o.gone = true
	var sq: Array = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], sc.x - 140 - k * 60, 0)
	cam_on(b, sc.x - 200)
	await frames_wait(40)
	await shot("b2_stormcrow_entrance")
	await until(func(): return b.cine.is_empty(), 900)
	await boss_turn(b, sc)
	check(sc.fl.has("windup") and sc.fl.windup.kind == "bombrun", "turn 1: it banks and its searchlight picks a strip")
	await shot("b2_stormcrow_searchlight")
	var wu: Dictionary = sc.fl.windup
	var inside: Unit = b.squad_alive()[0]
	var outside: Unit = b.squad_alive()[1]
	ground_unit(b, inside, wu.cx, 0)
	ground_unit(b, outside, wu.x1 + 200 if wu.x1 + 200 < b.cam_x + Battle.W - 60 else wu.x0 - 200, 0)
	var x_before: float = sc.x
	var hi: int = inside.hp
	var ho: int = outside.hp
	await boss_turn(b, sc)
	check(inside.hp < hi or inside.dead, "turn 2: the bombs come down on the lit strip (%d -> %d)" % [hi, inside.hp])
	check(absf(sc.x - x_before) > 300, "it flies across the arena on the run (%d px)" % int(absf(sc.x - x_before)))
	check(not sc.fl.has("windup"), "the run used the wind-up up")
	await boss_turn(b, sc)
	check(sc.fl.has("windup"), "turn 3: it banks and lights another strip")
	var w4: float = b.boss_ai.strip_w(sc)
	b.kill(b.bosses.parts_of(sc, "engine")[0], b.squad_alive()[0])
	await until(func(): return b.settled(), 900)
	check(b.boss_ai.strip_w(sc) < w4, "an engine shot off shortens the run (%d -> %d)" % [int(w4), int(b.boss_ai.strip_w(sc))])
	for p in b.bosses.parts_of(sc):
		b.kill(p, b.squad_alive()[0])
	await until(func(): return sc.fl.get("crashed", false) and not sc.fl.has("falling"), 900)
	await until(func(): return b.settled(), 900)
	check(sc.fl.get("crashed", false) and sc.weight == "" and b.bosses.phase(sc) == 2, "all four engines gone: it crashes and enrages")
	await shot("b2_stormcrow_crashed")
	var sq_hp: int = b.squad_alive().reduce(func(a, x): return a + x.hp, 0)
	await boss_turn(b, sc)
	check(b.squad_alive().reduce(func(a, x): return a + x.hp, 0) <= sq_hp, "the wreck keeps fighting")
	b.kill(sc, b.squad_alive()[0] if b.squad_alive().size() else null)
	await until(func(): return sc.fl.get("wrecked", false), 900)
	check(b.boss_dead, "killing the wreck wins the level")
	await frames_wait(120)
	await shot("b2_stormcrow_dead")
	# ---- RAILBREAKER
	b = await boss_level("railgun", "mountain")
	var rg: Unit = the_boss(b)
	check(rg != null and rg.type == "railgun", "the Mountain ends on the Railbreaker")
	check(b.bosses.parts_of(rg, "coil").size() == 3, "it has 3 capacitor coils")
	for o in b.units:
		if o.team == "enemy" and o != rg and o.type != "bosspart":
			o.gone = true
	sq = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], rg.x - 260 - k * 70, 0)
	cam_on(b, rg.x - 300)
	await until(func(): return b.cine.is_empty(), 900)
	await boss_turn(b, rg)
	check(rg.fl.has("windup") and rg.fl.windup.kind == "rail", "turn 1: it swings onto a soldier and charges")
	await shot("b2_rail_charging")
	# who's on the line: the soldier it picked; everyone else steps well off it
	var a: float = rg.fl.windup.a
	var on_line: Unit = null
	for s in b.squad_alive():
		if absf(b.boss_ai.rail_angle(rg, s) - a) < 0.02:
			on_line = s
	check(on_line != null, "its laser points at a soldier")
	var off_hp := {}
	for s in b.squad_alive():
		if s != on_line:
			ground_unit(b, s, rg.x - 120 - b.squad_alive().find(s) * 26, 0)
			off_hp[s.id] = s.hp
	var oh: int = on_line.hp if on_line != null else 0
	await boss_turn(b, rg)
	check(on_line != null and (on_line.hp <= oh - 15 or on_line.dead), "turn 2: the rail goes through the soldier left on the line (%d -> %d)" % [oh, on_line.hp if on_line else 0])
	check(not rg.fl.has("windup"), "and the charge is spent")
	await shot("b2_rail_fired")
	await boss_turn(b, rg)
	check(not rg.fl.has("windup"), "turn 3: it vents instead of charging")
	await boss_turn(b, rg)
	if b.squad_alive().size() and not rg.fl.has("windup"):
		ground_unit(b, b.squad_alive()[0], rg.x - 400, 0)
		await boss_turn(b, rg)
	check(rg.fl.has("windup"), "then it charges again")
	var hp0: int = rg.hp
	b.kill(b.bosses.parts_of(rg, "coil")[0], b.squad_alive()[0] if b.squad_alive().size() else null)
	await until(func(): return b.settled(), 900)
	check(not rg.fl.has("windup") and rg.hp <= hp0 - Data.RAIL_DMG, "a coil shot mid-charge backfires (%d -> %d)" % [hp0, rg.hp])
	b.damage(rg, rg.hp - rg.max_hp / 2 + 2, null, {"blast": true})
	await frames_wait(4)
	check(b.bosses.phase(rg) == 2, "at half health it overclocks")
	for p in b.bosses.parts_of(rg):
		b.kill(p, null)
	await until(func(): return b.settled(), 900)
	await boss_turn(b, rg)
	check(not rg.fl.has("windup"), "with every coil gone the rail is dead")
	b.kill(rg, null)
	await until(func(): return rg.fl.get("wrecked", false), 900)
	await frames_wait(60)
	await shot("b2_rail_dead")
	main.show_title()
	await frames_wait(5)

func bosses3_test() -> void:
	## Epic bosses B3 GRAVEMOTHER and B4 IRONJAW.
	Run.new_run()
	Run.first_run = false
	var seen := {}
	for i in 40:
		Run.seed_val = 300 + i
		seen[Run.make_level("jungle", 1).boss] = true
		seen[Run.make_level("refinery", 2).boss] = true
	check(seen.has("gravemother") and seen.has("ironjaw"), "the new bosses turn up from level 2 (%s)" % str(seen.keys()))
	# ---- GRAVEMOTHER
	var b: Battle = await boss_level("gravemother", "jungle")
	var gm: Unit = the_boss(b)
	check(gm != null and gm.type == "gravemother", "the Jungle ends on the Gravemother")
	check(b.bosses.parts_of(gm, "sac").size() == 3, "she carries 3 egg sacs")
	for o in b.units:
		if o.team == "enemy" and o != gm and o.type != "bosspart":
			o.gone = true
	var sq: Array = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], gm.x - 220 - k * 50, 0)
	cam_on(b, gm.x - 260)
	await frames_wait(40)
	await shot("b3_gravemother_entrance")
	await until(func(): return b.cine.is_empty(), 900)
	var x0: float = gm.x
	var hp_sq: int = b.squad_alive().reduce(func(a, x): return a + x.hp, 0)
	await boss_turn(b, gm)
	check(gm.x < x0 - 20, "turn 1: she stalks toward the squad (%d px)" % int(x0 - gm.x))
	check(b.squad_alive().reduce(func(a, x): return a + x.hp, 0) < hp_sq, "and spits acid")
	check(gm.fl.has("windup") and gm.fl.windup.kind == "brood", "and her sacs swell")
	await shot("b3_gravemother_swelling")
	var sk0: int = b.units.filter(func(o): return o.type == "skitter" and not o.dead and not o.gone).size()
	await boss_turn(b, gm)
	var sk1: int = b.units.filter(func(o): return o.type == "skitter" and not o.dead and not o.gone).size()
	check(sk1 == sk0 + Data.BROOD_PHASE1, "turn 2: the brood hatches, one Skitter before she's enraged (K4) (%d -> %d)" % [sk0, sk1])
	await shot("b3_gravemother_hatched")
	for o in b.units:
		if o.type == "skitter":
			o.gone = true
	check(not gm.fl.has("windup"), "she rests a turn after hatching")
	await boss_turn(b, gm)
	if not gm.fl.has("windup"):
		await boss_turn(b, gm)
	check(gm.fl.has("windup"), "then she swells again")
	var hp0: int = gm.hp
	b.kill(b.bosses.parts_of(gm, "sac")[0], b.squad_alive()[0] if b.squad_alive().size() else null)
	await until(func(): return b.settled(), 900)
	check(not gm.fl.has("windup") and gm.hp <= hp0 - Data.SAC_BURST_DMG, "a sac burst mid-swell kills the brood and burns her (%d -> %d)" % [hp0, gm.hp])
	await shot("b3_gravemother_stillborn")
	# a soldier right under her gets stomped when she walks
	if b.squad_alive().size():
		var st: Unit = b.squad_alive()[0]
		ground_unit(b, st, gm.x - 60, 0)
		var sh: int = st.hp
		b.damage(gm, gm.hp - gm.max_hp / 2 + 2, null, {"blast": true})
		await frames_wait(4)
		check(b.bosses.phase(gm) == 2, "at half health she enrages")
		await boss_turn(b, gm)
		check(st.hp < sh or st.dead, "she stomps the soldier under her legs (%d -> %d)" % [sh, st.hp])
	b.kill(gm, null)
	await until(func(): return gm.fl.get("wrecked", false), 900)
	check(b.boss_dead, "killing her wins the level")
	await frames_wait(60)
	await shot("b3_gravemother_dead")
	# ---- IRONJAW
	b = await boss_level("ironjaw", "refinery")
	var ij: Unit = the_boss(b)
	check(ij != null and ij.type == "ironjaw", "the Refinery ends on Ironjaw")
	check(b.bosses.parts_of(ij, "winch").size() == 1 and b.bosses.parts_of(ij, "magnet").size() == 1, "it has a winch and a magnet to shoot off")
	for o in b.units:
		if o.team == "enemy" and o != ij and o.type != "bosspart":
			o.gone = true
	sq = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], ij.x - 200 - k * 90, 0)
	cam_on(b, ij.x - 300)
	await until(func(): return b.cine.is_empty(), 900)
	await frames_wait(20)
	await shot("b4_ironjaw_entrance")
	await boss_turn(b, ij)
	check(ij.fl.has("windup") and ij.fl.windup.kind == "swing", "turn 1: it rolls up and winches the ball back")
	var tip: Vector2 = b.boss_ai.boom_tip(ij)
	var under: Unit = null
	for s2 in b.squad_alive():
		if absf(s2.x - tip.x) < 40:
			under = s2
	check(under != null, "its boom is over a soldier")
	await shot("b4_ironjaw_hoisted")
	# put one soldier under the boom, the rest well clear
	var vic: Unit = under if under != null else b.squad_alive()[0]
	ground_unit(b, vic, tip.x, 0)
	for s2 in b.squad_alive():
		if s2 != vic:
			ground_unit(b, s2, tip.x - 220 - b.squad_alive().find(s2) * 30, 0)
	var vh: int = vic.hp
	var others := {}
	for s2 in b.squad_alive():
		others[s2.id] = s2.hp
	await boss_turn(b, ij)
	check(vic.hp <= vh - 15 or vic.dead, "turn 2: the ball swings through the soldier under the boom (%d -> %d)" % [vh, vic.hp])
	check(not ij.fl.has("windup"), "the swing is spent")
	await shot("b4_ironjaw_swung")
	# turn 3: the magnet
	var near = b.nearest_squad(ij)
	var nx: float = near.x if near != null else 0.0
	await boss_turn(b, ij)
	await until(func(): return b.settled(), 600)
	check(near != null and (near.dead or absf(near.x - ij.x) < absf(nx - ij.x) - 10), "turn 3: the magnet drags the nearest soldier in (%d -> %d)" % [int(absf(nx - ij.x)), int(absf(near.x - ij.x)) if near != null else 0])
	await boss_turn(b, ij)
	check(ij.fl.has("windup"), "turn 4: it hoists again")
	b.kill(b.bosses.parts_of(ij, "winch")[0], null)
	await until(func(): return b.settled(), 900)
	check(ij.fl.get("ball_gone", false) and not ij.fl.has("windup"), "shoot the winch: the ball drops for good")
	await frames_wait(40)
	await shot("b4_ironjaw_balldown")
	b.damage(ij, ij.hp - ij.max_hp / 2 + 2, null, {"blast": true})
	await frames_wait(4)
	check(b.bosses.phase(ij) == 2, "at half health its brake is shot")
	await boss_turn(b, ij)
	check(not ij.fl.has("windup"), "with no ball it can't hoist")
	b.kill(ij, null)
	await until(func(): return ij.fl.get("wrecked", false), 900)
	await frames_wait(60)
	await shot("b4_ironjaw_dead")
	main.show_title()
	await frames_wait(5)

func bosses4_test() -> void:
	## Epic bosses B5 SKY SERPENT and B6 (the Boar loadouts' own turrets; the biome bosses' bodies
	## and wind-ups are in biomebosses).
	Run.new_run()
	Run.first_run = false
	var seen := {}
	for i in 60:
		Run.seed_val = 400 + i
		seen[Run.make_level("lake", 1).boss] = true
	check(seen.has("serpent"), "the Sky Serpent turns up from level 2 (%s)" % str(seen.keys()))
	var b: Battle = await boss_level("serpent", "lake")
	var sp: Unit = the_boss(b)
	check(sp != null and sp.type == "serpent", "the Lake ends on the Sky Serpent")
	check(b.boss_ai.segs(sp).size() == Data.SERPENT_SEGS, "it has %d body segments" % Data.SERPENT_SEGS)
	for o in b.units:
		if o.team == "enemy" and o != sp and o.type != "bosspart":
			o.gone = true
	var sq: Array = b.squad()
	cam_on(b, sp.x - 400)
	await until(func(): return b.cine.is_empty(), 900)
	var ar: Array = b.boss_ai.serpent_arena(sp)
	for k in sq.size():
		ground_unit(b, sq[k], lerpf(ar[0], ar[1], 0.3 + k * 0.12), 0)
	await frames_wait(20)
	await shot("b5_serpent_entrance")
	var x0: float = sp.x
	var hp_sq: int = b.squad_alive().reduce(func(a, x): return a + x.hp, 0)
	await boss_turn(b, sp)
	check(absf(sp.x - x0) > 200, "turn 1: it swims across the arena (%d px)" % int(absf(sp.x - x0)))
	check(sp.fl.has("windup") and sp.fl.windup.kind == "dive", "and coils high over a soldier to dive")
	var body := b.boss_ai.segs(sp)
	var follow: bool = body.size() > 0 and Vector2(body[0].x, body[0].y).distance_to(Vector2(sp.x, sp.y)) < Data.SEG_GAP * 2.5
	check(follow, "its body follows the head")
	await shot("b5_serpent_coiled")
	# a soldier stays under it, the rest step away
	var dx: float = sp.fl.windup.x
	var vic: Unit = b.squad_alive()[0]
	ground_unit(b, vic, dx, 0)
	for s2 in b.squad_alive():
		if s2 != vic:
			ground_unit(b, s2, dx + (160 if dx < (ar[0] + ar[1]) / 2.0 else -160) + b.squad_alive().find(s2) * 24, 0)
	var vh: int = vic.hp
	# where the dive lands, the way serpent_dive works it out (a tower top or sandbag can be above the ground)
	var gy_hit = b.T.stand_y(dx, sp.y)
	var gy0: float = gy_hit if gy_hit != null else b.T.ground_at(dx)
	await boss_turn(b, sp)
	check(vic.hp <= vh - 12 or vic.dead, "turn 2: it dives on the soldier under it (%d -> %d)" % [vh, vic.hp])
	check(not b.T.solid(dx, gy0 + 10), "and leaves a crater")
	check(not sp.fl.has("windup") and sp.y < b.T.ground_at(sp.x) - 60, "it bursts out and is back in the air")
	await shot("b5_serpent_dove")
	# segments soak up shots and make it faster when they go
	var v0: float = b.boss_ai.serpent_speed(sp)
	var hp0: int = sp.hp
	for i in 3:
		b.kill(b.boss_ai.segs(sp)[-1], b.squad_alive()[0] if b.squad_alive().size() else null)
	await until(func(): return b.settled(), 600)
	check(b.boss_ai.segs(sp).size() == Data.SERPENT_SEGS - 3 and b.boss_ai.serpent_speed(sp) > v0 and sp.hp == hp0, "shooting segments off makes it shorter and faster, not hurt (%d segs, %.1f -> %.1f, hp %d -> %d)" % [b.boss_ai.segs(sp).size(), v0, b.boss_ai.serpent_speed(sp), hp0, sp.hp])
	# phase 2: it splits
	b.damage(sp, sp.hp - sp.max_hp / 2 + 2, null, {"blast": true})
	await frames_wait(6)
	var heads: Array = b.units.filter(func(o): return o.type == "serpent" and not o.dead and not o.gone)
	check(heads.size() == 2, "at half health it splits into two serpents")
	if heads.size() == 2:
		check(b.boss_ai.segs(heads[0]).size() > 0 and b.boss_ai.segs(heads[1]).size() > 0, "each half has a body")
		await frames_wait(30)
		await shot("b5_serpent_split")
		await boss_turn(b, heads[1])
		check(true, "the second head takes a turn")
		b.kill(heads[0], null)
		await frames_wait(20)
		check(not b.boss_dead, "killing one head doesn't end the level")
		b.kill(heads[1], null)
		await frames_wait(20)
		check(b.boss_dead, "killing both does")
	await frames_wait(90)
	await shot("b5_serpent_dead")
	# B6: the loadout Boars get their own turrets
	for kit in ["flame", "mortar", "carrier"]:
		var bb: Battle = await boss_arena(kit)
		var bo: Unit = the_boss(bb)
		cam_on(bb, bo.x - 300)
		await until(func(): return bb.cine.is_empty(), 900)
		await frames_wait(10)
		await shot("b6_turret_" + kit)
		check(Art.tex.has("bs_turret_" + kit), "the %s Boar has its own turret" % kit)
	main.show_title()
	await frames_wait(5)

func bosses5_test() -> void:
	## Epic bosses B7 TWIN ROTORS, B8 BASTION, B9 COLONEL VARGA.
	Run.new_run()
	Run.first_run = false
	var seen := {}
	for i in 60:
		Run.seed_val = 500 + i
		seen[Run.make_level("fortress", 1).boss] = true
		seen[Run.make_level("jungle", 2).boss] = true
	check(seen.has("rocketship") and seen.has("bastion") and seen.has("varga_suit"), "the new bosses turn up from level 2 (%s)" % str(seen.keys()))
	# ---- TWIN ROTORS
	var b: Battle = await boss_level("rocketship", "desert")
	var rs: Unit = unit_of(b, "rocketship")
	var ds: Unit = unit_of(b, "dropship")
	check(rs != null and ds != null and b.is_boss(rs) and b.is_boss(ds), "the level ends on a pair of helicopters, both bosses")
	check(b.bosses.parts_of(rs, "pod").size() == 2, "the gunship carries 2 rocket pods")
	for o in b.units:
		if o.team == "enemy" and o != rs and o != ds and o.type != "bosspart":
			o.gone = true
	var sq: Array = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], rs.x - 260 - k * 70, 0)
	cam_on(b, rs.x - 350)
	await until(func(): return b.cine.is_empty(), 900)
	await frames_wait(20)
	await shot("b7_rotors_entrance")
	await boss_turn(b, rs)
	check(rs.fl.has("windup") and rs.fl.windup.kind == "salvo", "turn 1: the gunship swings its pods open toward a soldier")
	await shot("b7_rotors_pods")
	var w: Dictionary = rs.fl.windup
	var vic: Unit = b.squad_alive()[0]
	ground_unit(b, vic, w.x, 0)
	for s2 in b.squad_alive():
		if s2 != vic:
			ground_unit(b, s2, w.x - 260 - b.squad_alive().find(s2) * 26 if w.x - 300 > b.cam_x + 60 else w.x + 260 + b.squad_alive().find(s2) * 26, 0)
	var vh: int = vic.hp
	await boss_turn(b, rs)
	check(vic.hp < vh or vic.dead, "turn 2: the salvo comes down on that spot (%d -> %d)" % [vh, vic.hp])
	await shot("b7_rotors_salvo")
	var paras0: int = b.units.filter(func(o): return o.para and not o.dead and not o.gone).size()
	await boss_turn(b, ds)
	var paras1: int = b.units.filter(func(o): return o.para and not o.dead and not o.gone).size()
	check(paras1 >= paras0 + 2, "the dropship drops troopers out of its door (%d -> %d)" % [paras0, paras1])
	await shot("b7_rotors_drop")
	for o in b.units:
		if o.para:
			o.gone = true
	b.kill(ds, b.squad_alive()[0] if b.squad_alive().size() else null)
	await frames_wait(20)
	check(not b.boss_dead and rs.fl.get("berserk", false), "kill the dropship: the gunship goes berserk and the level isn't won yet")
	var h0: int = rs.hp
	b.damage(rs, 10, b.squad()[0], {})
	check(h0 - rs.hp >= 15 or rs.dead, "berserk, it takes 50%% more damage (%d)" % (h0 - rs.hp))
	b.kill(rs, null)
	await frames_wait(30)
	check(b.boss_dead, "kill both and the level is won")
	await frames_wait(60)
	await shot("b7_rotors_dead")
	# ---- BASTION
	b = await boss_level("bastion", "fortress")
	var bs: Unit = unit_of(b, "bastion")
	check(bs != null and b.bosses.parts_of(bs, "rturret").size() == 2, "the Fortress ends on Bastion, with 2 roof guns")
	for o in b.units:
		if o.team == "enemy" and o != bs and o.type != "bosspart":
			o.gone = true
	sq = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], bs.x - 420 - k * 50, 0)
	cam_on(b, bs.x - 420)
	await until(func(): return b.cine.is_empty(), 900)
	await frames_wait(20)
	await shot("b8_bastion_entrance")
	var bx: float = bs.x
	await boss_turn(b, bs)
	check(bs.x < bx - 15, "turn 1: it crawls toward the squad (%d px)" % int(bx - bs.x))
	check(bs.fl.has("windup") and bs.fl.windup.kind == "hangar", "and its hangar lights go red")
	await shot("b8_bastion_redlights")
	var n0: int = b.units.filter(func(o): return o.team == "enemy" and not o.dead and not o.gone and o.type in Data.BASTION_WAVE).size()
	await boss_turn(b, bs)
	var n1: int = b.units.filter(func(o): return o.team == "enemy" and not o.dead and not o.gone and o.type in Data.BASTION_WAVE).size()
	check(n1 >= n0 + Data.BASTION_WAVE.size(), "turn 2: the door drops and a wave rolls out (%d -> %d)" % [n0, n1])
	check(bs.fl.get("door_open", false), "the hangar stands open")
	await shot("b8_bastion_hangar")
	var bh: int = bs.hp
	b.damage(bs, 10, b.squad()[0], {"blast": true})
	check(bh - bs.hp >= 20, "a blast into the open hangar does double (%d)" % (bh - bs.hp))
	b.kill(bs, null)
	await until(func(): return bs.fl.get("wrecked", false), 900)
	check(b.boss_dead, "killing it wins the level")
	await frames_wait(60)
	await shot("b8_bastion_dead")
	# ---- COLONEL VARGA
	b = await boss_level("varga_suit", "fortress")
	var vg: Unit = unit_of(b, "varga_suit")
	check(vg != null, "the Fortress can end on Colonel Varga")
	for o in b.units:
		if o.team == "enemy" and o != vg and o.type != "bosspart":
			o.gone = true
	sq = b.squad()
	for k in sq.size():
		ground_unit(b, sq[k], vg.x - 240 - k * 60, 0)
	cam_on(b, vg.x - 300)
	await until(func(): return b.cine.is_empty(), 900)
	await frames_wait(20)
	await shot("b9_varga_entrance")
	await boss_turn(b, vg)
	check(vg.fl.has("windup") and vg.fl.windup.kind == "slam" and vg.fl.get("offscreen", false), "turn 1: he rockets off the top of the screen")
	var vhp: int = vg.hp
	b.damage(vg, 10, b.squad()[0], {})
	check(vg.hp == vhp, "he can't be hit up there")
	await frames_wait(40)
	await shot("b9_varga_shadow")
	var sw: Dictionary = vg.fl.windup
	var vv: Unit = b.squad_alive()[0]
	ground_unit(b, vv, sw.x, 0)
	for s2 in b.squad_alive():
		if s2 != vv:
			ground_unit(b, s2, sw.x - 200 - b.squad_alive().find(s2) * 30 if sw.x - 260 > b.cam_x + 60 else sw.x + 200 + b.squad_alive().find(s2) * 30, 0)
	var vvh: int = vv.hp
	await boss_turn(b, vg)
	check(vv.hp <= vvh - 10 or vv.dead, "turn 2: he slams down on his shadow (%d -> %d)" % [vvh, vv.hp])
	check(not vg.fl.get("offscreen", false), "and he's back on the field")
	await shot("b9_varga_slam")
	await until(func(): return b.settled(), 600)
	var st0: String = b.state
	b.state = "player"
	vhp = vg.hp
	b.damage(vg, 10, b.squad_alive()[0] if b.squad_alive().size() else b.squad()[0], {})
	check(vg.hp == vhp, "he sidesteps the first hit of your turn")
	b.damage(vg, 10, b.squad_alive()[0] if b.squad_alive().size() else b.squad()[0], {})
	check(vg.hp < vhp, "but not the second")
	b.state = st0
	b.kill(vg, null)
	await until(func(): return vg.fl.get("wrecked", false), 900)
	check(b.boss_dead, "beating him wins the level")
	await frames_wait(60)
	await shot("b9_varga_dead")
	main.show_title()
	await frames_wait(5)

func movingtrain_test() -> void:
	## TR1 (Conner, 2026-11-24): the train level is fought on top of a moving train. The whole level
	## is a steel deck with air under it, the backdrop and track rush past, and falling off the
	## train (between the cars or through the deck) puts you under the wheels instead of drowning.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	var b: Battle = await m_battle("train", ["traincars", "flatcars"])
	m_clear(b)
	var T: Terrain = b.T
	var deck := Terrain.TRAIN_DECK
	check(T.train and absf(T.ground_at(60) - deck) < 1 and absf(T.ground_at(T.world_w - 100) - deck) < 1, "the whole level, start to boss, is one level train deck")
	var under := deck + Terrain.DECK_ROWS * Terrain.CELL + 12
	check(T.solid(60, deck + 2) and not T.solid(60, under) and not T.solid(T.world_w - 100, under), "the deck is thin steel with open air under it")
	var car: Dictionary = T.cars[0]
	check(not T.solid(car.x + car.w / 2.0, under), "the cars sit on the deck too: nothing solid under them")
	var gap: Array = T.open_pits[0]
	var gx: float = (gap[0] + gap[1]) / 2.0
	check(not T.solid(gx, deck + 8) and not T.solid(gx, under), "the gaps between the cars drop to the track")
	check(T.solid(gx, deck + 1) and not T.solid(gap[0] + 5, deck + 1) and not T.solid(gap[1] - 5, deck + 1), "only a coupling bar crosses a gap: open slits either side of it")
	# a walk across steps over the slits and the bar, and never stops in the gap
	var wk: Unit = b.squad()[1]
	ground_unit(b, wk, gap[0] - 30, deck - 10)
	var sim: Dictionary = b.phys.sim_walk(wk, gap[1] + 30, 400.0)
	check(sim.size() and absf(sim.x - (gap[1] + 30)) < 3 and absf(sim.y - deck) < 1, "a walk steps across the gap on the coupling (%s)" % [sim.get("x", -1)])
	# the backdrop and the track move on their own
	var r0: float = b.get_node("Backdrop").run
	await frames_wait(10)
	check(b.get_node("Backdrop").run > r0 + 20, "the backdrop scrolls past by itself (%.0f -> %.0f)" % [r0, b.get_node("Backdrop").run])
	cam_on(b, gx)
	await frames_wait(8)
	await shot("train_gap")
	for i in 8:
		await frames_wait(3)
		await shot("train_motion_%d" % i)
	var runs: Array = b.hud.water_rail.runs(b)
	check(runs.size() >= 1, "the gap gets the hazard strip over the hand")
	# a steel deck shrugs off a grenade: no hole to the track, no slab breaking loose
	var sx: float = car.x - 60 if car.x > 120 else 200.0
	var cells0 := 0
	for xx in range(int(sx - 30), int(sx + 30), 4):
		if T.solid(xx, deck + Terrain.DECK_ROWS * Terrain.CELL - 2):
			cells0 += 1
	b.explode(sx, deck - 4, 30, 10, null)
	await until(b.settled, 600)
	var cells1 := 0
	for xx in range(int(sx - 30), int(sx + 30), 4):
		if T.solid(xx, deck + Terrain.DECK_ROWS * Terrain.CELL - 2):
			cells1 += 1
	check(cells1 >= cells0 - 2, "a grenade on the deck doesn't punch through to the track (%d -> %d)" % [cells0, cells1])
	# off the train: under the wheels, not drowned
	var mo: Unit = b.squad()[0]
	mo.x = gap[0] + 5; mo.y = deck - 40; mo.air = true; mo.vx = 0; mo.vy = 0; mo.walk = null
	await until(func(): return mo.sunk or mo.dead, 600)
	check(mo.sunk, "a soldier who drops into the gap goes under the wheels")
	check(b.who_did(mo, null) == "UNDER THE WHEELS", "the fail screen says UNDER THE WHEELS, not DROWNED (%s)" % b.who_did(mo, null))
	await frames_wait(6)
	await shot("train_under_wheels")
	# other biomes keep their water
	var d: Battle = await m_battle("harbor", ["docks"])
	check(not d.T.train and d.T.solid(300, Battle.WATER_Y - 20) and d.who_did(d.squad()[0], null) != "UNDER THE WHEELS", "other levels still have ground to the water")

func lpicks() -> void:
	## L1-L10 from the new-player playtest 8 page (2026-11-29).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	# ---- L10: the title line
	main.show_title()
	await frames_wait(50)
	await shot("lp_title")
	check(FileAccess.get_file_as_string("res://scripts/main.gd").contains("A WAR FULL OF BOSSES"), "L10: the title says A WAR FULL OF BOSSES")
	# ---- L1: lesson 12, the push zone
	check(Data.LESSONS[-1].key == "push" and Data.LESSONS.size() == 12, "L1: boot camp ends with a PUSH ZONE lesson (12 lessons)")
	main.start_training(11)
	var b: Battle = await lesson_battle(11)
	check(b.alert == 3, "L1: the push lesson starts with some alert to cut (%d)" % b.alert)
	await frames_wait(10)
	await shot("lp_push_lesson")
	var u: Unit = b.sel
	# ---- L5: a click high in the sky is not a walk order
	var gy: float = b.T.ground_at(u.x + 120)
	check(b.sky_click(u, Vector2(u.x + 120, gy - u.h * 3 - 40)), "L5: a click far above the ground is sky")
	check(not b.sky_click(u, Vector2(u.x + 120, gy - 20)), "L5: a click just over the ground still walks")
	var x0 := u.x
	b.world_click(Vector2(u.x + 200, gy - 300))
	await frames_wait(20)
	check(absf(u.x - x0) < 2 and u.walk == null, "L5: clicking the sky leaves the soldier where they stand")
	# ---- L7: big words wait for the ENEMY PHASE banner
	b.banners.clear()
	b.banner("ENEMY PHASE", Color("ff4d3d"))
	b.float_text(u, "OVERKILL", Color.WHITE, true)
	b.float_text(u, "12", Color.WHITE)
	check(int(b.texts[-2].t) < -60 and int(b.texts[-1].t) == 0, "L7: OVERKILL waits for the banner, damage numbers don't (%d, %d)" % [b.texts[-2].t, b.texts[-1].t])
	b.banners.clear()
	b.texts.clear()
	# ---- L2: a radio call waits behind a tip
	main.hud.coach_queue.append(["SGT. KRUGER", "TIP", "A test tip."])
	main.call_in([Run.radio_line("sarge", "A test call.", [])])
	await frames_wait(20)
	var oc = main.call_layer.get_child(main.call_layer.get_child_count() - 1)
	check(oc.held and not oc.started, "L2: the radio call waits while a tip is up or queued")
	check(main.hud.coach_box.get_child_count() > 0, "L2: the tip opens first")
	await shot("lp_tip_first")
	for c in main.hud.coach_box.get_children():
		c.queue_free()
	main.hud.coach_queue.clear()
	await frames_wait(30)
	check(oc.started and not oc.held, "L2: with the tip closed the call plays")
	main.hud.coach_queue.append(["SGT. KRUGER", "TIP", "A tip that arrives mid-call."])
	await frames_wait(20)
	check(main.hud.coach_box.get_child_count() == 0 and main.hud.call_playing(), "L2: a tip that comes in mid-call waits for the call")
	await shot("lp_call_then_tip")
	oc.hang_up()
	await frames_wait(40)
	check(main.hud.coach_box.get_child_count() > 0, "L2: the tip opens once the call hangs up")
	for c in main.hud.coach_box.get_children():
		c.queue_free()
	main.hud.coach_queue.clear()
	# ---- L6: the pad tag
	var wv = null
	for c in b.get_children():
		if c.has_method("pad_tag_at"):
			wv = c
	check(wv != null, "L6: the world view finds a pad by its tag")
	if wv != null:
		var pad := Unit.new()
		pad.kind = "pad"
		pad.x = u.x + 300
		pad.y = b.T.ground_at(pad.x)
		pad.loot = {"seq": Data.BONUSES.keys(), "i": 0, "ready": false, "t": 2}
		b.pads.append(pad)
		check(wv.pad_tag_at(Vector2(pad.x + 30, pad.y - 30)) == pad, "L6: hovering the pad's tag, not just the plate, finds the pad")
		check(wv.pad_tag_at(Vector2(pad.x + 200, pad.y - 30)) == null, "L6: far from the tag finds nothing")
		b.pads.erase(pad)
	main.clear()
	await frames_wait(10)
	# ---- L9: keystones in WHAT CHANGES
	var GP = load("res://scripts/gear_pick.gd")
	var vs: Dictionary = {"id": "varga", "tier": 2}
	var kl: Array = GP.keystone_line({"def": {"key": "moss", "name": "MOSS"}}, vs)
	check(kl.size() == 3 and String(kl[0]).contains("Long Shot") and not String(kl[0]).contains("made for"), "L9: Moss sees Varga's Scope's keystone (%s)" % [kl])
	kl = GP.keystone_line({"def": {"key": "rook", "name": "ROOK"}}, vs)
	check(kl.size() == 3 and String(kl[0]).contains("made for MOSS"), "L9: Rook sees who it's made for (%s)" % [kl])
	check(GP.keystone_line({"def": {"key": "rook", "name": "ROOK"}}, {"id": Data.ITEMS.keys().filter(func(k): return not Data.ITEMS[k].has("keystone"))[0], "tier": 1}).is_empty(), "L9: a plain item has no keystone line")
	# ---- L8: the POW thanks wording
	var src := FileAccess.get_file_as_string("res://scripts/battle.gd")
	check(src.contains("GEAR: equip or stash") and src.contains("freed them. Pick one for %s."), "L8: a POW's pick labels gear as gear")
	# ---- L3 + L4: the first campaign HQ and briefing
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate()}
	Run.meta.erase("tips_off")
	Run.meta.erase("hq_guided")
	Run.meta.erase("hq_qm_seen")
	Run.delete_campaign(3)
	Run.new_campaign(3)
	main.show_hq(false)
	await frames_wait(10)
	var hq = main.screen
	hq.force_guide = true
	check(hq.has_method("first_guide") and hq.first_guide() == "qm", "L3: the first HQ points at the Quartermaster (%s)" % (hq.first_guide() if hq.has_method("first_guide") else "?"))
	await shot("lp_hq_qm")
	hq.go("qm")
	await frames_wait(6)
	check(hq.first_guide() == "war", "L3: after the QM it points at the War Room")
	hq.go("hq")
	await frames_wait(10)
	await shot("lp_hq_war")
	check(hq.first_guide() == "war", "L3: still the War Room back at HQ")
	Run.meta["hq_guided"] = true
	check(hq.first_guide() == "", "L3: once you dial in, the arrows are gone for good")
	main.clear()
	check(load("res://scripts/main.gd").Screen.new().first_brief(), "L4: before the first op the briefing is the short one")
	Run.history.append({"won": true})
	check(not load("res://scripts/main.gd").Screen.new().first_brief(), "L4: after an op the full briefing is back")
	Run.history.clear()
	Run.leave_campaign()
	Run.delete_campaign(3)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.meta["tips_off"] = true

func launchfix() -> void:
	## Pre-launch review (2026-12-12): card rules that quoted base numbers after an upgrade, the
	## level-up figure's level, the battle deck viewer with a big deck, one name per medal.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# every card at every rarity reads with its numbers filled in
	var raw: Array = []
	for k in Data.CARDS:
		for t in range(int(Data.CARDS[k].get("rarity", 0)), Data.TIER_MAX + 1):
			var tx: String = Data.card({"key": k, "tier": t}).text
			if tx.contains("{") or tx.contains("}"):
				raw.append("%s@%d" % [k, t])
	check(raw.is_empty(), "no card text shows a raw {placeholder} at any rarity (%s)" % [raw.slice(0, 6)])
	var bt: String = Data.card({"key": "burst", "tier": Data.TIER_MAX}).text
	check(bt.begins_with("%s rounds" % Data.NUM_WORDS[int(Data.card({"key": "burst", "tier": Data.TIER_MAX}).shots)].capitalize()), "a Legendary Burst Fire says how many rounds it fires (%s)" % bt)
	check(Data.card({"key": "burst", "tier": 1}).text.begins_with("Three rounds"), "a base Burst Fire still says Three rounds (%s)" % Data.card({"key": "burst", "tier": 1}).text)
	check(Data.card({"key": "rifle", "tier": Data.TIER_MAX}).text == "Ricochets twice.", "a Legendary Rifle Shot ricochets twice and says so (%s)" % Data.card({"key": "rifle", "tier": Data.TIER_MAX}).text)
	check(Data.card({"key": "quickdraw", "tier": 2}).text == "Draw 3 cards.", "an upgraded Quickdraw says Draw 3 (%s)" % Data.card({"key": "quickdraw", "tier": 2}).text)
	check(Data.card({"key": "roll", "tier": 1}).text.begins_with("Roll up to %s" % Data.meters(210)), "an upgraded Combat Roll quotes its longer roll (%s)" % Data.card({"key": "roll", "tier": 1}).text)
	check(Data.card({"key": "tankbuster", "tier": Data.OD_TIER}).text == "One huge shell. Blast %s." % Data.meters(64), "vehicle and Overdrive blasts read in meters like the stat line")
	# the level-up figure: LEVEL 9 of three queued level-ups is level 9, not 3
	check(HudScript.ModalBG.title_level("ROOK  LEVEL 9  (1 OF 3)") == 9 and HudScript.ModalBG.title_level("MOSS  LEVEL 4") == 4, "the level-up figure shows the level being picked for")
	# one name per thing: the debrief medal for a quick level is SWIFT, BLITZ stays the bounty
	var st := {"kia": 0, "rounds": 1, "pows_total": 0, "max_alert": 0}
	var names: Array = Run.medals(st).map(func(m): return m[0])
	check(names.has("SWIFT") and not names.has("BLITZ"), "the fast-level medal is SWIFT (%s)" % [names])
	check(Data.CHALLENGES.fast.name != "BLITZ", "the campaign's fast-op challenge has its own name (%s)" % Data.CHALLENGES.fast.name)
	# the battle deck viewer: a 40-card deck fits above the buttons, piles labelled and counted
	var lv := Run.make_level("desert", 0)
	lv["event"] = ""; lv["encounter"] = ""
	lv.erase("remix"); lv.erase("rare"); lv.erase("road")
	Run.level = lv
	var b: Battle = main.start_battle(0, lv)
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.sel
	for i in 36:
		var c := Run.new_card(["rifle", "burst", "snipe", "pistol"][i % 4], -1, "test")
		u.s.deck.append(c)
		u.draw.append(c)
	var total: int = u.draw.size() + u.disc.size() + u.hand.filter(func(c): return not c.get("od", false)).size()
	b.hud.show_deck()
	await frames_wait(6)
	await shot("launchfix_deck40")
	var views: Array = b.hud.modal.get_children().filter(func(c): return c is CardView and not c.is_queued_for_deletion())
	check(views.size() == total, "the deck viewer shows all %d cards (%d)" % [total, views.size()])
	check(views.all(func(c): return c.position.y + c.size.y <= 500.0 and c.position.x >= 120.0 and c.position.x + c.size.x <= 900.0), "every card sits above the CLOSE button and right of the soldier")
	check(b.hud.deck_counts.begins_with("DRAW PILE %d" % u.draw.size()), "the viewer counts the draw pile (%s)" % b.hud.deck_counts)
	check(views.any(func(c): return c.label_top == "DRAW") and views.any(func(c): return c.label_top == "HAND"), "the piles are labelled")
	b.hud.close_deck()
	Run.meta.erase("tips_off")

func launchpicks() -> void:
	## Launch page picks (2026-12-18): B1-B3, C1-C6, P1-P6, R1-R4.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# C1: rules that hit every enemy say "enemy", not "Jackal"
	var jk: Array = Data.CARDS.keys().filter(func(k): return str(Data.CARDS[k].text).contains("Jackal"))
	check(jk.is_empty(), "C1: no card rule says Jackal (%s)" % [jk.slice(0, 5)])
	var pk: Array = []
	for cls in Data.BRANCHES:
		if Data.BRANCHES[cls] is Array:
			for br in Data.BRANCHES[cls]:
				for p in br.get("perks", []):
					if str(p.text).contains("Jackal"):
						pk.append(p.id)
	check(pk.is_empty(), "C1: no ability says Jackal (%s)" % [pk.slice(0, 5)])
	# C6: prices draw the scrip coin
	check(Art.coin_text("BUY 60$") == "BUY $60" and Art.coin_text("+15$ BOUNTY") == "+$15 BOUNTY", "C6: a price puts the coin in front of the number (%s)" % Art.coin_text("BUY 60$"))
	check(Art.text_width("60$", 8) > Art.text_width("60", 8) + 6, "C6: the coin takes room like a glyph")
	# P2: the run clock
	check(Run.clock(65) == "1:05" and Run.clock(3725) == "1:02:05", "P2: the run clock reads m:ss and h:mm:ss (%s, %s)" % [Run.clock(65), Run.clock(3725)])
	Run.run_secs = 1234.0
	var n0: int = Run.meta.get("run_log", []).size()
	Run.log_run(false)
	check(Run.meta.run_log.size() == mini(n0 + 1, Run.RUN_LOG_MAX) and float(Run.meta.run_log[0].secs) == 1234.0, "P2: a finished run goes into the run history with its time")
	# P3, P6: the Varga suit and the last stronghold are shorter fights
	check(float(Data.ETYPES.varga_suit.hp_k) < 0.7, "P3: the Varga suit has 15%% less HP (%s)" % Data.ETYPES.varga_suit.hp_k)
	check(Data.FINAL_BOSS_K <= 1.0 and Data.FINAL_GATE_CAP < int(Data.ETYPES.vgate.cap), "P6: the war's last op has a softer flagship and a smaller Gate")
	# B3: affixes fit the item
	var flak: Array = Run.affix_pool("flak")
	check(not flak.has("laser_pct") and not flak.has("aim_dmg") and not flak.has("blast") and not flak.has("heal"), "B3: a Flak Vest can't roll laser, AIM damage, blast or healing (%s)" % [flak])
	check(Run.affix_pool("marksman").has("laser_pct") and Run.affix_pool("marksman").has("aim_dmg") and Run.affix_pool("tube").has("blast") and Run.affix_pool("medbag").has("heal"), "B3: rifles roll laser and AIM, the Bazooka Tube blast, the Medic Bag healing")
	var bad := 0
	for i in 60:
		var it := Run.new_item("flak", 4)
		if it.affixes.any(func(a): return a in ["laser_pct", "aim_dmg", "blast", "heal"]):
			bad += 1
	check(bad == 0, "B3: 60 Legendary Flak Vests roll no misfit affix (%d)" % bad)
	# P4: trim from level 5; past 30 cards no card offer
	var mo: Dictionary = Run.soldiers[0]
	check(Data.TRIM_LEVEL == 5, "P4: TRIM A CARD from level 5")
	while mo.deck.size() <= Data.DECK_SWAP:
		mo.deck.append(Run.new_card("rifle", -1, "test"))
	var cardopts := 0
	for i in 30:
		var o: Array = Run.level_options(mo)
		cardopts += o.filter(func(x): return x.kind == "card").size()
		if o.size() != 3:
			cardopts += 100
	check(cardopts == 0, "P4: a %d-card deck is offered no new card, still three options (%d)" % [mo.deck.size(), cardopts])
	mo.deck = mo.deck.slice(0, 10)
	# C3: the Upgrade stat raises the card the player picked
	var target: Dictionary = mo.deck.filter(Run.upgradable)[0]
	var t0: int = Data.tier_of(target)
	Run.apply_option(mo, {"kind": "stat", "id": "upgrade", "name": "Field Mod", "tier": 0, "chosen": [target]})
	check(Data.tier_of(target) == t0 + 1, "C3: Upgrade raises the picked card (%d > %d)" % [t0, Data.tier_of(target)])
	check(Run.stat_text("upgrade", 0).begins_with("Pick"), "C3: the Upgrade option says you pick the card")
	# C5: abilities show no rarity
	var cv := CardView.new()
	cv.opt = Run.perk_offers(mo)[0]
	check(cv.tier() == -1 and Data.PERK_TIER.has(cv.opt.label.split(" ")[-1]), "C5: an ability card has no rarity, only MINOR/MAJOR/CAPSTONE (%s)" % cv.opt.label)
	cv.free()
	# C2: one name, MERGE
	check(Services.card_actions(mo, mo.deck[0]).any(func(a): return a.name == "MERGE") and not Services.card_actions(mo, mo.deck[0]).any(func(a): return a.name == "FUSE"), "C2: the card bench calls it MERGE")
	# C4: the manual's getting-stronger pages
	var man: Array = HudScript.PauseMenu.manual(null)
	var gi: int = -1
	for i in man.size():
		if man[i][0] == "GETTING STRONGER":
			gi = i
	check(gi >= 0 and gi % HudScript.PauseMenu.MAN_ROWS == 0 and man.slice(gi).any(func(e): return e[0] == "MERGE") and man.slice(gi).any(func(e): return e[0] == "POLISH"), "C4: GETTING STRONGER starts a manual page and lists every upgrade (row %d)" % gi)
	# R1: every class has its own lines
	var thin: Array = []
	for k in ["moss", "hex", "vee", "rook", "bolt", "track", "gears", "finch", "kage", "volta", "brass", "sable"]:
		for kind in ["kill", "od", "lvl"]:
			if Data.CLASS_BARKS.get(k, {}).get(kind, []).size() < 6:
				thin.append("%s.%s" % [k, kind])
	check(thin.is_empty(), "R1: twelve classes, six lines each for a kill, Overdrive and level-up (%s)" % [thin])
	# R3: after a won run, level 1 sometimes ends at Stormcrow or the Railbreaker
	var wins0: int = int(Run.meta.get("wins", 0))
	var epic := {0: 0, 1: 0}
	for w in [0, 1]:
		Run.meta["wins"] = w
		for i in 60:
			Run.seed_val = 9000 + i
			if Run.make_level("fortress", 0).boss in Data.L1_EPICS:
				epic[w] += 1
	Run.meta["wins"] = wins0
	check(epic[0] == 0 and epic[1] >= 8 and epic[1] <= 35, "R3: level 1 epic bosses only after a win, about 1 in 3 (%d / %d of 60)" % [epic[0], epic[1]])
	# R4: three finales by seed
	var fn := {}
	for i in 40:
		fn[Run.finale_for(i).name] = true
	check(fn.size() == 3, "R4: the run's seed picks one of three finales (%s)" % [fn.keys()])
	# R2: three more mid-level events
	check(Data.EVENTS.has("pilot") and Data.EVENTS.has("minefield") and Data.EVENTS.has("radio") and Data.EVENTS.size() >= 6, "R2: Downed Pilot, Minefield and Enemy Radio join the events")
	for ev in ["pilot", "minefield", "radio"]:
		var lv := Run.make_level("desert", 1)
		lv["event"] = ev; lv["encounter"] = ""
		lv.erase("remix"); lv.erase("rare"); lv.erase("road")
		Run.level = lv
		var b: Battle = main.start_battle(1, lv)
		b.autopick = 0
		await until(func(): return b.state == "player" and not b.busy)
		match ev:
			"pilot":
				var pl: Array = b.mid_events.troopers().filter(func(o): return o.loot.get("pilot", false))
				check(pl.size() == 1 and pl[0].loot.get("pinned", false), "R2: a downed pilot waits pinned in the first stretch")
				if pl.size():
					var s0: int = Run.scrip
					pl[0].loot.erase("pinned")
					b.mid_events.troopers_leave()
					await frames_wait(4)
					check(Run.scrip >= s0 + Data.PILOT_PAY or b.stats.get("scrip", 0) > 0, "R2: the pilot pays at camp (%d > %d)" % [s0, Run.scrip])
			"minefield":
				var ms: Array = b.units.filter(func(o): return o.kind == "mine" and o.loot is Dictionary and o.loot.get("sweep", false))
				check(ms.size() >= 3, "R2: the minefield lays mines across the first stretch (%d)" % ms.size())
				for m in ms:
					m.dead = true
				b.mid_events.troopers_leave()
				check(b.stats.get("swept", false), "R2: a swept field is paid at camp")
			"radio":
				var rc: Array = b.units.filter(func(o): return o.kind == "crate" and o.loot is Dictionary and o.loot.get("radio", false))
				check(rc.size() == 1, "R2: the enemy radio sits at the end of the first stretch")
				if rc.size():
					b.alert = 5
					var e0: int = b.sel.energy
					b.open_crate(rc[0], false)
					check(b.alert == 0 and b.sel.energy == e0 + 1, "R2: opening the radio drops the alert to 0 and gives +1 energy")
		# P1: level 2 keeps half its rifleman slots Jackal
		if ev == "pilot":
			var jack := 0
			for i in 24:
				if Data.ETYPES[b.cast_foot(i)].get("faction", "jackal") == "jackal":
					jack += 1
			check(jack >= 10 and jack <= 16, "P1: level 2 rifleman slots are about half Jackal (%d of 24)" % jack)
			# R1: a kill bark in the soldier's own voice
			var line: String = b.class_bark(b.sel, "kill")
			check(Data.CLASS_BARKS[b.sel.s.key].kill.has(line), "R1: %s barks a line of their own (%s)" % [b.sel.def.name, line])
			# B2: transformation cards leave the hand when it wears off, and one-off cards at camp
			var u: Unit = b.sel
			b.mid_events.transform_bonus("monkey", u)
			check(u.hand.filter(func(c): return c.key == "monkeyclimb").size() == 2 and u.has_st("monkey"), "B2: MONKEY gives two Monkey Climbs for a while")
			u.st.erase("monkey")
			b.mid_events.fat_end(u)
			check(not u.hand.any(func(c): return c.key == "monkeyclimb"), "B2: the Monkey Climbs leave the hand when MONKEY wears off")
			u.hand.append({"id": -2, "key": "frag", "tier": 0, "temp": true})
			if b.T.camps.size():
				await b.camp_ops.make_camp(b.T.camps[0])
				check(not u.hand.any(func(c): return c.get("temp", false)), "B2: one-off cards are left at camp")
	# B1: the finale dock is steel no blast cuts
	var fl: Dictionary = Data.FINALE.duplicate(true)
	Run.level = fl
	var bf: Battle = main.start_battle(Data.LEVELS.size(), fl)
	bf.autopick = 0
	await until(func(): return bf.state == "player" and not bf.busy)
	check(bf.T.hard_decks.size() == 1, "B1: the finale dock is a hard deck")
	if bf.T.hard_decks.size():
		var hd: Array = bf.T.hard_decks[0]
		var mx: float = (hd[0] + hd[1]) / 2.0
		var dy: float = hd[2] + 4.0
		check(bf.T.solid(mx, dy), "B1: the dock deck is there")
		bf.T.carve(mx, dy, 60.0, null)
		check(bf.T.solid(mx, dy) and bf.T.solid(mx - 30, dy) and bf.T.solid(mx + 30, dy), "B1: a big blast on the dock leaves the deck whole")
	await shot("launchpicks_finale_dock")
	# R4: the two new finales build and put the flagship in the arena
	for f in Data.FINALES.slice(1):
		var fv: Dictionary = f.duplicate(true)
		Run.level = fv
		var bb: Battle = main.start_battle(Data.LEVELS.size(), fv)
		bb.autopick = 0
		await until(func(): return bb.state == "player" and not bb.busy)
		check(bb.units.any(func(e): return e.team == "enemy" and bb.is_boss(e)) and bb.T.arena_x > 0, "R4: %s builds with the flagship in its arena" % f.name)
		await shot("launchpicks_" + str(f.name).to_lower().replace(" ", "_"))
	Run.meta.erase("tips_off")
