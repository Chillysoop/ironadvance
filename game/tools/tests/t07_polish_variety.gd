extends "res://tools/tests/t06_biomes_vfx_events.gd"
## Test scenarios, part 7: newplayer6, tcalls, xcalls, survey, clarity, runsave, settings_menu, bp3_test, audit_test, tour, variety_test, boarkits_test, orders_test, vpicks3, vpicks2, vpicks, rares_test, fork_test, seeds_test. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


func newplayer6() -> void:
	## New-player playtest 6 (the new campaign content): the Second Tour, Varga's last stand and the pincer.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	# a veteran replaces their fresh starter twin instead of joining a second MOSS
	var vet: Dictionary = Run.roster[0]
	vet["rank"] = 2
	Run.second_tour(vet)
	var mosses: Array = Run.roster.filter(func(s): return s.def.name == vet.def.name)
	check(mosses.size() == 1 and mosses[0].get("tour_vet", false) and Run.soldiers.has(mosses[0]), "one %s on the Second Tour, the veteran, in the squad (%d)" % [vet.def.name, mosses.size()])
	check(Run.roster.size() == 4 and Run.soldiers.size() == 4, "the company is still four (%d %d)" % [Run.roster.size(), Run.soldiers.size()])
	main.show_hq(false)
	await frames_wait(10)
	await shot("np6_hq_tour2")
	# Varga keeps his rank and looks like his radio face; picking him says whose slot he takes
	var g: Dictionary = Run.make_guest("varga")
	check(int(g.look.hat) == 4 and int(g.look.shirt) == 1, "Varga wears a navy cap and a tan coat (%s)" % [g.look])
	g.erase("guest")
	g["spec"] = "colonel"
	Run.roster.append(g)
	check(Run.rank_name(g) == "COL", "a Jackal Colonel is a COL, not a PVT (%s)" % Run.rank_name(g))
	main.show_war_room()
	await frames_wait(5)
	var wr = main.screen
	wr.company_open = true
	wr.build()
	await frames_wait(5)
	var vi := Run.company().find(g)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = wr.card_rect(vi).get_center()
	wr._gui_input(ev)
	await frames_wait(5)
	check(not Run.soldiers.has(g) and wr.msg.contains("FULL"), "T4: Varga is his own slot, so a full squad says so instead of benching Rook (%s)" % wr.msg)
	Run.soldiers.erase(Run.soldiers.filter(func(x): return x.key != "rook")[0])
	wr._gui_input(ev)
	await frames_wait(5)
	check(Run.soldiers.has(g) and Run.soldiers.any(func(x): return x.key == "rook" and x != g), "and with a free slot he goes in next to Rook")
	await shot("np6_company_swap")
	wr.company_open = false
	# the last stand: its own brief, the map says it's a story op, and the payoff is spoken
	Run.camp.act = 3
	Run.camp.held.append(Run.sec_key("p3"))
	Run.roster.erase(g)
	Run.soldiers.erase(g)
	Run.fill_squad()
	main.show_war_room()
	await frames_wait(5)
	main.screen.sel = "v1"
	await frames_wait(10)
	await shot("np6_side_stand")
	Run.start_op(Run.sector("v1"))
	main.show_brief()
	await frames_wait(10)
	await shot("np6_brief_stand")
	var talk: Array = Run.radio_after({"won": true, "varga_alive": true, "op": {}})
	check(talk.size() and talk[0].text.contains("my men"), "the radio after the stand is Varga, not a stock line (%s)" % (talk[0].text if talk.size() else "-"))
	talk = Run.radio_after({"won": true, "varga_alive": false, "op": {}})
	check(talk.size() and talk[0].text.contains("Varga's gone"), "and Command says so if he fell")
	# the same promotion or order for a whole squad is one line of news
	var nw := Run.merge_news(["MOSS is now a Corporal.", "HEX is now a Corporal.", "VEE is now a Sergeant."], " is now a ", "%s are now %ss.")
	check(nw == ["MOSS and HEX are now Corporals.", "VEE is now a Sergeant."], "promotions fold together (%s)" % [nw])
	nw = Run.merge_news(["A has a personal order: Kill 10 Vharr.", "B has a personal order: Kill 10 Vharr.", "C finished a personal order."], " has a personal order: ", "%s have a personal order: %s.")
	check(nw == ["A and B have a personal order: Kill 10 Vharr.", "C finished a personal order."], "orders fold together (%s)" % [nw])
	# a squad promoted at once doesn't all get the same personal order
	Run.camp.act = 2
	for s in Run.company():
		s.erase("order")
	var ids := {}
	for s in Run.company():
		ids[Run.assign_order(s)] = true
	check(ids.size() >= 3, "four orders handed out together are mostly different (%s)" % [ids.keys()])
	# a bonus op on the ice is never a truck column
	Run.camp.act = 1
	Run.camp.held = [Run.sec_key("k1")]
	var kinds := {}
	for i in 60:
		Run.camp.bonus = {}
		Run.roll_bonus()
		if not Run.camp.bonus.is_empty():
			kinds[Run.camp.bonus.kind] = true
	check(kinds.size() >= 2 and not kinds.has("column"), "bonus ops on the ice skip the truck column (%s)" % [kinds.keys()])
	# the pincer: the map and the radio say how it works, and squad B lands clear of the HUD
	Run.camp.act = 4
	while Run.company().size() < Data.PINCER_COMPANY:
		Run.enlist(Run.recruit_offers(1)[0])
	main.show_war_room()
	await frames_wait(5)
	main.screen.sel = "boss"
	await frames_wait(10)
	await shot("np6_side_pincer")
	Run.start_op(Run.sector("boss"))
	check(Run.radio_before().any(func(l): return l.text.contains("Squad B")), "the radio explains the two squads")
	main.show_brief()
	await frames_wait(10)
	await shot("np6_brief_pincer")
	var b: Battle = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	b.camp_ops.switch_wing()
	await frames_wait(20)
	var wb: Array = b.squad().filter(func(u): return b.wing(u) == "b")
	check(wb.size() == 4 and wb.all(func(u): return u.x - b.cam_x < 826), "squad B stands left of the button column (%s)" % [wb.map(func(u): return int(u.x - b.cam_x))])
	await shot("np6_pincer_b")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func tcalls() -> void:
	## Playtest 6 design calls T1-T8.
	var keep := Run.meta.duplicate(true)
	Run.delete_campaign(9)
	Run.new_campaign(9)
	# T7: the weather fits the ground
	var seen := {}
	Run.mission = 3
	for bio in ["lake", "volcano", "jungle"]:
		Run.level = {"biome": bio}
		seen[bio] = {}
		for i in 80:
			Run.roll_intel()
			seen[bio][Run.intel] = true
	check(not seen.lake.has("monsoon") and not seen.volcano.has("monsoon") and seen.lake.has("blizzard"), "T7: no monsoon on ice or lava, a blizzard on ice (%s)" % [seen.lake.keys()])
	check(not seen.jungle.has("blizzard") and seen.jungle.has("monsoon"), "and no blizzard in the jungle (%s)" % [seen.jungle.keys()])
	Run.level = {}
	Run.mission = 0
	# T8 + T1: a Second Tour lands on the oil coast, and Hale welcomes the veteran back
	var vet: Dictionary = Run.roster[0]
	Run.second_tour(vet)
	check(Run.act(0).name == "OIL COAST" and Run.act(0).sectors.filter(func(sc): return Run.sector_open(sc)).size() >= 2, "T8: the tour opens on the oil coast, through two sectors")
	var op := Run.make_op(Run.sector("o1"))
	check(not op.walker and op.event == "", "the coast's first op is plain, like Mudflat Landing")
	var hi: Array = Run.landfall_radio()
	check(hi.size() == 4 and hi[0].text.contains("Welcome back") and hi[0].text.contains(vet.def.name.capitalize()) and hi[1].text.contains("TANKER BEACH"), "T1: Hale greets %s and names the new front (%s)" % [vet.def.name, hi[0].text if hi.size() else "-"])
	check(hi[3].get("s", {}) == Run.roster.filter(func(x): return x.get("tour_vet", false))[0], "and the veteran answers")
	main.show_hq(false)
	await frames_wait(5)
	main.call_in(hi)
	await frames_wait(30)
	await shot("tc_tour_welcome")
	main.show_war_room()
	await frames_wait(20)
	await shot("tc_oilcoast_map")
	# T4: Varga is his own slot
	var g: Dictionary = Run.make_guest("varga")
	g.erase("guest")
	g["spec"] = "colonel"
	Run.roster.append(g)
	Run.soldiers.erase(Run.soldiers.filter(func(x): return x.key != "rook")[0])
	Run.toggle_squad(g)
	check(Run.soldiers.has(g) and Run.soldiers.any(func(x): return x.key == "rook" and x != g), "T4: Varga deploys next to Rook")
	Run.toggle_squad(g)
	Run.roster.erase(g)
	Run.fill_squad()
	# T5 + T6: the last stand's brief shows him, and he starts pinned down deep in the fort
	Run.camp.act = 3
	Run.camp.held = [Run.sec_key("x3")]
	Run.start_op(Run.sector("v1"))
	main.show_brief()
	await frames_wait(10)
	check(main.screen.guest.get("def", {}).get("name", "") == "VARGA", "T5: the stand's brief line-up has Varga in it")
	await shot("tc_brief_stand")
	var b: Battle = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	var vu: Array = b.squad().filter(func(u): return u.s.get("guest", "") == "varga")
	check(vu.size() == 1 and vu[0].trapped and vu[0].x > b.cam_x + b.W, "T6: Varga starts pinned down past the first screen (x %d cam %d trapped %s n %d)" % [int(vu[0].x) if vu.size() else -1, int(b.cam_x), vu[0].trapped if vu.size() else false, vu.size()])
	check(not b.can_act(vu[0]) and b.sel != vu[0], "and can't act or be picked while he's pinned")
	await frames_wait(10)
	await shot("tc_stand_pinned")
	var mate: Unit = b.squad_alive().filter(func(u): return u != vu[0])[0]
	mate.x = vu[0].x - 100
	mate.y = vu[0].y
	b.camp_ops.free_varga()
	check(not vu[0].trapped, "a squadmate who reaches him breaks him out")
	b.state = "over"
	await frames_wait(5)
	# T2 + T3 + T5: squad B is yours to pick, the brief shows both squads, the joined bar is compact
	Run.camp.act = 4
	Run.camp.held = []
	while Run.company().size() < Data.PINCER_COMPANY + 1:
		Run.enlist(Run.recruit_offers(1)[0])
	check(Run.pincer_ahead(), "the pincer picks show in the last act")
	var bench: Array = Run.company().filter(func(x): return not Run.soldiers.has(x))
	var worst: Dictionary = bench[0]
	for x in bench:
		if int(x.lvl) < int(worst.lvl):
			worst = x
	for x in bench:
		x.erase("wing")
	worst.lvl = 1
	for x in bench:
		if x != worst:
			x.lvl = 4
	check(not Run.pick_wing_b().has(Run.roster.find(worst)), "unmarked, the best four go")
	main.show_war_room()
	await frames_wait(5)
	var wr = main.screen
	wr.company_open = true
	wr.build()
	await frames_wait(5)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = wr.wing_rect(Run.company().find(worst)).get_center()
	wr._gui_input(ev)
	await frames_wait(5)
	check(worst.get("wing", "") == "b" and Run.pick_wing_b().has(Run.roster.find(worst)), "T2: ticking B sends %s with squad B" % worst.def.name)
	await shot("tc_company_wing")
	wr.company_open = false
	Run.start_op(Run.sector("boss"))
	check(Run.wing_b().has(worst), "the pincer op takes the picked squad B")
	main.show_brief()
	await frames_wait(10)
	await shot("tc_brief_pincer")
	b = main.start_battle(0, Run.current_mission())
	b.autopick = 0
	await until(func(): return b.state == "player" and not b.busy)
	b.pincer.on = false  # the two halves have met
	b.ui_dirty = true
	await frames_wait(20)
	var tg: Array = b.hud.tags.filter(func(t): return t.visible)
	check(tg.size() == 8 and tg.all(func(t): return t.size.y < 20 and t.position.y >= 430), "T3: the joined squad's eight tags fit the usual corner (%s)" % [tg.map(func(t): return int(t.position.y))])
	await shot("tc_pincer_joined")
	main.show_title()
	await frames_wait(5)
	Run.delete_campaign(9)
	Run.meta = keep
	Run.save_meta()

func xcalls() -> void:
	## Expert playtest calls X1-X10.
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	# X8: a quick-run level is six screens with one camp
	check(Run.level.segments.size() == 6 and Run.level.segments.count("camp") == 1, "X8: six segments, one camp %s" % [Run.level.segments])
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	b.autopick = 0
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var s: Unit = b.squad_alive()[0]
	ground_unit(b, s, b.cam_x + 200)
	await until(func(): return b.settled(), 300)
	# X1: the readout's numbers
	var g := b.mk_enemy("grunt", s.x + 160, b.T.stand_y(s.x + 160, 0)); g.active = true
	b.units.append(g)
	s.adr = 0
	var c: Dictionary = Data.CARDS.rifle
	var hh := {"u": g, "d": 160.0, "dx": 1.0, "head": false}
	var tr := {"ping_d": []}
	var e: Array = b.aim_est(s, c, hh, tr)
	var base := int(s.g("aim_dmg"))
	check(e[0] == c.dmg[0] + base and e[1] == c.dmg[1] + base and e[2] == 1, "X1: a rifle body shot reads %d-%d (%s)" % [c.dmg[0] + base, c.dmg[1] + base, e])
	hh.head = true
	var eh: Array = b.aim_est(s, c, hh, tr)
	check(eh[0] > e[0], "X1: a head shot reads higher (%s)" % [eh])
	hh.head = false
	g.shield = true
	var es: Array = b.aim_est(s, c, hh, tr)
	check(es[1] < e[1], "X1: a shield from the front reads lower (%s)" % [es])
	g.shield = false
	var sg: Dictionary = Data.CARDS.shotgun
	check(b.aim_est(s, sg, hh, tr)[2] == sg.pellets, "X1: a shotgun reads per pellet times the pellets")
	g.hp = 3
	b.sel = s
	var ri := force_card(s, "rifle")
	b.card_idx = ri
	b.mouse = Vector2(g.x, g.y - g.h / 2.0)
	b.ui_dirty = true
	await frames_wait(10)
	await shot("xc_kill_readout")
	b.card_idx = -1
	# X4: a held steady shot ends the walk
	g.hp = 40; g.max_hp = 40
	s.energy = 5
	s.move_left = 100
	b.aim_hold = true
	ri = force_card(s, "rifle")
	b.card_idx = ri
	b.commit_aim(Vector2(g.x, g.y - g.h / 2.0))
	b.aim_hold = false
	await until(func(): return not b.busy and b.settled(), 400)
	check(s.move_left == 0, "X4: steadying the shot spent the walk (move %d)" % s.move_left)
	# X3: a level-up on the player's turn waits for END TURN
	b.lvl_queue.clear()
	var lv0: int = s.s.lvl
	b.give_xp(s, Run.xp_for_next(s.s) - s.s.xp + 1)
	await b.resolve(func(): await b.wait(2))
	await until(func(): return not b.busy, 300)
	check(b.lvl_queue.size() >= 1 and s.s.lvl > lv0, "X3: the level-up is queued after the action (%d waiting)" % b.lvl_queue.size())
	check(b.pending_rewards(s) >= 1, "X3: the soldier's tag counts it")
	b.supply_drop("Supply drop", null)
	check(b.drop_queue.size() == 1, "X3: a supply drop on the player's turn waits too")
	main.hud.refresh()
	await frames_wait(5)
	await shot("xc_rewards_waiting")
	b.end_turn(true)
	await until(func(): return b.state == "enemy" or b.state == "player" and b.pending_rewards() == 0, 600)
	check(b.pending_rewards() == 0, "X3: END TURN hands them out before the enemy moves")
	await until(func(): return b.state == "player" and not b.busy, 1200)
	# X2 + X7: own blast downs a soldier: the cause is named, the damage split counts it, the line waits a round
	var v: Unit = b.squad_alive()[-1]
	v.s.tags = 2
	b.act_card = "Frag Grenade"
	b.act_unit = v
	b.rounds_since_scroll = b.stall_limit()
	b.damage(v, v.hp + 5, v, {"blast": true})
	b.act_card = ""
	b.act_unit = null
	check(v.dead and str(b.stats.get("last_down", "")).contains("OWN BLAST") and str(b.stats.last_down).contains("FRAG"), "X2: the down names the cause (%s)" % b.stats.get("last_down", ""))
	check(int(b.stats.get("hurt_own", 0)) > 0, "X2: own fire counts in the damage split")
	check(b.regroup, "X7: the line regroups")
	var a0: int = b.alert
	var r0: int = b.rounds_since_scroll
	b.end_turn(true)
	await until(func(): return b.state == "player" and not b.busy, 1200)
	check(b.rounds_since_scroll == r0 and not b.regroup, "X7: the stall clock held for one round (%d -> %d)" % [r0, b.rounds_since_scroll])
	# X5: fast-forward only in the enemy phase
	check(not b.fast_forward(), "X5: no fast-forward on the player's turn")
	# X6: two log lines, fading; synergies quiet on level 1
	for i in 4:
		b.log_msg("line %d" % i)
	await frames_wait(5)
	await shot("xc_log_two")
	# X10: no walking hint after the first mission
	Run.mission = 1
	check(main.hud.hint_text() == "" or b.card_idx >= 0, "X10: a seasoned player gets no walking hint (%s)" % main.hud.hint_text())
	Run.mission = 0
	var keep_hist: Array = Run.history; var keep_wins = Run.meta.get("wins", 0)
	Run.history = []; Run.meta["wins"] = 0  # earlier scenarios in the same save may have won runs
	check(main.hud.hint_text() != "", "X10: a first-mission player still gets it")
	Run.history = keep_hist; Run.meta["wins"] = keep_wins
	Run.meta.erase("ff")

func survey() -> void:
	var only: Array = Array(biome_arg.split(",")) if biome_arg != "" else Data.BIOMES.keys()
	for id in only:
		var bm: Dictionary = Data.BIOMES[id]
		var segs: Array = bm.segments.slice(0, 3)
		var b: Battle = await m_battle(id, segs)
		for i in 3:
			cam_on(b, 300 + i * 900)
			await frames_wait(20)
			await shot("survey_%s_%d" % [id, i])

func clarity() -> void:
	## 2026-11-01 playability round: open water behind the hand gets a DROWN strip on top of the
	## cards, terrain carries an ink outline, and the backdrop is dimmed behind the playfield.
	var b: Battle = await m_battle("desert", ["trenches"])
	m_clear(b)
	var rail = b.hud.water_rail
	cam_on(b, 600)
	await frames_wait(5)
	check(rail.runs(b).is_empty(), "solid ground all the way across: no DROWN strip")
	# dig a pit straight down to the water in front of the squad
	var px := b.cam_x + 480.0
	b.T.fill_r(px - 30, 0, 60, Battle.WATER_Y + 8, 0)
	b.T.flush()
	await frames_wait(5)
	var r: Array = rail.runs(b)
	check(r.size() == 1 and absf(r[0][0] - 450.0) <= 8 and absf(r[0][1] - 510.0) <= 8, "a pit down to the water is marked where it is on screen %s" % [r])
	await shot("clarity_drown_pit")
	# a lid over the pit (a plank) hides it again: nothing falls in from above
	b.T.fill_r(px - 30, 300, 60, 8, 3)
	b.T.flush()
	await frames_wait(5)
	check(rail.runs(b).is_empty(), "a plank over the pit: no strip")
	b.T.fill_r(px - 30, 300, 60, 8, 0)
	b.T.flush()
	# arming a card: the hand ghosts out, the strip stays
	b.select_card(0)
	await frames_wait(10)
	check(b.hud.targeting and rail.runs(b).size() == 1, "the strip stays while a card is armed")
	await shot("clarity_drown_armed")
	b.cancel_card()
	check(b.get_node("Backdrop").material != null, "the backdrop is dimmed behind the playfield")
	check(b.get_node("Backdrop").water_line != null, "the water is drawn at full color on its own layer")
	# the volcano: the strip reads LAVA
	b = await m_battle("volcano", ["trenches"])
	m_clear(b)
	cam_on(b, 600)
	px = b.cam_x + 480.0
	b.T.fill_r(px - 30, 0, 60, Battle.WATER_Y + 8, 0)
	b.T.flush()
	await frames_wait(5)
	check(b.hud.water_rail.runs(b).size() >= 1, "an open lava pit is marked too")
	await shot("clarity_lava_pit")


func runsave() -> void:
	## R4: a quick run saves at HQ, the title offers CONTINUE RUN, and loading it gives back the
	## same squad, scrip and level; a finished run leaves nothing to continue.
	Run.clear_run()
	main.show_title()
	await frames_wait(10)
	check(main.screen.cont.is_empty(), "no saved run: the title has no CONTINUE RUN")
	start_run_hq()
	await frames_wait(10)
	check(FileAccess.file_exists(Run.RUN_PATH), "HQ saves the new run")
	Run.scrip = 777
	Run.history.append({"won": true, "score": 5})
	Run.soldiers[0].xp = 33
	var names: Array = Run.soldiers.map(func(x): return x.def.name)
	main.show_hq(true)
	await frames_wait(10)
	var head := Run.run_head()
	check(int(head.get("level", -1)) == 1, "the save says level 2 is next (got %s)" % head.get("level"))
	Run.new_run()
	Run.scrip = 1
	main.show_title()
	await frames_wait(20)
	check(main.screen.cont.size() == 3 and "LEVEL 2" in str(main.screen.cont[2]), "title offers CONTINUE RUN at level 2: %s" % [main.screen.cont])
	await shot("runsave_title")
	main.continue_run()
	await frames_wait(10)
	check(Run.scrip == 777, "scrip comes back (%d)" % Run.scrip)
	check(Run.history.size() == 1 and Run.mission == 1, "history and next level come back")
	check(Run.soldiers.map(func(x): return x.def.name) == names, "same squad comes back")
	check(int(Run.soldiers[0].xp) == 33, "soldier XP comes back")
	check(not Run.campaign(), "continuing is a quick run, not a campaign")
	Run.clear_run()
	main.show_title()
	await frames_wait(10)
	check(main.screen.cont.is_empty(), "a finished run leaves nothing to continue")
	# a save made from the game menu on the run orders or the briefing comes back to that screen,
	# instead of HQ (which lost the order offer, and rolled a new dial after the level was burned)
	main.show_title()
	await frames_wait(5)
	main.start_run()
	await frames_wait(10)
	var offer: Array = Run.run_order_offer.duplicate()
	var pm = main.open_menu()
	await frames_wait(5)
	check(pm != null and str(Run.run_head().get("resume", "")) == "orders", "the game menu on the run orders saves with resume=orders")
	pm.queue_free(); get_tree().paused = false
	main.show_title()
	await frames_wait(5)
	main.continue_run()
	await frames_wait(10)
	check(main.screen.get("mode") == "orders" and Run.run_order_offer == offer, "CONTINUE RUN goes back to the same run orders")
	Run.take_run_order(offer[0])
	main.dial_gate()
	await frames_wait(5)
	var pick: String = Run.dial[0]
	Run.pick_biome(pick)
	Run.level["fork"] = []
	var segs: Array = Run.level.segments.duplicate()
	main.show_brief()
	await frames_wait(10)
	var burned: Array = Run.burned.duplicate()
	pm = main.open_menu()
	await frames_wait(5)
	check(pm != null and str(Run.run_head().get("resume", "")) == "brief", "the game menu on the briefing saves with resume=brief")
	pm.queue_free(); get_tree().paused = false
	main.show_title()
	await frames_wait(5)
	main.continue_run()
	await frames_wait(10)
	check(main.screen.get("mode") == "brief" and Run.level.get("biome", "") == pick and Run.level.segments == segs and Run.burned == burned, "CONTINUE RUN goes back to the same briefing (%s)" % pick)
	Run.clear_run()


func settings_menu() -> void:
	## R5: the settings panel from the title and the pause menu; every change applies and saves.
	var SP = preload("res://scripts/settings.gd")
	var keep: Dictionary = Run.meta.duplicate(true)
	main.show_title()
	await frames_wait(10)
	check(main.screen.corner2[0] == "SETTINGS", "the title's corner button opens SETTINGS")
	var p: Control = main.open_settings()
	await frames_wait(10)
	await shot("settings_title")
	SP.set_value("master", 5)
	check(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")), linear_to_db(0.5)), "master volume drives the Master bus")
	SP.set_value("sfx", 0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "effects at 0 mutes the SFX bus")
	check(Sfx.players[0].bus == "SFX", "sound effects play on the SFX bus")
	check(AudioServer.get_bus_index("Music") >= 0, "a Music bus exists")
	SP.set_value("shake", 50)
	check(is_equal_approx(SP.shake_mul(), 0.5), "LOW shake halves the camera shake")
	var blood: bool = Run.meta.get("blood", true)
	SP.set_value("blood", not blood)
	check(Run.meta.get("blood", true) == (not blood), "blood toggle still sets meta.blood")
	SP.set_value("tips", false)
	check(Run.meta.get("tips_off", false), "tips OFF sets tips_off")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(Run.META_PATH))
	check(saved is Dictionary and int(saved.get("settings", {}).get("master", -1)) == 5, "settings are saved to meta.json")
	p.close()
	await frames_wait(5)
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	main.hud.toggle_pause()
	await frames_wait(10)
	var pm = main.hud.get_children().filter(func(c): return c is Control and c.has_method("settings"))
	check(pm.size() == 1, "the pause menu is open")
	if pm.size():
		pm[0].settings()
		await frames_wait(10)
		await shot("settings_pause")
		pm[0].resume()
	Run.meta = keep
	Run.save_meta()
	SP.apply()


func bp3_test() -> void:
	## Balance pass 3 (F2-F5, F7): Delta bedrock, naming what sank a soldier, nearer Delta
	## prisoners, slower level 3 lava, and the crumble pausing after it drowns someone.
	Run.new_run()
	Run.leave_campaign()
	# F2: the Delta landing zone sits on bedrock that blasts only dent
	var lvl := Run.make_level("delta", 0)
	for k in 30:
		# a docks or gully stretch right after the start puts water over the landing zone, and the
		# dry-ground checks below need land there: roll again
		if not lvl.segments.slice(1, 2).any(func(sg): return sg in ["docks", "gully"]):
			break
		lvl = Run.make_level("delta", 0)
	lvl["event"] = ""
	lvl["encounter"] = ""
	lvl.erase("remix")
	lvl.erase("rare")
	lvl.erase("road")
	Run.level = lvl
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	check(b.T.firm_x1 == 1200.0, "F2: the Delta marks its landing zone as bedrock (%d)" % b.T.firm_x1)
	var top_at := func(T: Terrain, x: float) -> float:
		var yy := 4.0
		while yy < Data.WATER_Y and not T.solid(x, yy):
			yy += 4.0
		return yy
	var tx := 0.0
	for x in range(300, 1150, 8):
		if top_at.call(b.T, x) < Data.WATER_Y - 50 and not b.T.pits.any(func(p): return x > p[0] - 30 and x < p[1] + 30):
			tx = x
			break
	check(tx > 0, "found dry ground in the landing zone (%d)" % tx)
	var g0: float = top_at.call(b.T, tx)
	for k in 4:
		b.T.carve(tx, top_at.call(b.T, tx), 30, null)
	b.T.flush()
	var g1: float = top_at.call(b.T, tx)
	check(g1 < Data.WATER_Y - 4, "four big blasts in one crater still leave ground over the river (%d -> %d, water %d)" % [g0, g1, Data.WATER_Y])
	# the same four blasts past the landing zone dig further
	var fx := 0.0
	for x in range(1500, 2600, 8):
		if absf(top_at.call(b.T, x) - g0) < 12 and not b.T.pits.any(func(p): return x > p[0] - 30 and x < p[1] + 30):
			fx = x
			break
	if fx > 0:
		var f0: float = top_at.call(b.T, fx)
		for k in 4:
			b.T.carve(fx, top_at.call(b.T, fx), 30, null)
		var f1: float = top_at.call(b.T, fx)
		check(f1 - f0 > g1 - g0 + 20, "beyond it the same blasts dig much deeper (%d vs %d px)" % [f1 - f0, g1 - g0])
	var lv2 := Run.make_level("desert", 0)
	check(not lv2.rules.has("firm_lz"), "a dry biome has no bedrock landing zone")
	# F3: an enemy shot that cuts the ground away gets named when the soldier drowns
	var sq: Array = b.squad()
	var u: Unit = sq[0]
	var e := j2_enemy(b, "grunt", tx + 300)
	ground_unit(b, u, tx, 0)
	u.last_hit_by = null
	b.undercut(u.x, u.y + 4, 20, e)
	check(b.undercut_by(u) == e, "F3: the soldier remembers who shot the ground out")
	b.undercut(u.x, u.y + 4, 20, sq[1])
	check(b.undercut_by(u) == e, "the squad's own shots don't count as an enemy cutting the ground")
	b.T.fill_r(u.x - 24, u.y - 60, 48, Data.WATER_Y - u.y + 70, 0)
	b.T.flush()
	u.air = true
	cam_on(b, tx)
	await until(func(): return u.sunk, 600)
	await frames_wait(4)
	await shot("bp3_undercut")
	check(u.sunk and b.log_lines.any(func(m): return "shot the ground out from under" in m and String(Data.ETYPES.grunt.name).to_lower() in m), "the log names the enemy (%s)" % str(b.log_lines))
	# F4: the Delta rescue holds its prisoners nearer the landing zone
	var spots := {}
	for biome in ["delta", "desert"]:
		var rl := Run.make_level(biome, 0)
		rl["job"] = "rescue"
		rl["event"] = ""
		rl["encounter"] = ""
		Run.level = rl
		var rb: Battle = main.start_battle(0, rl)
		await until(func(): return rb.state == "player" and not rb.busy)
		var ps: Array = rb.units.filter(func(p): return p.fl.get("job", false) and p.kind == "pow")
		spots[biome] = ps.map(func(p): return p.x / rb.world_w)
	print("[bp3] prisoners ", spots)
	check(spots.delta.size() == 3 and spots.desert.size() == 3, "both rescues hold three prisoners")
	if spots.delta.size() == 3 and spots.desert.size() == 3:
		check(spots.delta.max() < 0.82 and spots.desert.max() > 0.84, "F4: the last Delta prisoner is held nearer (delta %.2f, desert %.2f of the way)" % [spots.delta.max(), spots.desert.max()])
	# F5: the lava rises in shorter steps on level 3
	b = await e_battle("collapse")
	b.rules = b.rules.duplicate()
	b.rules["lava"] = 10.0
	var keep_idx: int = b.mission_idx
	b.mission_idx = 1
	var s2: float = b.biome_rules.lava_step()
	b.mission_idx = 2
	var s3: float = b.biome_rules.lava_step()
	b.mission_idx = keep_idx
	check(is_equal_approx(s2, 5.0) and is_equal_approx(s3, 8.0), "F5: lava steps are 5 on level 2 and 8 (not 10) on level 3 (%.1f, %.1f)" % [s2, s3])
	# F7: the crumble holds for a round after it drowns a soldier
	b = await e_battle("collapse")
	sq = b.squad()
	var x0: float = b.crumble.x0
	for i in sq.size():
		ground_unit(b, sq[i], x0 + 300 + i * 30, 0)
	cam_on(b, x0 + 200)
	await b.mid_events.crumble_round()
	check(b.crumble.on, "F7 setup: the ground starts giving way")
	var cx: float = b.crumble.x
	var v: Unit = sq[0]
	ground_unit(b, v, cx + 40, 0)
	await b.mid_events.crumble_round()
	await until(func(): return v.sunk or v.dead, 600)
	print("[bp3] v at %d,%d dead %s sunk %s air %s cx %d crumble %s" % [v.x, v.y, v.dead, v.sunk, v.air, cx, str(b.crumble)])
	check(v.sunk and int(b.crumble.get("hold", 0)) == 1, "a soldier caught in the bite drowns and the ground holds next round (sunk %s, hold %s)" % [v.sunk, b.crumble.get("hold", 0)])
	var cx2: float = b.crumble.x
	await b.mid_events.crumble_round()
	check(b.crumble.x == cx2 and int(b.crumble.get("hold", 0)) == 0, "the next round nothing falls")
	await b.mid_events.crumble_round()
	check(b.crumble.x == cx2 + Data.CRUMBLE_STEP, "then it carries on")
	await shot("bp3_crumble")


func audit_test() -> void:
	## System audit picks S1-S8: fewer currencies, one place for a card's upgrades, clearer sheets.
	var keep: Dictionary = Run.meta.duplicate(true)
	# S1: Bio-parts are folded into Salvage, and old saves convert theirs
	var old := {"salvage": 2, "bio": 4}
	Run.fold_bio(old)
	check(int(old.salvage) == 2 + 4 * Data.BIO_VALUE and not old.has("bio"), "S1: saved Bio-parts turn into %d Salvage each (%s)" % [Data.BIO_VALUE, str(old)])
	check(not Run.meta.has("bio") and not Run.CAMP_KEYS.has("bio"), "S1: no Bio-parts left in the save")
	Run.new_run()
	Run.meta.hq = {"doc": 1}
	Run.meta.salvage = Data.SURGERY_SALVAGE - 1
	check(Run.surgery_block("cybereye", "moss") == "NEED %d SALVAGE" % Data.SURGERY_SALVAGE, "S1: a surgery costs Salvage only (%s)" % Run.surgery_block("cybereye", "moss"))
	Run.meta.salvage = Data.SURGERY_SALVAGE
	check(Run.operate("cybereye", "moss") and int(Run.meta.salvage) == 0, "S1: and installs for exactly that")
	# S2: one REROLL pool for level-ups and the gunsmith
	Run.new_run()
	check(Run.rerolls == 2 and not ("reroll_tokens" in Run), "S2: a run starts with 2 REROLL tokens in one pool")
	Run.set_state({"lvl_rerolls": 1, "reroll_tokens": 2})
	check(Run.rerolls == 3, "S2: an old save's two pools add up (%d)" % Run.rerolls)
	var it := Run.roll_item(3)
	Run.stash.append(it)
	Run.scrip = 500
	main.show_shop()
	await frames_wait(10)
	main.screen.open_armory()
	await frames_wait(10)
	var arm = main.screen.get_children()[-1]
	arm.select({"where": "stash", "i": Run.stash.size() - 1})
	Run.rerolls = 1
	arm.reroll_sel()
	check(Run.rerolls == 0 and Run.scrip == 500, "S2: the gunsmith spends a REROLL token before scrip")
	await frames_wait(4)
	await shot("audit_armory")
	var price: int = arm.gunsmith_price()
	arm.reroll_sel()
	check(Run.scrip == 500 - price, "then charges scrip when the pool is empty (%d)" % price)
	main.clear()
	# S5: squad gear and standing orders share one SQUAD KIT row under the HQ squad bar
	Run.gear = ["boots"]
	Run.cmd = ["supply"]
	main.show_hq(false)
	await frames_wait(20)
	var kits: Array = main.screen.get_children().filter(func(c): return c is HubUI.KitRow)
	check(kits.size() == 1 and HubUI.KitRow.entries().map(func(e): return e.name) == ["STEEL-TOE BOOTS", "SUPPLY LINES"], "S5: the HQ shows one SQUAD KIT row with the gear and the order")
	if kits.size():
		await hover_at(kits[0].global_position + Vector2(Art.text_width("SQUAD KIT", 8) + 30, 8))
		check(Tip.cur.get("title", "") == "STEEL-TOE BOOTS", "hovering a kit chip says what it does (%s)" % Tip.cur.get("title", ""))
	await shot("audit_kit")
	# S6: hover a stat on the Dossier for its sources
	var moss: Dictionary = Run.soldiers[0]
	Run.equip(moss, Run.new_item("ghillie", 2))
	main.screen.open_dossier(0, "sheet")
	await frames_wait(20)
	var d: Control = main.screen.sub
	var src: String = d.stat_sources(moss, "DODGE")
	check(src.contains("Class Marksman: %d%%" % int(moss.def.dodge)) and src.contains("Ghillie Suit"), "S6: DODGE lists the class and the Ghillie Suit (%s)" % src)
	var zs: Array = Tip.zones.get(d.get_instance_id(), []).filter(func(z): return z.title.begins_with("DODGE"))
	check(zs.size() == 1, "the DODGE row is hoverable")
	if zs.size():
		await hover_at(d.global_position + zs[0].r.get_center())
		check(Tip.cur.get("title", "").begins_with("DODGE") and Tip.cur.text.contains("Ghillie"), "hovering it shows where the dodge comes from (%s)" % Tip.cur.get("text", ""))
		await shot("audit_sources")
	# S7: class, recruit and prestige traits on one line
	var rs: Dictionary = Run.soldiers[1]
	rs["trait"] = Data.RECRUIT_TRAITS[0].id
	rs["prestige"] = 1
	rs["ptrait"] = 0
	var tl: Array = Run.traits_of(rs)
	check(tl.size() == 3 and tl[0].text.begins_with("Class trait") and tl[1].text.begins_with("Recruit trait") and tl[2].text.begins_with("Prestige trait"), "S7: one list holds the class, recruit and prestige traits (%s)" % str(tl.map(func(t): return t.name)))
	d.switch_to(1)
	d.set_tab("sheet")
	await frames_wait(10)
	var tz: Array = Tip.zones.get(d.get_instance_id(), []).filter(func(z): return z.title == tl[1].name)
	check(tz.size() == 1, "the Dossier sheet shows them as one TRAITS line of chips")
	await shot("audit_traits")
	var bars: Array = d.get_children().filter(func(c): return c is HubUI.SquadBar)
	check(bars.size() == 1 and Tip.zones.get(bars[0].get_instance_id(), []).any(func(z): return z.title == "%s TRAITS" % rs.def.name and z.text.contains(tl[2].name)), "the squad bar lists them on hover")
	main.clear()
	# S8: the pause menu's FIELD MANUAL lists what the player has met, and grows
	Run.new_run()
	Run.meta.hq = {}
	var fresh: Array = HudScript.PauseMenu.manual(null)
	check(not fresh.any(func(e): return e[0] in ["LEVEL-UPS", "DOC'S LAB", "SQUAD KIT"]), "S8: a fresh run's manual leaves out what hasn't come up (%d lines)" % fresh.size())
	var b: Battle = await e_battle("collapse")
	await press_key(KEY_ESCAPE)
	var menu = main.hud.get_children().filter(func(c): return c is HudScript.PauseMenu)
	check(menu.size() == 1, "pause menu open")
	if menu.size():
		menu[0].man_page = 0
		menu[0].go("manual")
		await frames_wait(6)
		var es: Array = HudScript.PauseMenu.manual(b)
		check(es.any(func(e): return e[0] == Data.EVENTS.collapse.name) and es.any(func(e): return e[0] == String(Data.BIOMES[b.mission.biome].name)), "the manual explains this level's biome and event")
		await shot("audit_manual")
		Run.soldiers[0].lvl = 3
		Run.gear = ["boots"]
		check(HudScript.PauseMenu.manual(b).size() >= es.size() + 3, "and grows as systems come up")
		menu[0].resume()
	await frames_wait(4)
	main.clear()
	Run.meta = keep
	Run.save_meta()

func tour() -> void:
	## UI pass: a screenshot of every screen, quick run and campaign.
	Run.meta["tips_off"] = false
	main.show_title()
	await frames_wait(30)
	await shot("t01_title")
	var sp = main.open_settings()
	await frames_wait(10)
	await shot("t02_settings")
	sp.queue_free()
	main.show_draft()
	await frames_wait(20)
	await shot("t03_draft")
	Run.new_run()
	Run.scrip = 300
	main.show_hq(false)
	await frames_wait(40)
	await shot("t04_hq")
	var hq: Control = main.screen
	for id in ["qm", "barracks", "workshop", "armory", "doc", "memorial", "upgrades"]:
		hq.go(id)
		await frames_wait(20)
		await shot("t05_hq_" + id)
	hq.go("hq")
	await frames_wait(10)
	Run.clear_run()
	await press_key(KEY_ESCAPE)
	await frames_wait(5)
	await shot("t05_menu_hq")
	check(get_tree().paused and main.menu_layer != null and main.menu_layer.get_child_count() > 0, "Esc at HQ opens the game menu")
	check(Run.run_head().size() > 0, "opening the menu at HQ saves the run")
	var gm = main.menu_layer.get_child(main.menu_layer.get_child_count() - 1)
	check(str(gm.note).begins_with("SAVED"), "the menu says it saved (%s)" % gm.note)
	gm.go("controls")
	await frames_wait(3)
	await shot("t05_menu_controls")
	gm.go("quit")
	await frames_wait(3)
	await shot("t05_menu_quit")
	gm.resume()
	await frames_wait(5)
	check(not get_tree().paused, "RESUME closes the menu")
	hq.go("memorial")
	await frames_wait(5)
	check(main.back_button(main.ui_layer) != null and main.back_button(main.ui_layer).text == "<< BACK TO HQ", "the Memorial leaves through BACK TO HQ")
	var nav = hq.get_node_or_null("Nav")
	check(nav != null and nav.STOPS[-1][1] == "menu", "every HQ room's top strip ends in MENU")
	hq.go("menu")
	await frames_wait(3)
	check(get_tree().paused, "MENU on the strip opens the game menu")
	main.menu_layer.get_child(main.menu_layer.get_child_count() - 1).resume()
	await frames_wait(3)
	hq.go("hq")
	await frames_wait(5)
	hq.open_dossier(0)
	await frames_wait(20)
	await shot("t06_dossier")
	main.dial_gate()
	await frames_wait(20)
	await shot("t07_dial")
	Run.pick_biome(Run.dial[0])
	main.show_brief()
	await frames_wait(20)
	await shot("t08_brief")
	var b: Battle = main.start_battle(Run.mission, Run.current_mission())
	await until(func(): return b.state == "player" and not b.busy)
	await frames_wait(20)
	await shot("t09_battle")
	check(main.hud.get_children().any(func(c): return _has_text(c, "MENU")), "the battle has a MENU button")
	main.hud.toggle_pause()
	await frames_wait(10)
	await shot("t10_pause")
	var pm = main.hud.get_children().filter(func(c): return c is HudScript.PauseMenu)[0]
	pm.go("controls")
	await frames_wait(5)
	await shot("t11_controls")
	pm.go("quit")
	await frames_wait(5)
	await shot("t12_quit")
	pm.resume()
	main.clear()
	main.show_debrief({"won": true, "kills": 5})
	await frames_wait(60)
	await shot("t13_debrief")
	main.screen.open_all()
	await frames_wait(100)
	await shot("t13_debrief_open")
	await press_key(KEY_ESCAPE)
	check(get_tree().paused, "Esc on the debrief opens the game menu")
	var dm = main.menu_layer.get_child(main.menu_layer.get_child_count() - 1)
	dm.quit()
	await frames_wait(5)
	check(not get_tree().paused and main.screen.mode == "title", "SAVE AND QUIT lands on the title")
	check(Run.run_head().size() > 0 and int(Run.run_head().level) == Run.history.size(), "and the run is saved past the level just played (%s)" % [Run.run_head()])
	check(_has_text(main.screen, "QUIT GAME"), "the title has QUIT GAME")
	main.show_shop()
	await frames_wait(20)
	await shot("t14_shop")
	# campaign
	Run.delete_campaign(4)
	Run.new_campaign(4)
	main.show_slots()
	await frames_wait(20)
	await shot("t15_slots")
	main.show_hq(false)
	await frames_wait(40)
	await shot("t16_camp_hq")
	main.show_war_room()
	await frames_wait(30)
	await shot("t17_war_room")
	var wr: Control = main.screen
	wr.company_open = true
	wr.build()
	await frames_wait(10)
	await shot("t17_company")
	wr.company_open = false
	wr.book_open = true
	wr.build()
	await frames_wait(10)
	await shot("t17_book")
	main.show_radio(Run.landfall_radio(), func(): pass)
	await frames_wait(30)
	await shot("t18_radio")
	main.show_act_end(0, Run.soldiers[0], func(): pass)
	await frames_wait(60)
	await shot("t19_act_end")
	var MainS = load("res://scripts/main.gd")
	for md in ["op_won", "op_lost"]:
		main.clear()
		var rs = MainS.Screen.new()
		rs.mode = md
		rs.stats = {"won": md == "op_won", "kills": 7, "score": 1234, "xp": {}, "op": {}}
		rs.buttons = [["BACK TO HQ", func(): pass]]
		main.open(rs)
		await frames_wait(20)
		await shot("t20_" + md)
	Run.leave_campaign()
	Run.new_run()
	for md in ["won", "lost"]:
		main.clear()
		var rs = MainS.Screen.new()
		rs.mode = md
		rs.stats = {"won": md == "won", "kills": 7, "score": 1234, "xp": {}}
		rs.buttons = [["OPEN SUPPLY CRATES", func(): pass]]
		main.open(rs)
		await frames_wait(20)
		await shot("t21_" + md)
		await press_key(KEY_ESCAPE)
		await frames_wait(3)
		await shot("t21_%s_menu" % md)
		main.menu_layer.get_child(main.menu_layer.get_child_count() - 1).resume()
		await frames_wait(3)
	main.clear()
	Run.delete_campaign(4)
	Run.leave_campaign()
	main.show_title()
	await frames_wait(10)

func variety_test() -> void:
	## V1 segment remix and V2 Jackal garrisons (run-variety page).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# same run, same level: the dial and the level you dial in agree
	var a := Run.make_level("desert", 1)
	var a2 := Run.make_level("desert", 1)
	check(a.garrison == a2.garrison and a.remix == a2.remix, "the same run rolls the same garrison and remix for a biome")
	# across runs: many garrisons, many remixes
	var gs := {}
	var rs := {}
	for i in 60:
		Run.seed_val = 1000 + i
		var lv := Run.make_level("fortress", 1)
		gs[lv.garrison] = true
		rs[lv.remix] = true
	check(gs.size() >= 6, "60 runs see %d of %d garrisons" % [gs.size(), Data.GARRISONS.size()])
	check(rs.size() >= 55, "60 runs give %d different remixes" % rs.size())
	check(range(20).all(func(i): Run.seed_val = 2000 + i; return Run.make_level("hive", 2).garrison == "regular"), "the Hive never has a Jackal garrison")
	Run.first_run = true
	check(range(20).all(func(i): Run.seed_val = 3000 + i; return Run.make_level("jungle", 0).garrison == "regular"), "the first-ever level keeps the plain garrison")
	Run.first_run = false
	# V1 on every segment: bones kept (width, pits), details moved
	var changed := 0
	var total := 0
	var bad: Array = []
	var rng := RandomNumberGenerator.new()
	for k in Data.SEGMENTS:
		var src: Dictionary = Data.SEGMENTS[k]
		for sd in 3:
			rng.seed = hash([k, sd])
			var r: Dictionary = Terrain.remix_seg(src, rng)
			if r.w != src.w or str(r.pits) != str(src.pits) or r.structs.size() != src.structs.size():
				bad.append(k)
			if r.sandbags.any(func(x): return x < 0 or x > r.w) or r.spawns.any(func(sp): return sp[1] < 0 or sp[1] > r.w):
				bad.append(k)
			if sd == 0 and k != "start":
				total += 1
				if str(r) != str(src):
					changed += 1
	check(bad.is_empty(), "a remix never changes a segment's width, pits or set pieces, and keeps everything inside it %s" % str(bad))
	check(changed * 2 > total, "%d of %d segments come out different" % [changed, total])
	check(str(Data.SEGMENTS.towers.structs[1].h) == "96", "remixing leaves the original data alone")
	# two remixes of the same level lay different ground
	Run.seed_val = 77
	var l1 := Run.make_level("desert", 1)
	Run.seed_val = 78
	var l2 := Run.make_level("desert", 1)
	l2.segments = l1.segments
	var b1: Battle = main.start_battle(1, l1)
	await until(func(): return b1.state == "player" and not b1.busy)
	var t1: Terrain = b1.T
	var b2: Battle = main.start_battle(1, l2)
	await until(func(): return b2.state == "player" and not b2.busy)
	var t2: Terrain = b2.T
	var diff := 0
	for x in range(0, mini(t1.cols, t2.cols) * Terrain.CELL, 8):
		if t1.ground_at(x) != t2.ground_at(x):
			diff += 1
	check(diff > 10 or str(t1.sandbags) != str(t2.sandbags), "the same segments remix into different ground (%d columns differ)" % diff)
	# V2 in a real battle: a Sniper Nest fills slots with snipers, a regular garrison doesn't
	var counts := {}
	# summed over three seeds: one level can have few slots a garrison may take
	for g in ["regular", "snipers", "shields"]:
		var n := {}
		var b: Battle
		for sd in [4242, 4243, 4244]:
			Run.new_run()
			Run.first_run = false
			Run.seed_val = sd
			var lv := Run.make_level("fortress", 0)
			lv.garrison = g
			Run.level = lv
			b = main.start_battle(0, lv)
			await until(func(): return b.state == "player" and not b.busy)
			for u in b.units:
				if u.team == "enemy":
					n[u.type] = int(n.get(u.type, 0)) + 1
		counts[g] = n
		if g == "snipers":
			await shot("variety_snipers")
			main.show_brief()
			await frames_wait(6)
			await shot("variety_brief")
	check(int(counts.snipers.get("jsniper", 0)) >= int(counts.regular.get("jsniper", 0)) + 2, "a Sniper Nest has more snipers (%s vs %s)" % [counts.snipers.get("jsniper", 0), counts.regular.get("jsniper", 0)])
	check(int(counts.shields.get("shield", 0)) + int(counts.shields.get("wallshield", 0)) > int(counts.regular.get("shield", 0)) + int(counts.regular.get("wallshield", 0)), "a Shield Line has more riot shields (%s vs %s)" % [counts.shields, counts.regular])
	# every biome still starts cleanly with its remix and garrison, and nobody starts in a pit
	var fails: Array = []
	for bid in Data.BIOMES:
		Run.new_run()
		Run.first_run = false
		Run.seed_val = 900 + bid.length()
		var lv := Run.make_level(bid, 2)
		var bb: Battle = main.start_battle(2, lv)
		await until(func(): return bb.state == "player" and not bb.busy, 3000)
		if bb.state != "player":
			fails.append(bid)
	check(fails.is_empty(), "every biome starts with a remix and a garrison %s" % str(fails))
	# the dial card shows the garrison
	main.show_title()
	await frames_wait(5)
	Run.new_run()
	Run.first_run = false
	start_run_hq()
	await frames_wait(40)
	main.screen.dial.emit()
	await frames_wait(10)
	check(Run.dial.all(func(id): return Run.dial_levels[id].has("garrison")), "every dial biome comes with its garrison")
	await shot("variety_dial")


func boarkits_test() -> void:
	## V5: Iron Boar loadouts (run-variety page).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	var ks := {}
	for i in 40:
		Run.seed_val = 500 + i
		ks[Run.make_level("jungle", 0).boar_kit] = true  # level 1: always a Boar (level 2 Jungles can roll the Gravemother)
	var plain: int = Data.BOAR_KITS.keys().filter(func(k): return not Data.BOAR_KITS[k].get("biome", false)).size()
	check(ks.size() == plain, "40 runs see all %d Boar loadouts" % ks.size())
	check(range(10).all(func(i): Run.seed_val = 600 + i; return Run.make_level("hive", 2).boar_kit == ""), "a Hive Ship level has no Boar loadout")
	for kit in ["flame", "mortar", "carrier", "standard"]:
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
		ground_unit(b, sq[0], bo.x - bo.w / 2.0 - 150, bo.y - 60)
		for k in range(1, sq.size()):
			ground_unit(b, sq[k], bo.x - 420 - k * 30, 0)
		cam_on(b, bo.x - 200)
		var hp0: int = sq[0].hp
		var paras0 := b.units.filter(func(u): return u.para and not u.dead).size()
		var fin := [false]
		var go := func():
			await b.vharr_ai.boss_act(bo)
			fin[0] = true
		go.call()
		await until(func(): return fin[0], 3000)
		await until(func(): return b.settled(), 600)
		await shot("boar_" + kit)
		match kit:
			"flame":
				check(sq[0].hp <= hp0 - Data.BOAR_FLAME_DMG and (sq[0].has_st("burn") or sq[0].hp <= 0), "a FLAME BOAR burns the soldier in front of it (%d -> %d)" % [hp0, sq[0].hp])
			"carrier":
				check(b.units.filter(func(u): return u.para and not u.dead).size() >= paras0 + 2, "a CARRIER BOAR calls paratroopers on its first turn")
			_:
				check(not bo.dead, "a %s BOAR takes its turn" % kit.to_upper())
		if kit == "flame":
			main.show_brief()
			await frames_wait(6)
			await shot("boar_brief")
	main.show_title()
	await frames_wait(5)

func orders_test() -> void:
	## V9: run orders (run-variety page).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	main.show_title()
	await frames_wait(5)
	main.start_run()
	await frames_wait(20)
	check(main.screen.get("mode") == "orders" and Run.run_order_offer.size() == 3, "a fresh quick run opens on 3 run orders")
	await shot("orders")
	var seen := {}
	for i in 30:
		Run.new_run()
		for o in Run.run_order_offer:
			seen[o] = true
	check(seen.size() == Data.RUN_ORDERS.size(), "30 runs offer all %d orders" % seen.size())
	press_first()
	await frames_wait(20)
	check(Run.run_order != "" and Run.run_order_offer.is_empty() and main.screen.has_signal("dial"), "taking an order goes on to HQ (%s)" % Run.run_order)
	# each order's effect
	Run.new_run(); var s0: int = Run.scrip; Run.take_run_order("warchest")
	check(Run.scrip == s0 + Data.ORDER_CHEST, "WAR CHEST pays out")
	Run.new_run(); var t0: int = int(Run.soldiers[0].tags); Run.take_run_order("ironwill")
	check(Run.soldiers.all(func(x): return int(x.tags) == t0 + 1), "IRON WILL gives every soldier a dog tag")
	Run.new_run(); var l0: int = Run.luck; Run.take_run_order("lucky")
	check(Run.luck == l0 + 2, "LUCKY STARS adds 2 Luck")
	Run.new_run(); var d0: Array = Run.soldiers.map(func(x): return x.deck.size()); Run.take_run_order("heavy")
	check(range(Run.soldiers.size()).all(func(i): return Run.soldiers[i].deck.size() == d0[i] + 1), "HEAVY WEAPONS adds a card to every deck")
	Run.new_run(); Run.take_run_order("widedial"); Run.mission = 0; Run.roll_dial()
	check(Run.dial.size() == 3, "WIDE DIAL shows 3 biomes")
	main.dial_gate()
	await frames_wait(10)
	check(main.screen.buttons.any(func(bb): return bb[0] == "REROLL THE DIAL"), "WIDE DIAL can spin the dial again")
	await shot("orders_widedial")
	# a Daily Op stays the same for everyone: no orders
	Run.daily = "2026-11-02"
	Run.new_run()
	check(Run.run_order_offer.is_empty(), "a Daily Op has no run orders")
	Run.daily = ""
	# scavengers and medics hook into the field
	Run.new_run(); Run.take_run_order("scavengers")
	var lv := Run.make_level("desert", 0)
	Run.level = lv
	var b: Battle = main.start_battle(0, lv)
	await until(func(): return b.state == "player" and not b.busy)
	check(Run.run_order == "scavengers", "SCAVENGERS lasts into the level")
	main.show_title()
	await frames_wait(5)


func vpicks3() -> void:
	## R1-R3 from the water playtest page.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	var b: Battle = null
	# R1: a Delta pit that starts in the landing zone has a bedrock floor above the water
	var found := false
	for sd in range(900, 960):
		Run.seed_val = sd
		var lvl := Run.make_level("delta", 0)
		var T := Terrain.new(null)
		T.build(lvl)
		var lz: Array = T.pits.filter(func(p): return p[0] < T.firm_x1 and not T.open_pits.has(p))
		if lz.is_empty():
			continue
		found = true
		var all_floored := true
		for p in lz:
			var mx: float = (p[0] + p[1]) / 2.0
			if not T.solid(mx, Data.WATER_Y - 6) or not T.is_firm(mx):
				all_floored = false
		check(all_floored, "R1: every Delta pit in the landing zone has a bedrock floor (seed %d, %s)" % [sd, lz])
		var far: Array = T.pits.filter(func(p): return p[0] > T.firm_x1 + 200 and not T.open_pits.has(p))
		if far.size():
			var fx: float = (far[0][0] + far[0][1]) / 2.0
			check(not T.solid(fx, Data.WATER_Y - 6), "R1: pits further in still open on the water")
		lvl["event"] = ""
		lvl["encounter"] = ""
		lvl.erase("remix"); lvl.erase("rare"); lvl.erase("road")
		Run.level = lvl
		b = main.start_battle(0, lvl)
		await until(func(): return b.state == "player" and not b.busy)
		b.cam_x = clampf(lz[0][0] - 200, 0, b.world_w - Battle.W)
		await frames_wait(4)
		await shot("vpicks3_pit")
		break
	check(found, "R1: found a Delta level with a pit in its landing zone")
	# R2: water boss arenas (and the harbor finale) sit on bedrock; a dry biome's arena doesn't
	for bio in ["harbor", "lake", "desert"]:
		Run.seed_val = 900
		var lvl := Run.make_level(bio, 0)
		var T := Terrain.new(null)
		T.build(lvl)
		var ax: float = T.arena_x + 600.0
		check(T.is_firm(ax) == (bio != "desert"), "R2: the %s boss arena %s bedrock" % [bio, "is on" if bio != "desert" else "has no"])
	var fin: Dictionary = Data.FINALE.duplicate(true)
	var TF := Terrain.new(null)
	TF.build(fin)
	check(TF.is_firm(TF.arena_x + 600.0), "R2: the Iron Harbor finale's pier is on bedrock")
	# R3: the Clacker shows the ring of the charge it will set off, grown in gas, with who is in it
	var sq: Array = b.squad_alive()
	var u: Unit = sq[0]
	var gy: float = b.T.ground_at(u.x + 60)
	var sk: Unit = b.spec_kits.plant_sticky(u.x + 60, gy, u, 20, 40.0)
	var r0: Array = b.spec_kits.clacker_rings(u)
	check(r0.size() == 1 and is_equal_approx(r0[0].r, 40.0 * b.blast_scale(u)), "R3: the Clacker ring is the charge's blast (%s)" % [r0])
	b.gases.append({"x": sk.x, "y": sk.y - 4, "r": 70.0, "turns": 1, "seed": 0.0, "owner": u})
	var r1: Array = b.spec_kits.clacker_rings(u)
	check(r1.size() == 1 and r1[0].r > r0[0].r * 1.4, "R3: inside gas the ring grows like the FUEL-AIR blast (%d -> %d)" % [r0[0].r if r0.size() else 0, r1[0].r if r1.size() else 0])
	var ci := -1
	for i in u.hand.size():
		if u.hand[i].key == "clacker":
			ci = i
	if ci < 0:
		u.hand.append({"id": -9, "key": "clacker", "tier": Data.base_tier("clacker"), "temp": true})
		ci = u.hand.size() - 1
	b.sel = u
	b.card_idx = ci
	b.cam_x = clampf(u.x - 300, 0, b.world_w - Battle.W)
	await frames_wait(4)
	await shot("vpicks3_clacker")
	b.gases.clear()

func vpicks2() -> void:
	## Q1-Q4 from the second run-variety playtest page.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# Q2: every water biome lands on bedrock that blasts only dent
	var top_at := func(T: Terrain, x: float) -> float:
		var yy := 4.0
		while yy < Data.WATER_Y and not T.solid(x, yy):
			yy += 4.0
		return yy
	var b: Battle = null
	for bio in ["jungle", "harbor", "lake", "city"]:
		Run.seed_val = 900
		var lvl := Run.make_level(bio, 0)
		check(lvl.rules.get("firm_lz", 0.0) == 1200.0, "Q2: %s has a bedrock landing zone" % bio)
		lvl["event"] = ""
		lvl["encounter"] = ""
		lvl.erase("remix"); lvl.erase("rare"); lvl.erase("road")
		Run.level = lvl
		b = main.start_battle(0, lvl)
		await until(func(): return b.state == "player" and not b.busy)
		var tx := 0.0
		for x in range(300, 1100, 8):
			if top_at.call(b.T, x) < Data.WATER_Y - 60 and not b.T.pits.any(func(p): return x > p[0] - 30 and x < p[1] + 30) and not b.units.any(func(o): return not o.dead and absf(o.x - x) < 40):
				tx = x
				break
		if tx == 0.0:
			check(false, "Q2: found dry ground in the %s landing zone" % bio)
			continue
		var g0: float = top_at.call(b.T, tx)
		for k in 4:
			b.T.carve(tx, top_at.call(b.T, tx), 30, null)
		b.T.flush()
		var g1: float = top_at.call(b.T, tx)
		check(g1 < Data.WATER_Y - 4, "Q2: four big blasts in one crater still leave ground over the water in the %s (%d -> %d)" % [bio, g0, g1])
		# control: the same blasts next door with the bedrock switched off dig deeper
		var cx := tx + 70.0
		var c0: float = top_at.call(b.T, cx)
		b.T.firm_x1 = 0.0
		b.T.firm_spans = []
		for k in 4:
			b.T.carve(cx, top_at.call(b.T, cx), 30, null)
		b.T.flush()
		var c1: float = top_at.call(b.T, cx)
		check(c1 - c0 > g1 - g0, "Q2: without the bedrock the same blasts dig deeper in the %s (%d vs %d px)" % [bio, c1 - c0, g1 - g0])
	b.speed = 2.0
	var sq: Array = b.squad_alive()
	var u: Unit = sq[0]
	# Q1: the Drill Rig's bolt hits for its base damage at any alert
	var bo := j2_enemy(b, "grunt", u.x + 200)
	var hits: Array = []
	for al in [0, 12]:
		b.alert = al
		var h0 := 0
		for o in b.squad_alive():
			o.hp = o.max_hp
			h0 += o.hp
		await b.vharr_ai.drill_bolt(bo)
		var h1 := 0
		for o in b.squad():
			h1 += maxi(0, o.hp)
		hits.append(h0 - h1)
	check(hits[0] == hits[1] and hits[1] <= Data.DRILL_DMG and hits[1] > 0, "Q1: the drill bolt hits the same at alert 0 and 12 (%s)" % [hits])
	b.alert = 0
	u.hp = u.max_hp
	# the rocket aim ring grows with FUEL-AIR the way the blast does
	var gx := u.x + 200.0
	check(is_equal_approx(b.blast_grow(u, gx, u.y - 20), 1.0), "aim ring: no growth in clear air")
	b.gases.append({"x": gx, "y": u.y - 20, "r": 70.0, "turns": 1, "seed": 0.0, "owner": u})
	check(is_equal_approx(b.blast_grow(u, gx, u.y - 20), 1.5), "aim ring: +50% inside gas, like the FUEL-AIR blast")
	var hexu = b.squad().filter(func(o): return o.def.key == "hex")
	if hexu.size():
		b.gases[-1].owner = hexu[0]
		check(is_equal_approx(b.blast_grow(u, gx, u.y - 20), 2.0), "aim ring: double inside Hex's gas (THERMOBARIC)")
	b.gases.clear()
	# Q3: two bunched enemies with statuses and an elite: no two tags overlap
	var e1 := j2_enemy(b, "grunt", u.x + 120)
	var e2 := j2_enemy(b, "grunt", u.x + 132)
	b.make_elite(e2, Data.ELITES.keys()[0])
	e1.st["mark"] = 2
	e2.st["mark"] = 2
	e1.st["stun"] = 1
	e1.active = true
	e2.active = true
	await frames_wait(4)
	var rs: Array = b.view.tag_rects
	var bad := 0
	for i in rs.size():
		for j in range(i + 1, rs.size()):
			if rs[i].intersects(rs[j]):
				bad += 1
	check(rs.size() >= 3 and bad == 0, "Q3: %d enemy tags drawn, %d overlap" % [rs.size(), bad])
	b.cam_x = clampf(u.x - 300, 0, b.world_w - Battle.W)
	await frames_wait(4)
	await shot("vpicks2_tags")
	# Q4: the DROWN tag sits above the ENERGY box, off the hand
	var rail = b.hud.water_rail
	check(rail != null, "Q4: the water rail is up")
	await shot("vpicks2_drown")

func vpicks() -> void:
	## P1-P4 from the run-variety playtest page.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	# P4: level 1's mini-boss is always the Jackal Walker; level 2 still mixes them
	var l1 := {}
	var l2 := {}
	for i in 60:
		Run.seed_val = 500 + i
		l1[Run.make_level("fortress", 0).miniboss] = true
		l2[Run.make_level("fortress", 1).miniboss] = true
	check(l1.keys() == ["jwalker"], "level 1 mini-boss is always the Walker (%s)" % [l1.keys()])
	check(l2.size() >= 2, "level 2 still rolls other mini-bosses (%s)" % [l2.keys()])
	# P1: the dial card names a loadout boss
	main.show_title()
	await frames_wait(5)
	start_run_hq()
	await frames_wait(10)
	Run.mission = 1
	Run.history = [{}]
	Run.dial = ["fortress", "jungle"]
	Run.dial_breach = {}
	var a := Run.make_level("fortress", 1)
	a.boar_kit = "flame"
	a.rare = "ace"
	a.garrison = "snipers"
	Run.dial_levels = {"fortress": a, "jungle": Run.make_level("jungle", 1)}
	main.dial_gate()
	await frames_wait(10)
	await shot("vpicks_dial")
	# P3: a banner when the rare first comes into view, once
	Run.seed_val = 99
	var lv := Run.make_level("fortress", 1)
	lv.rare = "ace"
	lv.fork = []
	Run.level = lv
	var b: Battle = main.start_battle(1, lv)
	await until(func(): return b.state == "player" and not b.busy)
	check(not b.banners.any(func(x): return str(x.text).begins_with("RARE")), "no rare banner while the rare is off screen")
	check(b.mid_events.rare_at > 0.0, "the rare's spot is kept for its banner")
	b.cam_x = b.mid_events.rare_at - b.W / 2.0
	b.camp_ops.activate_enemies()
	check(b.banners.filter(func(x): return str(x.text) == "RARE: JACKAL ACE").size() == 1, "reaching the rare shows RARE: JACKAL ACE")
	b.camp_ops.activate_enemies()
	check(b.banners.filter(func(x): return str(x.text).begins_with("RARE")).size() == 1, "the rare banner shows only once")
	await frames_wait(10)
	await shot("vpicks_rare_banner")
	# P2: the seed code on the result screens
	main.battle.queue_free()
	main.battle = null
	if main.hud != null:
		main.hud.queue_free()
		main.hud = null
	Run.seed_code = "K7QW2P"
	Run.daily = ""
	main.clear()
	var rs = load("res://scripts/main.gd").Screen.new()
	rs.mode = "lost"
	rs.stats = {"won": false, "kills": 2, "score": 10, "xp": {}}
	rs.buttons = [["TITLE", func(): pass]]
	main.open(rs)
	await frames_wait(10)
	await shot("vpicks_lost_seed")
	main.show_title()
	await frames_wait(5)


func rares_test() -> void:
	## V11: rare encounters (run-variety page).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	var n := 0
	var kinds := {}
	for i in 200:
		Run.seed_val = 7000 + i
		var r: String = Run.make_level("fortress", 1).rare
		if r != "":
			n += 1
			kinds[r] = true
	check(n > 20 and n < 70, "about 1 level in 5 has a rare encounter (%d of 200)" % n)
	check(kinds.size() == Data.RARES.size(), "all %d rare encounters turn up" % kinds.size())
	for id in ["merc", "wreck", "market", "ace"]:
		Run.new_run()
		Run.first_run = false
		Run.seed_val = 99
		var lv := Run.make_level("fortress", 1)
		lv.rare = id
		Run.level = lv
		var b: Battle = main.start_battle(1, lv)
		await until(func(): return b.state == "player" and not b.busy)
		var st: Array = b.T.stretches[1]
		var inside := func(u): return u.x >= st[0] and u.x <= st[1]
		match id:
			"merc":
				var m: Array = b.units.filter(func(u): return u.kind == "sentry" and u.loot.get("merc", false))
				check(m.size() == 1 and inside.call(m[0]) and m[0].loot.get("pinned", false), "MERCENARY ACE waits pinned in the second stretch")
			"wreck":
				var w: Array = b.units.filter(func(u): return u.kind == "wreck" and u.loot.get("rare", false))
				check(w.size() == 1 and inside.call(w[0]), "the scout ship lies in the second stretch")
				if w.size():
					var s0 := int(Run.meta.get("salvage", 0))
					b.camp_ops.strip_wreck(w[0], b.squad()[0])
					check(int(Run.meta.salvage) == s0 + Data.RARE_WRECK_SALVAGE and not Run.meta.has("bio"), "stripping it pays salvage (S1: no Bio-parts)")
			"market":
				var d: Array = b.units.filter(func(u): return u.kind == "dealer" and u.loot.get("market", false))
				check(d.size() == 1 and d[0].loot.stock.size() == 3 and int(d[0].loot.stock[0].tier) == Data.TIER_MAX, "the black market sells a Legendary")
			"ace":
				var a: Array = b.units.filter(func(u): return u.fl.get("ace", false))
				check(a.size() == 1 and a[0].elite != "" and inside.call(a[0]), "the Jackal Ace is an elite in the second stretch")
				if a.size():
					var sc := Run.scrip
					b.damage(a[0], 999, b.squad()[0], {})
					await frames_wait(10)
					check(Run.scrip >= sc + Data.ACE_PAY, "killing the Ace pays %d scrip" % Data.ACE_PAY)
		if id == "ace":
			cam_on(b, b.units.filter(func(u): return u.fl.get("ace", false))[0].x)
			main.show_brief()
			await frames_wait(6)
			await shot("rare_brief")
	main.show_title()
	await frames_wait(5)


func fork_test() -> void:
	## V4: fork in the road (run-variety page).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	Run.new_run()
	Run.first_run = false
	var forks := 0
	var roads := {}
	for i in 40:
		Run.seed_val = 8000 + i
		var lv := Run.make_level("desert", 1)
		if lv.fork.size() == 2:
			forks += 1
			if i < 3:
				check(lv.fork[0].seg != lv.fork[1].seg and lv.fork[0].road != lv.fork[1].road and lv.segments[4] == lv.fork[0].seg, "fork %d: two different roads through two different segments" % i)
			roads[lv.fork[0].road] = true
			roads[lv.fork[1].road] = true
	check(forks == 40, "a desert level always has a fork (%d of 40)" % forks)
	check(roads.size() == Data.ROADS.size(), "all %d roads turn up" % roads.size())
	# picking a road swaps the second stretch in and goes on to the briefing
	main.show_title()
	await frames_wait(5)
	start_run_hq()
	await frames_wait(20)
	Run.dial = ["desert", "jungle"]
	Run.dial_breach = {}
	Run.dial_levels = {"desert": Run.make_level("desert", 0), "jungle": Run.make_level("jungle", 0)}
	main.dial_gate()
	await frames_wait(10)
	press_first()
	await frames_wait(10)
	check(main.screen.get("mode") == "route", "dialing a biome with a fork opens the road choice")
	await shot("fork_route")
	var other: Dictionary = Run.level.fork[1]
	main.screen.get_children().filter(func(c): return c.has_signal("pressed"))[1].pressed.emit()
	await frames_wait(10)
	check(main.screen.get("mode") == "brief" and Run.level.segments[4] == other.seg and Run.level.road == other.road and Run.level.fork.is_empty(), "the second road swaps in %s with %s" % [other.seg, other.road])
	# each road's extra in the field
	for id in ["supply", "prison", "scrap", "quiet"]:
		Run.new_run()
		Run.first_run = false
		Run.seed_val = 8100
		var lv := Run.make_level("desert", 1)
		lv.rare = ""
		Run.level = lv
		lv.road = ""
		seed(4321)  # the same map loot both times, so only the road differs
		var b0: Battle = main.start_battle(1, lv)
		await until(func(): return b0.state == "player" and not b0.busy)
		var st: Array = b0.T.stretches[1]
		var count := func(bb: Battle, kind: String): return bb.units.filter(func(u): return u.kind == kind and not u.gone and u.x >= st[0] and u.x <= st[1]).size()
		var foes := func(bb: Battle): return bb.units.filter(func(u): return u.team == "enemy" and not u.gone and not bb.is_boss(u) and u.x >= st[0] and u.x <= st[1]).size()
		var before := {"crate": count.call(b0, "crate"), "pow": count.call(b0, "pow"), "wreck": count.call(b0, "wreck"), "foes": foes.call(b0)}
		lv.road = id
		seed(4321)
		var b: Battle = main.start_battle(1, lv)
		await until(func(): return b.state == "player" and not b.busy)
		match id:
			"supply": check(count.call(b, "crate") >= before.crate + 2, "SUPPLY ROAD has extra crates (%d -> %d)" % [before.crate, count.call(b, "crate")])
			"prison": check(count.call(b, "pow") == before.pow + 1, "PRISON ROAD has an extra prisoner")
			"scrap":
				check(count.call(b, "wreck") == before.wreck + 2, "SCRAP ROAD has two wrecks")
				# a plain wreck (no loot) strips for salvage: it used to stop on a null loot
				var wr: Array = b.units.filter(func(u): return u.kind == "wreck" and not u.stripped)
				var sv0 := int(Run.meta.get("salvage", 0))
				b.camp_ops.strip_wreck(wr[0], b.squad()[0])
				check(int(Run.meta.get("salvage", 0)) == sv0 + Data.WRECK_SALVAGE, "stripping a SCRAP ROAD wreck pays %d salvage" % Data.WRECK_SALVAGE)
			"quiet": check(foes.call(b) <= before.foes - 1, "BACK ROAD has fewer Jackals (%d -> %d)" % [before.foes, foes.call(b)])
	main.show_title()
	await frames_wait(5)


func seeds_test() -> void:
	## V13: shareable seeds and the Weekly Op (run-variety page).
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.meta["tips_off"] = true
	Run.leave_campaign()
	# a typed seed replays the same start
	Run.start_seeded("ab-c 12x")
	check(Run.seed_code == "ABC2X" or Run.seed_code.length() <= 6, "a typed seed is cleaned up (%s)" % Run.seed_code)
	Run.start_seeded("K7QW2P")
	var a := {"seed": Run.seed_val, "orders": Run.run_order_offer.duplicate()}
	Run.mission = 0
	Run.roll_dial()
	a["dial"] = Run.dial.duplicate()
	a["segs"] = Run.dial_levels[Run.dial[0]].segments.duplicate()
	Run.start_seeded("K7QW2P")
	Run.mission = 0
	Run.roll_dial()
	check(Run.seed_val == a.seed and Run.run_order_offer == a.orders and Run.dial == a.dial and Run.dial_levels[Run.dial[0]].segments == a.segs, "the same seed gives the same orders, dial and level (%s)" % [a.dial])
	Run.start_seeded("ZZ9PLQ")
	check(Run.seed_val != a.seed, "another seed gives another run")
	Run.start_seeded("")
	check(Run.seed_code.length() == 6, "a fresh quick run gets its own 6-letter code (%s)" % Run.seed_code)
	# the special ops screen
	main.show_title()
	await frames_wait(5)
	check(main.screen.corner[0] == "SPECIAL OPS", "the title's corner opens SPECIAL OPS")
	main.show_ops()
	await frames_wait(5)
	check(main.screen.get("mode") == "ops" and main.seed_box != null, "SPECIAL OPS has a seed box")
	main.seed_box.text = "K7QW2P"
	await shot("seeds_ops")
	main.screen.buttons[2][1].call()
	await frames_wait(20)
	check(Run.seed_code == "K7QW2P" and Run.seed_val == a.seed, "SEEDED RUN starts the typed seed")
	# the weekly op
	Run.start_weekly()
	check(Run.is_weekly() and Run.run_order != "" and Run.run_order_offer.is_empty(), "the Weekly Op sets its run order (%s)" % Run.run_order)
	var o1: String = Run.run_order
	var sv: int = Run.seed_val
	Run.start_weekly()
	check(Run.run_order == o1 and Run.seed_val == sv, "the Weekly Op is the same every time this week")
	Run.mission = 0
	check(Run.make_level("desert", 0).rare != "" and Run.make_level("jungle", 1).rare != "", "every Weekly Op level has a rare encounter")
	Run.total_score = 1234
	Run.daily_over()
	check(Run.weekly_best() == 1234 and int(Run.meta.get("daily", {}).get("score", 0)) != 1234, "the Weekly best is kept apart from the Daily best")
	main.start_weekly()
	await frames_wait(20)
	Run.level = Run.make_level("desert", 0)
	main.show_brief()
	await frames_wait(5)
	await shot("seeds_weekly_brief")
	# the busiest brief a level can have still clears the squad: garrison, rare, kit, specialist
	Run.level = Run.make_level("mine", 0)
	Run.level["garrison"] = "shields"
	Run.level["rare"] = "merc"
	Run.level["boar_kit"] = "flame"
	Run.level["specialist"] = Data.SQUAD_DEFS[-1].key
	main.show_brief()
	await frames_wait(5)
	await shot("seeds_busy_brief")
	Run.daily = ""
	main.show_title()
	await frames_wait(5)
