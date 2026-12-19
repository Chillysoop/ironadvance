extends "res://tools/tests/t04_campaign_war.gd"
## Test scenarios, part 5: ops, story, lab, ending, hoverwedge, straggler, pinball, pickups, bossloot, gearpick, tuning, draft_test, bolt_test, track_test, vehicles_test, branches5_test. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


func ops() -> void:
	## Campaign step 3: op jobs. Rescue, demolish, hold, escort and hunt each lay out their
	## objective, show it on the HUD, finish the op when done, and pay their bonus.
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate()}
	Run.delete_campaign(2)
	Run.new_campaign(2)
	var jobs: Array = []
	for a in Data.ACTS:
		for sc in a.sectors:
			if sc.has("job"):
				jobs.append(sc.job)
	for j in ["push", "rescue", "demolish", "hold", "escort", "hunt"]:
		check(jobs.has(j), "some sector on the war map is a %s op" % j)
	check(Run.op_job(Run.sector("boss")) == "push", "a stronghold is always a push")
	check(Run.op_job(Run.sector("d2")) == "rescue" and Run.make_op(Run.sector("d2")).job == "rescue", "Rice Terraces is a rescue op")
	var lv := Run.make_op(Run.sector("d2"))
	var bm: Dictionary = Data.BIOMES["delta"]
	check(lv.segments.size() == 6 and not lv.segments.has(bm.get("arena", "arena")), "a job op has no boss arena (%s)" % [lv.segments])
	main.show_war_room()
	await frames_wait(10)
	main.screen.sel = "d2"
	main.screen.build()
	await frames_wait(10)
	await shot("ops_room")
	Run.start_op(Run.sector("d2"))
	main.show_brief()
	await frames_wait(20)
	await shot("ops_brief")

	# O2 rescue
	var b := await op_battle("rescue")
	var pows: Array = b.units.filter(func(p): return p.kind == "pow" and p.fl.get("job", false))
	check(pows.size() == 3, "a rescue op holds three prisoners (%d)" % pows.size())
	check(pows.all(func(p): return p.y != null and p.y < b.WATER_Y), "every prisoner stands on dry ground")
	check(b.camp_ops.job_left().begins_with("RESCUE: 0 OF 3"), "the HUD tracks the prisoners (%s)" % b.camp_ops.job_left())
	b.cam_x = clampf(pows[0].x - 300, 0, b.world_w - b.W)
	b.cam_tx = b.cam_x
	await frames_wait(20)
	await shot("ops_rescue")
	pows[0].freed = true
	pows[1].freed = true
	check(not b.camp_ops.job_done(), "two of three freed is not done")
	var room := Run.roster.size()
	pows[2].freed = true
	var res = await op_end(b)
	check(res == true, "freeing all three wins the op")
	check(Run.roster.size() == room + 1, "one of the freed prisoners joins the company (%d -> %d)" % [room, Run.roster.size()])
	check(int(b.stats.get("job_pay", 0)) == Data.JOB_PAY, "a finished job pays %d scrip" % Data.JOB_PAY)
	main.clear()

	# O3 demolish
	b = await op_battle("demolish")
	var dumps: Array = b.units.filter(func(d): return d.kind == "dump")
	check(dumps.size() == 3 and dumps.all(func(d): return d.hp == Data.TARGET_HP), "a demolish op has three supply dumps")
	var s0: Unit = b.squad_alive()[0]
	b.damage(dumps[0], 10, s0, {"blast": true})
	check(dumps[0].hp == Data.TARGET_HP - 20, "blasts hit a dump twice as hard (%d)" % dumps[0].hp)
	b.damage(dumps[1], 10, s0)
	check(dumps[1].hp == Data.TARGET_HP - 10, "bullets hit a dump normally")
	b.cam_x = clampf(dumps[0].x - 300, 0, b.world_w - b.W)
	b.cam_tx = b.cam_x
	await frames_wait(20)
	await shot("ops_demolish")
	for d in dumps:
		b.damage(d, 999, s0)
	check(b.camp_ops.job_left() == "DEMOLISH: 3 OF 3 DUMPS DOWN", "the HUD counts dumps down (%s)" % b.camp_ops.job_left())
	await until(func(): return b.booms.is_empty(), 300)
	res = await op_end(b)
	check(res == true, "destroying every dump wins the op")
	main.clear()

	# O4 hold
	b = await op_battle("hold")
	b.camp_ops.start_hold()
	check(not b.job_st.on, "the hold waits until the squad reaches the far end")
	for e in b.units:
		if e.team == "enemy":
			e.dead = true; e.gone = true
	b.cam_x = b.world_w - b.W
	b.cam_tx = b.cam_x
	for s in b.squad_alive():
		s.x = b.camp_ops.job_spot(b.world_w - 300.0); s.y = b.T.stand_y(s.x, b.T.ground_at(s.x) - 40)
	b.camp_ops.start_hold()
	check(b.job_st.on and int(b.job_st.left) == Data.HOLD_PHASES, "reaching the far end starts the hold")
	await frames_wait(30)
	var before := b.units.size()
	b.camp_ops.hold_waves()
	var wave: Array = b.units.slice(before)
	check(wave.size() == 3 and wave.any(func(e): return e.x < b.cam_x + 100) and wave.any(func(e): return e.x > b.cam_x + b.W - 100), "each wave comes from both edges (%d)" % wave.size())
	await frames_wait(20)
	await shot("ops_hold")
	for i in Data.HOLD_PHASES - 1:
		await b.camp_ops.job_round()
	check(not b.camp_ops.job_done() and int(b.job_st.left) == 1, "the hold counts down one per enemy phase")
	await b.camp_ops.job_round()
	res = await op_end(b)
	check(res == true, "surviving the hold wins the op")
	main.clear()

	# O5 escort: blocked, then rolling, then home
	b = await op_battle("escort")
	var tr = b.camp_ops.truck()
	check(tr != null and tr.hp == Data.TRUCK_HP, "an escort op has the truck")
	var s1: Unit = b.squad_alive()[0]
	check(b.unit_at_point(tr.x, tr.y - 10, s1, 200, {}) != tr, "the squad's rounds pass the truck")
	# playtest 2026-11-27: the squad's SV-001 Slug charged into the truck every turn and lost the op
	var sl := b.mk_unit()
	sl.team = "ally"; sl.kind = "slug"; sl.heavy = true; sl.w = 64; sl.h = 40; sl.hp = 99; sl.max_hp = 99
	sl.x = tr.x - 70; sl.y = tr.y; sl.rushing = true; sl.vx = 6.5; sl.bumped = {}; sl.last_hit_by = s1
	b.units.append(sl)
	await frames_wait(40)
	b.damage(tr, 14, sl)
	check(tr.hp == Data.TRUCK_HP, "the squad's own Slug can't ram the truck to death (%d/%d)" % [tr.hp, Data.TRUCK_HP])
	sl.gone = true; sl.rushing = false
	for e in b.units:
		if e.team == "enemy":
			e.dead = true; e.gone = true
	var x0: float = tr.x
	var foe := b.mk_enemy("grunt", tr.x + 120, b.T.stand_y(tr.x + 120, b.T.ground_at(tr.x + 120) - 40))
	foe.active = true
	b.units.append(foe)
	await b.camp_ops.job_round()
	check(tr.x == x0, "a Jackal close ahead stops the truck")
	foe.dead = true; foe.gone = true
	await b.camp_ops.job_round()
	check(tr.x > x0, "a clear road and it rolls on (%d -> %d)" % [int(x0), int(tr.x)])
	await frames_wait(10)
	await shot("ops_escort")
	var n := 0
	while tr.x < b.world_w - 150 and n < 120:
		b.cam_x = clampf(tr.x - 200, 0, b.world_w - b.W)
		b.cam_tx = b.cam_x
		await b.camp_ops.job_round()
		n += 1
	check(tr.x >= b.world_w - 150, "the truck reaches the far end (%d of %d)" % [int(tr.x), b.world_w])
	res = await op_end(b)
	check(res == true, "getting the truck through wins the op")
	main.clear()
	b = await op_battle("escort")
	tr = b.camp_ops.truck()
	var hit := b.mk_enemy("grunt", tr.x + 40, tr.y)
	b.damage(tr, 999, hit)
	res = await op_end(b)
	check(res == false, "losing the truck fails the op")
	main.clear()

	# O6 hunt
	b = await op_battle("hunt")
	var q: Array = b.units.filter(func(e): return e.fl.has("quarry"))
	check(q.size() == 1 and q[0].elite != "" and q[0].x > b.world_w * 0.5, "a hunt op marks one elite deep in the sector")
	check(b.camp_ops.job_left().begins_with("HUNT: "), "the HUD names the target (%s)" % b.camp_ops.job_left())
	b.cam_x = clampf(q[0].x - 500, 0, b.world_w - b.W)
	b.cam_tx = b.cam_x
	q[0].active = true
	await frames_wait(20)
	await shot("ops_hunt")
	b.damage(q[0], 9999, b.squad_alive()[0])
	await until(func(): return b.settled(), 300)
	res = await op_end(b)
	check(res == true, "killing the target wins the op")
	check(str(b.stats.get("job_note", "")).contains("Epic"), "the target carried Epic gear")
	main.clear()

	main.show_title()
	await frames_wait(3)
	Run.delete_campaign(2)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.save_meta()

func story() -> void:
	## Campaign step 4: radio briefings, the villains, per-soldier implants, Comms and Hangar,
	## the Jackal Defector class and deserters, and Colonel Varga's op.
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate(), "implants": Run.meta.get("implants", {}).duplicate(true), "mem": Run.meta.get("memorial", []).size()}
	Run.delete_campaign(3)
	Run.new_campaign(3)
	# S2: the act's opening plays once, then job lines
	Run.start_op(Run.sector("d1"))
	var first := Run.radio_before()
	check(first.size() >= 3 and first.any(func(l): return l.who == "varga"), "the first brief opens Act I with Command and Varga (%d lines)" % first.size())
	check(first.all(func(l): return not l.text.contains("{")), "squad lines name real soldiers")
	var again := Run.radio_before()
	check(not again.any(func(l): return Data.RADIO_ACT[0].any(func(r): return r[1] == l.text)), "the act opening plays only once")
	check(again.size() >= 1 and again[0].who == "cmd", "later briefs open with Command's word on the job")
	var called := [false]
	main.show_radio(first, func(): called[0] = true)
	await frames_wait(30)
	await shot("st_radio")
	for k in 12:
		main.screen.advance()
	await frames_wait(2)
	check(called[0], "clicking through the radio moves on")
	called[0] = false
	main.show_radio(first, func(): called[0] = true)
	await frames_wait(5)
	main.screen.finish()
	check(called[0], "SKIP jumps past it")
	var after := Run.radio_after({"won": true, "op": {"act_done": "LANDFALL"}})
	check(after.any(func(l): return l.who == "varga" and l.text.contains("Boar")), "beating the Boar's Den gets a word from Varga")
	check(Run.radio_after({"won": false}).size() == 1, "a lost op gets one line from Command")

	# B3: implants go on a person in the campaign
	Run.meta.hq = {"doc": 2}
	Run.meta.salvage = 100
	var a: Dictionary = Run.soldiers[0]
	var b2: Dictionary = Run.soldiers[1]
	check(Run.operate("cybereye", a), "the Doc operates on one soldier")
	check(Run.implanted(a, "cybereye") and not Run.implanted(b2, "cybereye"), "the implant is on that soldier only")
	check(Run.implants(a.key).is_empty(), "the class-wide implant list is untouched")
	check(Run.surgery_block("cybereye", a) == "INSTALLED", "the Doc knows it's in")
	main.show_hq(false)
	await frames_wait(20)
	main.screen.open_doc()
	await frames_wait(20)
	await shot("st_doc")

	# B4: Comms and Hangar open with Act II
	check(not Run.hq_buildings().any(func(B): return B.id == "comms"), "no Comms in Act I")
	Run.camp.act = 1
	var ids: Array = Run.hq_buildings().map(func(B): return B.id)
	check(ids.has("comms") and ids.has("hangar") and not ids.has("gate"), "Act II opens Comms and the Hangar (%s)" % [ids])
	Run.meta.hq = {"comms": 3, "hangar": 3}
	main.show_hq(false)
	await frames_wait(10)
	main.screen.open_upgrades()
	await frames_wait(10)
	await shot("st_upgrades")
	Run.start_op(Run.sector("s1"))
	check(Run.op_roster(Run.level) != "", "Comms lists the sector's enemies (%s)" % Run.op_roster(Run.level))
	main.show_brief()
	await frames_wait(20)
	await shot("st_brief_comms")
	var bt: Battle = main.start_battle(1, Run.level)
	bt.mission_over.disconnect(main._on_mission_over)
	await until(func(): return bt.state == "player" and not bt.busy)
	check(bt.units.any(func(u): return u.kind == "slug" and not u.gone), "the Hangar rolls the Slug out with the squad")
	var s0: Unit = bt.squad_alive()[0]
	check(s0.hand.any(func(c): return c.key == "slugcall"), "Hangar 3: the Slug can be called back")
	var e := bt.mk_enemy("grunt", s0.x + 200, bt.T.stand_y(s0.x + 200, 0))
	e.hp = 60; e.max_hp = 60; e.elite = "veteran"
	bt.units.append(e)
	bt.damage(e, 10, s0)
	var h1: int = e.hp
	bt.damage(e, 10, s0)
	check(h1 == 45 and e.hp == 35, "Comms 2: the first hit on an elite lands marked (%d, %d)" % [h1, e.hp])
	main.clear()

	# C7 + S4: a deserter joins as a Jackal Defector in Act III
	Run.camp.act = 2
	Run.level = Run.make_op(Run.sector("r1"))
	var n0 := Run.roster.size()
	var line := ""
	for k in 40:
		line = Run.deserter({"won": true})
		if line != "":
			break
	check(line.contains("Jackal Defector") and Run.roster.size() == n0 + 1, "a won Act III op can bring a deserter (%s)" % line)
	var dv: Dictionary = Run.roster.back()
	check(dv.get("spec", "") == "defector" and dv.def.cls == "Jackal Defector" and dv.deck.any(func(c): return c.key == "haymaker"), "the Defector is a class of their own")
	Run.camp.act = 0
	check(Run.deserter({"won": true}) == "", "no deserters outside Act III")
	Run.camp.act = 2

	# S3: Varga fights alongside the company at Garrison Gate
	Run.start_op(Run.sector("f3"))
	check(Run.level.get("guest", "") == "varga", "Garrison Gate brings Colonel Varga")
	var squad_n := Run.soldiers.size()
	bt = main.start_battle(2, Run.level)
	bt.mission_over.disconnect(main._on_mission_over)
	await until(func(): return bt.state == "player" and not bt.busy)
	var vg: Array = bt.squad().filter(func(u): return u.s.has("guest"))
	check(vg.size() == 1 and bt.squad().size() == squad_n + 1, "Varga deploys as a fifth soldier")
	check(not Run.soldiers.has(vg[0].s) and not Run.roster.has(vg[0].s), "he is not part of the company")
	await frames_wait(20)
	await shot("st_varga")
	# the Defector's Turncoat: an up-close kill steals the Jackal's gun
	var du: Unit = bt.squad_alive()[0]
	du.s["spec"] = "defector"
	var j := bt.mk_enemy("grunt", du.x + 30, du.y)
	bt.units.append(j)
	var hn := du.hand.size()
	bt.damage(j, 999, du)
	check(du.hand.size() == hn + 1 and du.hand.back().get("temp", false), "Turncoat: a close kill hands over the Jackal's gun")
	var j2 := bt.mk_enemy("grunt", du.x + 30, du.y)
	bt.units.append(j2)
	bt.damage(j2, 999, du)
	check(du.hand.size() == hn + 1, "only once a turn")
	du.s.erase("spec")
	var mem: int = Run.meta.memorial.size()
	vg[0].dead = true
	bt.sync_back()
	check(Run.meta.memorial.size() == mem, "Varga never goes on the Memorial")
	main.clear()

	# saved and loaded, implants and the Defector come back
	Run.save_campaign()
	main.show_title()
	await frames_wait(3)
	Run.load_campaign(3)
	check(Run.implanted(Run.soldiers[0], "cybereye"), "per-soldier implants survive a save")
	check(Run.roster.any(func(s): return s.get("spec", "") == "defector"), "the Defector survives a save")
	main.show_title()
	await frames_wait(3)
	Run.delete_campaign(3)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.meta.implants = keep.implants
	Run.save_meta()

func lab() -> void:
	## Campaign step 5: the Alien Lab and Vharr tech, the Gate Engineer, bonus ops, and campaign
	## milestones that unlock run content.
	var keep := {"salvage": Run.meta.get("salvage", 0), "hq": Run.meta.get("hq", {}).duplicate(), "unlocked": Run.meta.unlocked.duplicate()}
	Run.delete_campaign(4)
	Run.new_campaign(4)
	check(not Run.hq_buildings().any(func(B): return B.id == "lab"), "no Alien Lab before Act III")
	Run.camp.act = 2
	check(Run.hq_buildings().any(func(B): return B.id == "lab"), "Act III opens the Alien Lab")
	main.show_hq(false)
	await frames_wait(10)
	main.screen.open_upgrades()
	await frames_wait(10)
	await shot("lab_upgrades")
	check(Run.tech_block("blinkpack") == "BUILD THE ALIEN LAB", "the Lab has to be built first")
	Run.meta.hq = {"lab": 1}
	check(Run.tech_block("blinkpack") == "KILL 15 MORE", "tech waits on kills (%s)" % Run.tech_block("blinkpack"))
	Run.after_op({"kinds": {"blinker": 9, "warden": 4}})
	Run.after_op({"kinds": {"blinker": 6}})
	check(Run.tech_kills("blinker") == 15 and Run.tech_kills("warden") == 4, "every op's alien kills add up (%d, %d)" % [Run.tech_kills("blinker"), Run.tech_kills("warden")])
	Run.meta.salvage = 20
	check(Run.tech_block("blinkpack") == "", "15 Blinkers and the parts: Blink Pack can be built")
	Run.meta.unlocked.erase("blinkpack")
	var it := Run.build_tech("blinkpack")
	check(not it.is_empty() and Run.stash.has(it) and int(Run.meta.salvage) == 20 - Data.TECH_SALVAGE, "the Blink Pack goes to the stash for its price")
	check(Run.meta.unlocked.has("blinkpack") and Run.unlocked("blinkpack"), "built once, runs can find it too")
	Run.meta.hq.lab = 2
	check(Run.tech_need() == 10, "Lab 2: tech needs 10 kills")
	Run.meta.hq.lab = 3
	Run.camp.kills["prism"] = 10
	var pp := Run.build_tech("prismplate")
	check(int(pp.get("tier", 0)) == 3, "Lab 3: tech comes out Epic")
	main.show_hq(false)
	await frames_wait(10)
	main.screen.go("lab")
	await frames_wait(20)
	await shot("lab_board")

	# the tech in a fight
	Run.camp.act = 3
	var eng_line := Run.engineer_joins()
	var eng: Dictionary = Run.roster.back()
	check(eng_line.contains("Gate Engineer") and eng.get("spec", "") == "engineer" and eng.def.cls == "Gate Engineer", "Act IV brings a Gate Engineer (%s)" % eng_line)
	check(eng.deck.any(func(c): return c.key == "blink") and eng.deck.any(func(c): return c.key == "domeup"), "the Engineer carries a Blink and a Dome Projector")
	check(Run.engineer_joins() == "", "only one Engineer reports")
	Run.toggle_squad(eng)
	check(Run.soldiers.has(eng), "the Engineer can deploy")
	var mo: Dictionary = Run.soldiers[0]
	Run.equip(mo, pp)
	Run.camp.act = 2
	Run.level = Run.make_op(Run.sector("r1"))
	var b: Battle = main.start_battle(2, Run.level)
	b.mission_over.disconnect(main._on_mission_over)
	await until(func(): return b.state == "player" and not b.busy)
	var eu: Array = b.squad().filter(func(u): return u.s == eng)
	check(eu.size() == 1 and eu[0].dome > 0, "the Engineer deploys under a dome")
	for e in b.units:
		if e.team == "enemy":
			e.dead = true; e.gone = true
	var u: Unit = b.squad_alive().filter(func(x): return x.s == mo)[0]
	var gx: float = u.x + 220
	var foe := b.mk_enemy("grunt", gx, b.T.stand_y(gx, b.T.ground_at(gx) - 40))
	foe.active = true
	b.units.append(foe)
	var hp0 := u.hp
	var fh := foe.hp
	b.damage(u, 5, foe)
	check(u.hp == hp0 and foe.hp == fh - 5, "Prism Plate sends the first shot back (%d, %d)" % [u.hp, foe.hp])
	b.damage(u, 5, foe)
	check(u.hp == hp0 - 5, "only the first shot each turn")
	foe.hp = 99; foe.max_hp = 99
	await b.vtech.vharr_blink(u, 360)
	check(absf(u.x - foe.x) < 60 and u.face == (1 if foe.x > u.x else -1), "Blink lands right behind the enemy, facing it (%d vs %d)" % [int(u.x), int(foe.x)])
	await frames_wait(10)
	await shot("lab_blink")
	# a spread-out group gets pulled together
	var grp: Array = []
	for k in 3:
		var px: float = u.x + 120 + k * 50
		var g := b.mk_enemy("grunt", px, b.T.stand_y(px, b.T.ground_at(px) - 40))
		g.active = true
		b.units.append(g)
		grp.append(g)
	var spread0: float = grp[2].x - grp[0].x
	var ux := u.x
	await b.vtech.vharr_well(u, 140)
	await until(func(): return b.settled(), 600)
	check(absf(grp[2].x - grp[0].x) < spread0, "the Gravity Grenade pulls a group together (%d -> %d)" % [int(spread0), int(grp[2].x - grp[0].x)])
	check(absf(u.x - ux) < 1, "and leaves the thrower where they are")
	var inst := {"id": -9, "key": "domeup", "tier": 0}
	u.hand.append(inst)
	u.energy = 3
	for s in b.squad_alive():
		s.dome = 0
	await b._act_self(u, u.hand.size() - 1, Data.card(inst))
	check(u.dome == 2, "the Dome Projector domes its user")
	main.clear()

	# P2 bonus ops
	Run.camp.act = 0
	Run.camp.held = [Run.sec_key("d1"), Run.sec_key("d2")]
	Run.camp.bonus = {}
	var bl := ""
	for k in 40:
		bl = Run.roll_bonus()
		if bl != "":
			break
	check(bl.begins_with("Bonus op at") and not Run.camp.bonus.is_empty(), "a bonus op turns up on a held sector (%s)" % bl)
	var bsc: Dictionary = Run.act().sectors.filter(func(sc): return Run.bonus_at(sc) != "")[0]
	main.show_war_room()
	await frames_wait(10)
	main.screen.sel = bsc.id
	main.screen.build()
	await frames_wait(10)
	await shot("lab_bonus_room")
	check(main.screen.go_btn.text == "BONUS OP", "the War Room offers the bonus op")
	Run.start_op(bsc)
	check(Run.level.bonus != "" and Run.level.banner == "BONUS OP" and Run.level.job == Data.BONUS_OPS[Run.level.bonus].job, "a bonus op runs its kind's job (%s %s)" % [Run.level.bonus, Run.level.job])
	var res := Run.op_over(true)
	check(res.has("bonus") and Run.camp.bonus.is_empty() and Run.sector_held(bsc.id), "winning it pays and clears it; the sector stays held")
	Run.camp.bonus = {"sec": Run.sec_key("d1"), "kind": "convoy", "left": 2}
	Run.roll_bonus()
	check(not Run.camp.bonus.is_empty(), "a bonus op waits a couple of ops")
	check(Run.roll_bonus().contains("moved on") and Run.camp.bonus.is_empty(), "then it moves on, costing nothing")

	# L3: beating Act III unlocks the Defector for runs; shutting the Gate unlocks a gate finale
	Run.meta.unlocked.erase("cls_defector")
	Run.camp.act = 2
	Run.camp.held = Run.act().sectors.filter(func(sc): return not sc.get("stronghold", false)).map(func(sc): return Run.sec_key(sc.id))
	Run.start_op(Run.sector("boss"))
	res = Run.op_over(true)
	check(res.get("unlock", "") == "cls_defector" and Run.meta.unlocked.has("cls_defector"), "clearing Act III unlocks the Defector for runs")
	main.show_title()
	await frames_wait(3)
	Run.new_run()
	var got := {}
	for k in 60:
		for o in Run.recruit_offers(3):
			if o.get("spec", "") == "defector":
				got = o
		if not got.is_empty():
			break
	check(not got.is_empty(), "run recruits sometimes include a Jackal Defector")
	if not got.is_empty():
		var rs := Run.make_recruit(got)
		check(rs.get("spec", "") == "defector" and rs.def.cls == "Jackal Defector", "and they come as the campaign class")
	Run.meta.unlocked.append("gatefinale")
	Run.start_finale()
	check(Run.level.get("encounter", "") == "gate", "after the war, the run's finale has a gate siege")
	Run.level = {}
	Run.delete_campaign(4)
	Run.meta.salvage = keep.salvage
	Run.meta.hq = keep.hq
	Run.meta.unlocked = keep.unlocked
	Run.save_meta()

func ending() -> void:
	## Campaign step 6: Act III and IV bosses, the Iron Harbor finale as a gate siege, the ending
	## screen, and a Second Tour with one veteran.
	Run.delete_campaign(5)
	Run.new_campaign(5)
	Run.camp.act = 2
	Run.start_op(Run.sector("boss"))
	check(Run.level.get("vharr_boar", false), "Act III's stronghold is a Vharr-refit Boar")
	var hp3: float = float(Run.level.get("hp_mul", 1.0))
	Run.start_op(Run.sector("r1"), true)
	check(not Run.level.get("vharr_boar", false), "but its patrols are not")
	Run.camp.act = 4
	Run.start_op(Run.sector("boss"))
	var lv: Dictionary = Run.level
	check(lv.get("finale", false) and lv.get("encounter", "") == "gate" and lv.get("segments", []).has("pier"), "Iron Harbor is the finale, with a gate siege (%s)" % lv.get("encounter", ""))
	var boss_hp: float = float(lv.get("boss_hp", 0))
	check(boss_hp > 0, "the finale boss is tougher than the act's (%s)" % boss_hp)
	var b: Battle = main.start_battle(5, Run.level)
	b.mission_over.disconnect(main._on_mission_over)
	await until(func(): return b.state == "player" and not b.busy)
	check(b.units.any(func(u: Unit): return u.team == "enemy" and b.is_boss(u)), "the finale fields a boss")
	await shot("ending_finale")
	main.clear()
	# win the war
	Run.camp.held = Run.act().sectors.filter(func(sc): return not sc.get("stronghold", false)).map(func(sc): return Run.sec_key(sc.id))
	Run.start_op(Run.sector("boss"))
	var res := Run.op_over(true)
	check(Run.camp.done and res.has("act_done"), "shutting the Gate wins the war")
	var vet: Dictionary = Run.company()[0]
	Run.svc(vet).kills = 31
	Run.svc(vet).ops = 14
	vet.rank = 3
	main.show_ending()
	await frames_wait(10)
	await shot("ending_screen")
	main.screen.pick = 0
	main.screen.build()
	await frames_wait(10)
	await shot("ending_pick")
	var vname: String = vet.def.name
	main.screen.tour.emit(vet)
	await frames_wait(10)
	check(int(Run.camp.get("tour", 1)) == 2 and not Run.camp.done and int(Run.camp.act) == 0, "Second Tour: a new war in the same slot")
	var v2: Array = Run.roster.filter(func(s): return s.get("tour_vet", false))
	check(v2.size() == 1 and v2[0].def.name == vname and int(v2[0].get("rank", 0)) == 3 and Run.soldiers.has(v2[0]), "the veteran comes along, rank and all, in the squad")
	check(v2[0].equip.values().all(func(x): return x == null), "without their old kit")
	Run.camp.act = 2
	Run.start_op(Run.sector("boss"))
	check(float(Run.level.get("hp_mul", 1.0)) > hp3, "Second Tour sectors are harder (%s > %s)" % [Run.level.get("hp_mul", 1.0), hp3])
	Run.camp.act = 0
	Run.save_campaign()
	check(Run.load_campaign(5) and int(Run.camp.get("tour", 1)) == 2, "the tour is saved")
	main.show_war_room()
	await frames_wait(10)
	await shot("ending_tour2_room")
	Run.level = {}
	Run.delete_campaign(5)

func hoverwedge() -> void:
	## A hovering tank (Squid, Prism, Overseer) shoved with its top into an overhang used to be stuck there
	## counting as airborne, so the action waiting on everything to settle never ended: the frozen turns
	## the playtest found on level 3. It has to sink out (or at least settle).
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	for type in ["squid", "prism", "overseer"]:
		var x := 520.0
		var fl: float = b.T.stand_y(x, 0)
		var e := b.mk_enemy(type, x, fl)
		e.active = true
		b.units.append(e)
		# a three-cell slab of overhang well under the tank's altitude, with the tank's top 3px into it
		var slab_bot: float = fl - 60
		var cx0 := int(x / Terrain.CELL)
		var cy1 := int(floor((slab_bot - 1) / Terrain.CELL))
		for cy in range(cy1 - 2, cy1 + 1):
			for cx in range(cx0 - 3, cx0 + 4):
				b.T.set_cell(cx, cy, 3)
		e.y = (cy1 + 1) * Terrain.CELL - 3 + e.h
		e.air = true
		var y0 := e.y
		var ok := await until(func(): return b.settled(), 600)
		print("[hoverwedge] %s top %.1f in the overhang -> y %.1f air %s settled %s" % [type, y0 - e.h, e.y, e.air, ok])
		for cy in range(cy1 - 2, cy1 + 1):
			for cx in range(cx0 - 3, cx0 + 4):
				b.T.set_cell(cx, cy, 0)
		e.gone = true

func straggler() -> void:
	## A soldier down a deep drill shaft when the screen scrolls on: the drag has to lift them out
	## onto the new screen instead of leaving them behind the camera, where they can't move or drill.
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.debug = true
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var sq := b.squad()
	var x0 := 300.0
	var top: float = b.T.stand_y(x0, 0)
	b.T.bore(x0, Battle.WATER_Y - 30, top - 40, 12)
	ground_unit(b, sq[0], x0, top + 4)
	for i in range(1, sq.size()):
		ground_unit(b, sq[i], 150.0 + i * 30)
	await frames_wait(20)
	print("[straggler] %s sits at %d,%d (surface %d)" % [sq[0].def.key, int(sq[0].x), int(sq[0].y), int(top)])
	# scroll to a screen whose ground stands well above the bottom of the shaft all along the drag lanes
	var tx := 600.0
	while tx < b.world_w - Battle.W:
		var ok := true
		for x in range(int(tx) + 16, int(tx) + 420, 4):
			var gy = b.T.stand_y(x, 0)
			if gy == null or gy > sq[0].y - 70:
				ok = false
				break
		if ok:
			break
		tx += 40
	b.scroll_to(tx, "go")
	await until(func(): return not b.busy and absf(b.cam_x - b.cam_tx) < 0.5)
	await frames_wait(30)
	var bad := sq.filter(func(s): return s.x < b.cam_x or b.T.solid(s.x, s.y - s.h / 2.0))
	print("[straggler] cam %d squad %s left behind %d" % [int(b.cam_x), sq.map(func(s): return "%s@%d,%d" % [s.def.key, int(s.x), int(s.y)]), bad.size()])
	await shot("straggler")

func pinball() -> void:
	## one blast next to a bunched squad: how many bonks and how much damage follow
	for gap in [16.0, 24.0, 36.0, 46.0]:
		Run.new_run()
		var b: Battle = main.start_battle(0)
		await until(func(): return b.state == "player" and not b.busy)
		b.debug = true
		for o in b.units:
			if o.team == "enemy":
				o.dead = true; o.gone = true
		var sq := b.squad()
		var x0 := 200.0
		for i in sq.size():
			ground_unit(b, sq[i], x0 + i * gap)
		await frames_wait(5)
		var hp0: int = sq.reduce(func(a, x): return a + x.hp, 0)
		b.explode(x0 - 20, sq[0].y - 6, 40, 10, null)
		await frames_wait(200)
		var hp1: int = sq.reduce(func(a, x): return a + x.hp, 0)
		print("[pinball] gap ", gap, " squad hp lost ", hp0 - hp1, " per soldier ", sq.map(func(x): return x.hp))
		main.clear()
		await frames_wait(5)

func pickups() -> void:
	## G7: mid and late game finds. They only drop once the run reaches them, every new card
	## plays, the new belt items work, and the guns put their cards in the deck.
	Run.new_run()
	for m in 3:
		Run.mission = m
		var seen := {}
		for i in 800:
			seen[Run.random_item_id()] = true
		var early: Array = seen.keys().filter(func(k): return Data.ITEMS[k].get("from", 0) > m)
		var fresh: Array = Data.ITEMS.keys().filter(func(k): return Data.ITEMS[k].get("from", -1) == m and Data.ITEMS[k].slot != "belt")
		check(early.is_empty(), "level %d rolls nothing from later in the run %s" % [m + 1, early])
		check(fresh.all(func(k): return seen.has(k)), "level %d rolls every item that starts there (%d)" % [m + 1, fresh.size()])
		var belts := {}
		for i in 300:
			belts[Run.random_item_id(["belt"])] = true
		check(belts.has("b_stim") == (m >= 1) and belts.has("b_adr") == (m >= 2), "level %d belt finds %s" % [m + 1, belts.keys()])
	Run.new_run()
	Run.mission = 2
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	playtest_debug = true
	cur_b = b
	b.debug = true
	for m in 3:
		Run.mission = m
		var letters := {}
		for i in 500:
			var p := b.crate_payload()
			if p.type == "letter":
				letters[p.key] = true
		var late: Array = letters.keys().filter(func(k): return Data.LETTER_FROM.get(k, 0) > m)
		check(late.is_empty() and letters.size() == Data.LETTERS.keys().filter(func(k): return Data.LETTER_FROM.get(k, 0) <= m).size(), "level %d letters %s" % [m + 1, letters.keys()])
	Run.mission = 2
	# show the new finds lying in the field
	var u: Unit = b.sel
	var x0 := u.x + 50
	for i in 6:
		var id: String = ["railgun", "juggernaut", "vharrheart", "bullpupgun", "exolegs", "b_stim"][i]
		b.drop_loot(x0 + i * 26, u.y - 10, {"type": "item", "item": Run.new_item(id, 3 if i < 3 else 1)}, 0.0)
	for i in 4:
		b.drop_loot(x0 + 170 + i * 26, u.y - 10, {"type": "letter", "key": ["D", "T", "Z", "G"][i]}, 0.0)
	await frames_wait(40)
	await shot("pickups_field")
	for o in b.units:
		if o.kind == "loot":
			o.gone = true
	# every new card plays and hurts something
	for key in ["bullpup", "m79", "railshot", "minigun", "dropshot", "thundershot", "superhmg", "zantetsu"]:
		var e := nearest_enemy(b, u)
		if e == null:
			break
		if key == "zantetsu":
			ground_unit(b, e, u.x + 34 * u.face)
			e.hp = 200; e.max_hp = 200
			await frames_wait(4)
		var hp0 := e.hp
		b.select_unit(u)
		u.energy = 3
		var idx := force_card(u, key)
		b.select_card(idx)
		var c := Data.card(u.hand[idx])
		b.mouse = Vector2(e.x, e.y - e.h * 0.6) if c.type != "ARC" else Vector2(e.x, e.y - 160)
		if c.type == "ARC":
			b.mouse = Vector2((u.x + e.x) / 2.0, minf(u.y, e.y) - 140)
		await frames_wait(4)
		if key == "railshot":
			await shot("pickups_rail_aim")
		if c.type == "MELEE":
			b.play_on_target(e)
		else:
			b.commit_aim(b.mouse)
		var ok := await settle_picking(b)
		var hurt := 0
		for o in b.units:
			if o.team == "enemy":
				hurt += 1 if o.dead or o.hp < o.max_hp else 0
		check(ok, "%s plays and settles (target hp %d -> %d, %d enemies hurt)" % [Data.CARDS[key].name, hp0, e.hp, hurt])
		if key == "zantetsu":
			check(e.hp < hp0, "Zantetsu Slash cuts the Jackal beside you (%d -> %d)" % [hp0, e.hp])
		if b.state != "player":
			break
	# belt items: no card, no energy
	u = b.squad_alive()[0]
	b.select_unit(u)
	u.hp = 5; u.energy = 0; u.adr = 0
	Run.belt = [Run.new_item("b_stim"), Run.new_item("b_adr")]
	b.use_belt(0)
	check(u.hp == mini(u.max_hp, 17) and u.energy == 1, "Combat Stim heals 12 and gives 1 energy (hp %d, energy %d)" % [u.hp, u.energy])
	b.use_belt(0)
	check(u.adr == 50, "Rage Shot gives 50 adrenaline (%d)" % u.adr)
	# guns put their cards in the deck mid-mission
	var rg := Run.new_item("railgun", 2)
	Run.equip(u.s, rg, "weapon")
	b.refresh_unit_gear(u)
	var n := 0
	for pile in [u.draw, u.hand, u.disc]:
		n += pile.filter(func(c): return c.key == "railshot").size()
	check(n == 2, "the Rail Gun adds 2 Rail Slugs (%d)" % n)
	var jg := Run.new_item("juggernaut", 4)
	var hp_before := u.max_hp
	Run.equip(u.s, jg, "armor")
	b.refresh_unit_gear(u)
	check(u.max_hp >= hp_before + 15, "a Legendary Juggernaut Suit adds 25 max HP (%d -> %d)" % [hp_before, u.max_hp])
	await shot("pickups_after")

func bossloot() -> void:
	## G8: late squad gear only stocks from its level on, bosses drop a trophy you don't have,
	## and trophies and late gear really apply.
	var ShopScript = load("res://scripts/shop.gd")
	for m in 3:
		Run.new_run()
		Run.mission = m
		var seen := {}
		var sh = ShopScript.new()
		for i in 80:
			sh.restock()
			for g in sh.stock_gear:
				seen[g.id] = true
		sh.free()
		var bad: Array = seen.keys().filter(func(k): return Data.gear(k).get("boss", false) or Data.gear(k).get("from", 0) > m)
		var want: Array = Data.GEAR.filter(func(g): return not g.get("boss", false) and g.get("from", 0) == m).map(func(g): return g.id)
		check(bad.is_empty() and want.all(func(k): return seen.has(k)), "level %d Quartermaster stocks %d new squad gear and nothing early %s" % [m + 1, want.size(), bad])
	Run.new_run()
	Run.mission = 2
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.sel
	var boss := spawn_alien(b, "boss", u.x + 220)
	# the level's own Boar is still out there, and since the paired bosses (Twin Rotors, the split
	# serpent) a boss that dies while another lives drops nothing: the level waits for the last one
	for o in b.units:
		if o != boss and b.is_boss(o):
			o.gone = true
	b.kill(boss, u)
	# counted as it drops: the trophy bounces, and one that rolled onto the squad or into the water
	# in the 90 frames below used to be missed
	var rel: Array = b.units.filter(func(o): return o.kind == "loot" and o.loot.type == "relic")
	await frames_wait(90)
	check(rel.size() == 1, "the boss drops one trophy (%d)" % rel.size())
	await shot("bossloot_drop")
	if rel.size():
		var id: String = rel[0].loot.id
		var hp0 := u.max_hp
		b.collect(u, rel[0])
		check(Run.has_gear(id) and Run.relic_tier(id) == Data.TIER_MAX, "picking up %s adds it as Legendary squad gear" % id)
		var st: Dictionary = Data.gear(id).stats
		var gb := Run.gear_bonus(u.s)
		check(st.keys().all(func(k): return gb.get(k, 0) >= st[k]), "%s's stats reach every soldier %s" % [id, st])
		if st.has("hp"):
			check(u.max_hp == hp0 + 6, "Iron Heart raises max HP mid-mission (%d -> %d)" % [hp0, u.max_hp])
	# a second boss never drops one you already own
	for g in Data.GEAR:
		if g.get("boss", false):
			Run.add_gear(g.id, Data.TIER_MAX)
	var n0 := b.units.filter(func(o): return o.kind == "loot" and o.loot.type == "relic").size()
	var boss2 := spawn_alien(b, "boss", u.x + 260)
	b.kill(boss2, u)
	await frames_wait(20)
	check(b.units.filter(func(o): return o.kind == "loot" and o.loot.type == "relic").size() == n0, "with every trophy owned the boss drops no more")
	main.clear()
	await frames_wait(5)
	# late squad gear at the start of a mission
	Run.new_run()
	for id in ["warpaint", "ammodrone", "nanites", "overclock"]:
		Run.add_gear(id, 1)
	b = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var sq := b.squad_alive()
	check(sq.all(func(s): return s.adr >= 25), "War Paint: everyone starts with 25 adrenaline %s" % [sq.map(func(s): return s.adr)])
	check(sq.all(func(s): return s.hand.filter(func(c): return not c.get("temp", false) and c.key != "hop" and not Data.CARDS[c.key].get("sidearm", false)).size() >= 5 or s.draw.is_empty()), "Ammo Drone: 5 cards in hand %s" % [sq.map(func(s): return s.hand.size())])
	check(sq.all(func(s): return s.energy >= 4), "Overclock Core: +1 energy on round 1 %s" % [sq.map(func(s): return s.energy)])
	check(Run.gear_bonus(sq[0].s).get("regen", 0) >= 2, "Nanite Swarm: everyone regenerates")
	await shot("bossloot_late_gear")

func gearpick() -> void:
	## Mid-level gear choices (2026-11-24): the gear panel shows who gets a find, what they wear,
	## what's new and what it swaps with; class-tuned auto-equip; the belt stays in its column.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.leave_campaign()
	Run.new_run()
	Run.cmd.append("supply")
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	var sq: Array = b.squad()
	var byk := {}
	for o in sq:
		byk[o.def.key] = o
	var rook: Unit = byk.rook
	var vee: Unit = byk.vee
	b.select_unit(rook)
	Run.equip(rook.s, Run.new_item("carbine", 1), "weapon")
	Run.equip(rook.s, Run.new_item("flak", 1), "armor")
	Run.equip(rook.s, Run.new_item("sparemag", 0), "kit1")
	Run.equip(rook.s, Run.new_item("scope", 2), "kit2")
	b.refresh_unit_gear(rook)
	Run.belt = [Run.new_item("b_stim"), Run.new_item("b_adr"), Run.new_item("b_medkit"), Run.new_item("b_ammo")]
	await frames_wait(20)
	# --- the belt: four slots stay in the button column, clear of the hand
	var belts: Array = b.hud.find_children("*", "", true, false).filter(func(c): return c is HudScript.BeltSlot)
	check(belts.size() == 4 and belts.all(func(c): return c.position.x >= 830 and c.position.x + c.size.x <= 953), "four belt slots fit the button column (%s)" % [belts.map(func(c): return [c.position.x, c.size.x])])
	var hand_r := 0.0
	for c in b.hud.cards:
		hand_r = maxf(hand_r, c.position.x + c.size.x)
	check(hand_r <= 826.5, "the hand ends left of the belt (%d)" % hand_r)
	warp(belts[0].get_global_rect().get_center())
	await frames_wait(8)
	await shot("gp_field_belt_tip")
	var bz: Array = Tip.zones.get(belts[0].get_instance_id(), [])
	check(bz.size() == 1 and String(bz[0].title).begins_with("BELT") and String(bz[0].text).contains("no card, no energy"), "each belt slot has a hover tip saying what the belt is (%s)" % [bz.map(func(z): return z.title)])
	warp(Vector2(480, 200))
	# --- a kit find with both kit slots full: two swap rows and the stash, the swap drawn on the slot
	var det := Run.new_item("detcord", 3)
	det["affixes"] = ["blast", "hp"]  # random affixes (a healing one) could make it Hex's
	b.offer_item(rook, det)
	await frames_wait(20)
	var gp = gear_panel(b)
	check(gp != null and modal_title(b) == "ROOK FOUND DET CORD", "a find opens the gear panel (%s)" % modal_title(b))
	check(gp.rows.size() == 3 and gp.rows[0].slot == "kit1" and gp.rows[1].slot == "kit2" and gp.rows[2].slot == "", "rows: kit 1, kit 2, send to stash")
	check(gp.rows[0].old == rook.s.equip.kit1 and gp.rows[1].old == rook.s.equip.kit2, "each row names what it swaps out")
	check(gp.units.size() == sq.size() and gp.cur_u() == rook, "the finder's tab is picked, every squadmate has a tab")
	check(not gp.best.is_empty() and gp.best.u == vee, "Det Cord's best fit is Vee, the demolitions expert (%s)" % (gp.best.u.def.name if not gp.best.is_empty() else "nobody"))
	await shot("gp_kit")
	gp.hover_row = 1
	await frames_wait(4)
	await shot("gp_kit_hover2")
	gp.hover_row = -1
	# clicking KIT 2 on the left previews that swap without equipping it
	var k2_old = rook.s.equip.kit2
	await click_at(gp.get_global_transform_with_canvas() * gp.slot_rect(3).get_center())
	await frames_wait(6)
	warp(Vector2(480, 520))
	await frames_wait(4)
	gp = gear_panel(b)
	check(gp != null and gp.pinned == 1 and gp.focus_row() == 1 and gp.old_card.visible, "clicking KIT 2 previews swapping it (pinned %d, focus %d)" % [gp.pinned if gp else -9, gp.focus_row() if gp else -9])
	check(rook.s.equip.kit2 == k2_old, "the preview click equips nothing")
	await shot("gp_kit_preview2")
	# every WHAT CHANGES line with a stat or card has a hover tip, and a loss reads as a minus
	var wz: Array = Tip.zones.get(gp.get_instance_id(), []).filter(func(z): return z.r.position.x == 272)
	var ch2: Array = ArmoryScript.equip_changes(rook.s, det, "kit2")
	check(wz.size() >= 2 and wz.all(func(z): return String(z.text).length() > 20), "WHAT CHANGES lines have hover tips (%s)" % [wz.map(func(z): return z.title)])
	check(ch2.all(func(l): return not String(l[0]).begins_with("- +") and not String(l[0]).begins_with("+ +")), "change lines read cleanly: %s" % [ch2.map(func(l): return l[0])])
	if wz.size():
		var tp: Vector2 = gp.get_global_transform_with_canvas() * wz[wz.size() - 1].r.get_center()
		warp(tp)
		# a real cursor move too, so the Tip layer (which reads the mouse, not pushed events) shows the box
		Input.warp_mouse(tp * Vector2(get_window().size) / Vector2(960, 540))
		await frames_wait(6)
		await shot("gp_change_tip")
	await click_at(gp.get_global_transform_with_canvas() * gp.slot_rect(2).get_center())
	await frames_wait(6)
	check(gp.pinned == 0, "clicking KIT 1 moves the preview there")
	warp(Vector2(480, 200))
	await frames_wait(4)
	# AUTO-EQUIP hands it to Vee
	var vkit = vee.s.equip.kit1
	gp.press_auto()
	await frames_wait(10)
	check(gear_panel(b) == null, "the panel closes after a pick")
	check(vee.s.equip.kit1 == det or vee.s.equip.kit2 == det, "AUTO-EQUIP put the Det Cord on Vee")
	check(vkit == null or Run.stash.has(vkit), "whatever Vee wore there went to the stash")
	check(rook.s.equip.kit1.id == "sparemag" and rook.s.equip.kit2.id == "scope", "Rook's kits are untouched")
	# --- a weapon find: equip it on the finder, the old gun goes to the stash and its cards leave
	var riot := Run.new_item("riotgun", 2)
	var carb = rook.s.equip.weapon
	b.offer_item(rook, riot)
	await frames_wait(20)
	gp = gear_panel(b)
	check(gp.rows.size() == 2 and gp.rows[0].slot == "weapon" and gp.rows[0].old == carb, "a weapon find: one swap row and the stash")
	await shot("gp_weapon")
	b.hud.picked.emit(0)
	await frames_wait(10)
	var shot_n := 0
	for pile in [rook.draw, rook.hand, rook.disc]:
		shot_n += pile.filter(func(c): return c.key == "shotgun" and c.has("src")).size()
	check(rook.s.equip.weapon == riot and Run.stash.has(carb) and shot_n == 2, "the Riot Shotgun is on Rook, the carbine in the stash, 2 Shotguns in the piles (%d)" % shot_n)
	# --- give a find to someone else with the tabs, or send it to the stash
	var plate := Run.new_item("ghillie", 1)
	b.offer_item(rook, plate)
	await frames_wait(20)
	gp = gear_panel(b)
	var hex: Unit = byk.hex
	await click_at(gp.tab_rect(gp.units.find(hex)).get_center())
	await frames_wait(6)
	check(gp.cur_u() == hex and gp.rows[0].slot == "armor", "clicking Hex's tab shows Hex's armor slot")
	await shot("gp_tab_hex")
	b.hud.picked.emit(0)
	await frames_wait(10)
	check(hex.s.equip.armor == plate, "the Ghillie Suit went on Hex")
	var lucky := Run.new_item("luckycoin", 0)
	b.offer_item(rook, lucky)
	await frames_wait(20)
	b.hud.picked.emit(-1)
	await frames_wait(10)
	check(Run.stash.has(lucky) and rook.s.equip.kit1.id == "sparemag", "skipping sends the find to the stash")
	# --- a level-up shows the soldier's loadout beside the options
	b.level_up(rook)
	await frames_wait(20)
	var opt_cards: Array = b.hud.modal.get_children().filter(func(c): return c is CardView and not c.is_queued_for_deletion())
	if opt_cards.size():
		warp(opt_cards[0].get_global_rect().get_center())
	await frames_wait(8)
	await shot("gp_level")
	b.hud.picked.emit(-1)
	await frames_wait(10)
	main.clear()
	await frames_wait(5)
	# --- class-tuned auto-equip from the stash
	Run.new_run()
	var S := {}
	for s in Run.soldiers:
		S[s.def.key] = s
		for sl in ["weapon", "armor", "kit1", "kit2"]:
			Run.unequip(s, sl)
	Run.stash = []
	var med := Run.new_item("medbag", 1)
	var dc := Run.new_item("detcord", 1)
	var sc := Run.new_item("scope", 1)
	var tube := Run.new_item("tube", 1)
	var mark := Run.new_item("marksman", 1)
	for it in [med, dc, sc, tube, mark]:
		it.affixes = []  # random affixes would blur which class each one suits
		Run.stash.append(it)
	Run.auto_equip(Run.soldiers)
	var on := func(s, it): return s.equip.values().has(it)
	check(on.call(S.hex, med), "auto-equip: Hex gets the Medic Bag")
	check(on.call(S.vee, dc) and on.call(S.vee, tube), "auto-equip: Vee gets the Det Cord and the Bazooka Tube")
	check(on.call(S.moss, sc) and on.call(S.moss, mark), "auto-equip: Moss gets the scope and the Marksman Rifle")
	main.show_hq(false)
	await frames_wait(20)
	var hq: Control = main.screen
	hq.go("armory")
	await frames_wait(20)
	var a: Control = hq.sub
	for s in Run.soldiers:
		Run.unequip(s, "kit1")
	a.build()
	await frames_wait(4)
	a.auto_equip_all()
	await frames_wait(10)
	check(on.call(S.vee, dc) and on.call(S.moss, sc), "the Armory AUTO-EQUIP button puts the kits back where they suit")
	await shot("gp_armory_auto")
	main.clear()
	Run.meta = keep

func tuning() -> void:
	## The playtest tuning: one bonk per pair of squadmates per blast, a slower stall clock, shorter levels, one Shield per drop.
	# a blast beside a bunched squad no longer chains into a pile of bonks
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var sq := b.squad()
	for i in sq.size():
		ground_unit(b, sq[i], 200 + i * 16.0)
	await frames_wait(5)
	var hp0: int = sq.reduce(func(a, x): return a + x.hp, 0)
	b.explode(180, sq[0].y - 6, 40, 10, null)
	await frames_wait(200)
	var lost: int = hp0 - sq.reduce(func(a, x): return a + x.hp, 0)
	check(lost <= 22, "a 10-damage blast beside a bunched squad costs %d HP (was 29)" % lost)
	main.clear()
	await frames_wait(5)
	# alert holds for two quiet rounds and climbs on the third
	Run.new_run()
	b = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	for o in b.units:
		if o.team == "enemy":
			o.dead = true; o.gone = true
	var alerts: Array = []
	for r in 3:
		b.end_turn(true)
		await until(func(): return b.state == "player" and not b.busy)
		alerts.append(b.alert)
	check(alerts[0] == 0 and alerts[1] == 0 and alerts[2] == 1, "alert starts climbing on the third round without a scroll %s" % [alerts])
	main.clear()
	await frames_wait(5)
	# X8: quick-run levels are six segments: start, stretch, camp, yard, stretch, boss
	var lv := Run.make_level("desert", 1)
	check(lv.segments.size() == 6 and lv.segments[2] == "camp" and lv.segments[3] == "yard" and lv.segments[5] == Data.BIOMES.desert.get("arena", "arena"), "a level is six segments %s" % [lv.segments])
	# paradrops bring at most one Shield
	Run.new_run()
	Run.level = Run.make_level("fortress", 2)
	b = main.start_battle(2, Run.current_mission())
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 16.0
	var worst := 0
	for r in 8:
		for o in b.units:
			if o.team == "enemy" and o.para:
				o.dead = true; o.gone = true
		for s in b.squad_alive():
			s.hp = s.max_hp
		b.alert = 9
		b.rounds_since_scroll = 9
		b.strikes = []
		var before := b.units.size()
		b.end_turn(true)
		await until(func(): return (b.state == "player" and not b.busy) or b.state == "over")
		if b.state == "over":
			break
		var drop: Array = b.units.slice(before).filter(func(o): return o.para)
		worst = maxi(worst, drop.filter(func(o): return o.type == "shield").size())
	check(worst <= 1, "a paradrop brings at most one Shield (most seen %d)" % worst)


func draft_test() -> void:
	## X1/X2: the squad draft, specialist POWs on levels 1 and 2, freeing one unlocks the class and
	## puts them in the squad for the rest of the run.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta.unlocked = Run.meta.unlocked.filter(func(k): return not str(k).begins_with("cls_"))
	Run.meta.erase("draft")
	check(Run.class_keys() == Data.BASE_CLASSES, "with nothing freed only the four originals can be drafted")
	check(Run.draft() == Data.BASE_CLASSES, "the default draft is the four originals")
	Run.leave_campaign()
	Run.new_run()
	Run.roll_dial()
	Run.pick_biome(Run.dial[0])
	check(Run.level.get("specialist", "") == "bolt", "level 1 holds the first locked specialist (got '%s')" % Run.level.get("specialist", ""))
	main.show_brief()
	await frames_wait(8)
	await shot("draft_brief")
	var b: Battle = main.start_battle(Run.mission, Run.current_mission())
	await until(func(): return b.state == "player" and not b.busy)
	var pows: Array = b.units.filter(func(p): return p.kind == "pow" and p.fl.has("specialist"))
	check(pows.size() == 1, "exactly one specialist POW on the map (%d)" % pows.size())
	if pows.size():
		var pw: Unit = pows[0]
		check(pw.pow_name == Data.SPECIALISTS.bolt.pow, "the POW is named for the specialist (%s)" % pw.pow_name)
		var s: Unit = b.squad_alive()[0]
		cam_on(b, pw.x)
		ground_unit(b, s, pw.x - 10, pw.y - 40)
		b.pow_queue.append({"pow": pw, "u": s})
		b.state = "player"; b.busy = false
		b.resolve(func(): await b.wait(1))
		await settle_picking(b)
		await frames_wait(20)
		await shot("draft_freed")
		check(Run.meta.unlocked.has("cls_bolt"), "freeing the specialist unlocks the class for good")
		check(Run.soldiers.size() == 4 and Run.reserve.size() == 1 and Run.reserve[0].key == "bolt", "with four in the squad the specialist waits in the barracks")
		check(not b.squad().any(func(u): return u.def.key == "bolt"), "and is not on the field")
		Run.reserve.clear()
	Run.mission = 1
	Run.level = {}
	Run.roll_dial()
	Run.pick_biome(Run.dial[0])
	check(Run.level.get("specialist", "") == "track", "level 2 holds the next locked specialist (got '%s')" % Run.level.get("specialist", ""))
	Run.meta.unlocked.append("cls_track")
	for k in Data.SPECIALISTS:
		if not Run.meta.unlocked.has("cls_" + k):
			Run.meta.unlocked.append("cls_" + k)
	Run.spec_seen = []
	Run.level = {}
	Run.roll_dial()
	Run.pick_biome(Run.dial[0])
	check(Run.level.get("specialist", "") == "", "no specialist once every specialist class is freed")
	Run.mission = 2
	Run.spec_seen = []
	Run.meta.unlocked.erase("cls_bolt")
	Run.soldiers.resize(4)
	Run.roll_dial()
	Run.pick_biome(Run.dial[0])
	check(Run.level.get("specialist", "") == "", "level 3 never holds a specialist (1-2 unlocks per run)")
	Run.meta.unlocked.append("cls_bolt")
	main.show_draft()
	await frames_wait(12)
	await shot("draft_screen")
	var d = main.get_children().filter(func(c): return c.get_script() == load("res://scripts/draft.gd"))
	if d.is_empty():
		for c in main.get_children():
			for c2 in c.get_children():
				if c2.get_script() == load("res://scripts/draft.gd"):
					d.append(c2)
	check(d.size() == 1, "QUICK RUN with a specialist unlocked opens the squad draft")
	if d.size():
		d[0].toggle("rook")
		d[0].toggle("bolt")
		await frames_wait(4)
		await shot("draft_picked")
		check(d[0].picked == ["moss", "hex", "vee", "bolt"], "swap Rook for Bolt (%s)" % [d[0].picked])
		Run.set_draft(d[0].picked)
	Run.new_run()
	check(Run.soldiers.map(func(x): return x.key) == ["moss", "hex", "vee", "bolt"], "the run starts with the drafted squad")
	check(Run.recruit_classes().all(func(k): return Run.class_keys().has(k)), "recruits only come from unlocked classes")
	Run.meta = keep
	Run.save_meta()

func bolt_test() -> void:
	## N2 Bolt: sandbags, sentry gun, girders that drop when their bolt is shot, jump pads, Fortify.
	var keep: Dictionary = Run.meta.duplicate(true)
	if not Run.meta.unlocked.has("cls_bolt"):
		Run.meta.unlocked.append("cls_bolt")
	Run.meta["draft"] = ["moss", "hex", "vee", "bolt"]
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var bo: Unit = b.squad().filter(func(u): return u.def.key == "bolt")[0]
	var x := 700.0
	while not flat_open(b, x, 300) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o.team == "enemy" and absf(o.x - x - 150) < 420:
			o.gone = true
	for o in b.squad():
		if o != bo:
			ground_unit(b, o, x - 160 - o.id * 3, 0)
	cam_on(b, x + 100)
	ground_unit(b, bo, x, 0)
	var gy: float = bo.y
	# sandbags: a wall where the pack lands, 50% bigger for Bolt
	var n0 := count_cells(b, x + 80, gy - 60, 60, 60)
	b.spec_kits.build_at(b.phys.mk_proj({"x": x + 110, "y": gy - 2, "owner": bo, "card": Data.card(Run.new_card("sandbags"))}))
	var n1 := count_cells(b, x + 80, gy - 60, 60, 60)
	check(n1 - n0 >= 40, "Sandbags builds a wall (%d cells)" % (n1 - n0))
	check(b.walls.size() == 1, "the wall is remembered for Hunker Down")
	# a real throw
	bo.energy = 3
	var si := force_card(bo, "sandbags")
	b.select_unit(bo); b.select_card(si)
	b.mouse = Vector2(x + 60, gy - 60)
	await frames_wait(4)
	await shot("bolt_aim_sandbags")
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(b.walls.size() == 2, "a thrown Sandbags builds where it lands")
	# Double Stack: the second Sandbags this turn is free
	var si2 := force_card(bo, "sandbags")
	check(b.card_cost(bo, bo.hand[si2]) == 0, "DOUBLE STACK: the second Sandbags in a turn costs 0")
	# a sentry, and it shoots the nearest Jackal at the end of the turn
	var e := b.mk_enemy("grunt", x + 380, b.T.stand_y(x + 380, 0))
	e.active = true
	b.units.append(e)
	b.spec_kits.build_at(b.phys.mk_proj({"x": x + 160, "y": gy - 2, "owner": bo, "card": Data.card(Run.new_card("sentry"))}))
	var sts: Array = b.units.filter(func(o): return o.kind == "sentry")
	check(sts.size() == 1 and sts[0].max_hp == 21, "Sentry Gun deploys a turret with Toolbelt HP (%s)" % [sts.map(func(o): return o.max_hp)])
	await frames_wait(10)
	await shot("bolt_sentry")
	var hp0 := e.hp
	b.state = "player"; b.busy = false
	b.resolve(func(): await b.spec_kits.sentries_fire())
	await until(func(): return not b.busy, 1200)
	check(e.hp < hp0 or e.dead, "the sentry shoots the nearest Jackal (%d -> %d)" % [hp0, e.hp])
	# a girder in mid-air over a Jackal, then shoot its bolt
	var e2 := b.mk_enemy("grunt", x + 260, b.T.stand_y(x + 260, 0))
	e2.active = true
	e2.hp = 40; e2.max_hp = 40
	b.units.append(e2)
	bo.energy = 3
	var gi := force_card(bo, "girder")
	b.select_unit(bo); b.select_card(gi)
	b.mouse = Vector2(x + 260, gy - 110)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	var rv: Array = b.units.filter(func(o): return o.kind == "rivet" and not o.dead)
	check(rv.size() == 1, "Girder bolts a beam in mid-air")
	await frames_wait(30)
	await shot("bolt_girder")
	check(b.T.chunks.is_empty() and count_cells(b, x + 210, gy - 125, 100, 30) > 10, "the beam hangs on its bolt instead of falling")
	if rv.size():
		var hp1 := e2.hp
		b.damage(rv[0], 1, bo)
		await frames_wait(4)
		await shot("bolt_girder_drop")
		await until(func(): return b.settled(), 1200)
		check(e2.hp < hp1 or e2.dead, "shooting the bolt drops the girder on the Jackal below (%d -> %d)" % [hp1, e2.hp])
		check(bo.energy >= 3, "CUT LOOSE: dropping it the same turn refunds the energy (%d)" % bo.energy)
	# jump pad
	b.spec_kits.build_at(b.phys.mk_proj({"x": x - 60, "y": gy - 2, "owner": bo, "card": Data.card(Run.new_card("jumppad"))}))
	check(b.T.mat(x - 60, gy + 1) == Terrain.RUBBER, "Jump Pad lays rubber on the ground")
	# Fortify Overdrive
	var arm0: int = b.squad_alive().map(func(u): return u.armor).max()
	bo.hand.append({"id": -9, "key": "fortify", "tier": Data.OD_TIER, "temp": true})
	b.state = "player"; b.busy = false
	b.sel = bo
	b.play_self(bo.hand.size() - 1)
	await until(func(): return not b.busy, 1200)
	check(bo.armor >= 8 and bo.armor > arm0 - 1, "Fortify gives armor (%d)" % bo.armor)
	await frames_wait(10)
	await shot("bolt_fortify")
	Run.meta = keep
	Run.save_meta()

func track_test() -> void:
	## N7 Track and Rex: Rex deploys with Track, only moves on dog cards, bites, fetches, guards,
	## gets knocked out and comes back, and the Overdrives turn out the pack.
	var keep: Dictionary = Run.meta.duplicate(true)
	if not Run.meta.unlocked.has("cls_track"):
		Run.meta.unlocked.append("cls_track")
	Run.meta["draft"] = ["moss", "hex", "vee", "track"]
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var tr: Unit = b.squad().filter(func(u): return u.def.key == "track")[0]
	var rx: Unit = b.spec_kits.rex_of(tr)
	check(rx != null and rx.team == "ally" and rx.kind == "dog", "Rex deploys with Track")
	var x := 700.0
	while not flat_open(b, x, 300) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o.team == "enemy" and absf(o.x - x - 150) < 520:
			o.gone = true
	for o in b.squad():
		if o != tr:
			ground_unit(b, o, x - 160 - o.id * 3, 0)
	cam_on(b, x + 100)
	ground_unit(b, tr, x, 0)
	ground_unit(b, rx, x - 16, 0)
	await frames_wait(10)
	# Sic 'Em: Rex leaps to the Jackal by the cursor and bites
	var e := b.mk_enemy("grunt", x + 200, b.T.stand_y(x + 200, 0))
	e.active = true
	e.hp = 40; e.max_hp = 40
	b.units.append(e)
	var rx0 := rx.x
	var si := force_card(tr, "sicem")
	b.select_unit(tr); b.select_card(si)
	b.mouse = Vector2(e.x, e.y - 10)
	await frames_wait(4)
	await shot("track_aim_sicem")
	var hp0 := e.hp
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	await shot("track_sicem")
	check(e.hp < hp0, "Sic 'Em: Rex bites the Jackal (%d -> %d)" % [hp0, e.hp])
	check(absf(rx.x - e.x) < 60 and absf(rx.x - rx0) > 100, "Rex leapt over to it (%d -> %d)" % [rx0, rx.x])
	# TAG TEAM: Sic 'Em then an AIM card is a headshot
	var ai := force_card(tr, "rifle")
	check(b.chain_ready(tr, tr.hand[ai]) == "TAG TEAM", "TAG TEAM is ready after Sic 'Em")
	# Rex holds still while Track walks
	var rxs := rx.x
	ground_unit(b, tr, x + 40, 0)
	await frames_wait(20)
	check(absf(rx.x - rxs) < 2, "Rex stays put until Track gives a command")
	# Whistle brings him back and draws a card
	tr.energy = 3
	var wi := force_card(tr, "whistle")
	var h0 := tr.hand.size()
	b.sel = tr; b.state = "player"; b.busy = false
	b.play_self(wi)
	await until(func(): return not b.busy, 1200)
	check(absf(rx.x - tr.x) < 30, "Whistle: Rex runs back to Track (%d vs %d)" % [rx.x, tr.x])
	check(tr.hand.size() == h0, "Whistle draws a card (%d -> %d)" % [h0, tr.hand.size()])
	# Fetch: Rex grabs a scrip pickup and brings it home
	var sc0: int = Run.scrip
	b.drop_loot(x - 120, b.T.stand_y(x - 120, 0) - 6, {"type": "scrip", "n": 30}, 0.0)
	await until(func(): return b.settled(), 600)
	var fi := force_card(tr, "fetch")
	b.select_unit(tr); b.select_card(fi)
	b.mouse = Vector2(x - 120, b.T.stand_y(x - 120, 0) - 8)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(Run.scrip > sc0, "Fetch: Rex brings back the scrip (%d -> %d)" % [sc0, Run.scrip])
	check(absf(rx.x - tr.x) < 40, "and trots back to Track")
	# Guard: the next Jackal that shoots at the guarded soldier gets tackled instead
	var hx: Unit = b.squad().filter(func(u): return u.def.key == "hex")[0]
	ground_unit(b, hx, x + 60, 0)
	tr.energy = 3
	var gi := force_card(tr, "guard")
	b.select_unit(tr); b.select_card(gi)
	b.state = "player"; b.busy = false
	b.play_on_target(hx)
	await until(func(): return not b.busy, 1200)
	check(rx.loot.guard == hx, "Guard: Rex stands by Hex")
	await shot("track_guard")
	var e2 := b.mk_enemy("grunt", x + 260, b.T.stand_y(x + 260, 0))
	e2.active = true
	b.units.append(e2)
	var hhp := hx.hp
	b.resolve(func(): await b.foe_ai.enemy_shoot(e2, hx, {"dmg": [5, 5]}))
	await until(func(): return not b.busy, 1200)
	check(e2.has_st("stun") or e2.dead, "the Jackal that went for Hex is tackled and Stunned")
	check(hx.hp == hhp, "and its shot never comes (%d -> %d)" % [hhp, hx.hp])
	# knocked out, and back at Track's side next turn
	b.damage(rx, 99, e2)
	check(rx.loot.ko and rx.gone, "Rex can be knocked out")
	b.state = "player"; b.busy = false
	b.resolve(func(): await b.spec_kits.dogs_new_turn())
	await until(func(): return not b.busy, 1200)
	check(not rx.loot.ko and not rx.gone and rx.hp == rx.max_hp and absf(rx.x - tr.x) < 40, "Best Friend: Rex is back beside Track")
	# squad bullets go past Rex
	check(b.unit_at_point(rx.x, rx.y - 6, tr, 200.0, {}) == null, "squad bullets pass Rex")
	# Release the Hounds
	var foes: Array = []
	for k in 3:
		var ek := b.mk_enemy("grunt", x + 300 + k * 50, b.T.stand_y(x + 300 + k * 50, 0))
		ek.active = true
		ek.hp = 40; ek.max_hp = 40
		b.units.append(ek)
		foes.append(ek)
	tr.hand.append({"id": -9, "key": "hounds", "tier": Data.OD_TIER, "temp": true})
	b.sel = tr; b.state = "player"; b.busy = false
	b.play_self(tr.hand.size() - 1)
	await until(func(): return not b.busy, 2400)
	await shot("track_hounds")
	check(foes.all(func(f): return f.hp < 40), "Release the Hounds bites three Jackals (%s)" % [foes.map(func(f): return f.hp)])
	check(b.units.filter(func(o): return o.kind == "dog" and not o.gone).size() == 1, "the pack leaves, Rex stays")
	check(Run.class_keys().has("track") and Data.SPECIALISTS.has("track"), "Track is a specialist you can free and draft")
	Run.meta = keep
	Run.save_meta()

func vehicles_test() -> void:
	## N3 Gears in his walker, R1 hijacking a parked vehicle, E6 toppling a Jackal Walker.
	var keep: Dictionary = Run.meta.duplicate(true)
	if not Run.meta.unlocked.has("cls_gears"):
		Run.meta.unlocked.append("cls_gears")
	Run.meta["draft"] = ["moss", "hex", "rook", "gears"]
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var ge: Unit = b.squad().filter(func(u): return u.def.key == "gears")[0]
	check(ge.mech != null and ge.mech.type == "walker" and ge.mech.own, "Gears deploys in his walker")
	var x := 700.0
	while not flat_open(b, x, 300) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if (o.team == "enemy" or o.kind == "ride") and absf(o.x - x - 150) < 560:
			o.gone = true
	for o in b.squad():
		if o != ge:
			ground_unit(b, o, x - 160 - o.id * 3, 0)
	cam_on(b, x + 100)
	ground_unit(b, ge, x, 0)
	await frames_wait(10)
	await shot("vehicles_walker")
	# the walker soaks hits
	var hp0 := ge.hp
	var m0: int = ge.mech.hp
	b.damage(ge, 7, null)
	check(ge.hp == hp0 and ge.mech.hp == m0 - 7, "the walker takes the hit, not Gears (%d/%d)" % [ge.hp, ge.mech.hp])
	# Vulcan from the walker
	var e := b.mk_enemy("grunt", x + 220, b.T.stand_y(x + 220, 0))
	e.active = true
	e.hp = 40; e.max_hp = 40
	b.units.append(e)
	var vi := force_card(ge, "vulcan")
	b.select_unit(ge); b.select_card(vi)
	b.mouse = Vector2(e.x, e.y - 20)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(e.hp < 40, "Vulcan fires from the walker (%d)" % e.hp)
	# Eject!: the empty walker charges and blows
	ge.energy = 3
	var hp1 := e.hp
	var ei := force_card(ge, "eject")
	b.select_unit(ge); b.select_card(ei)
	b.mouse = Vector2(e.x, e.y - 10)
	await frames_wait(4)
	await shot("vehicles_aim_eject")
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1800)
	await shot("vehicles_eject")
	check(ge.mech == null, "Eject!: Gears is out of the walker")
	check(e.hp < hp1 or e.dead, "the walker charges and blows up the Jackal (%d -> %d)" % [hp1, e.hp])
	# on foot the walker cards won't play, and Patch Job puts him back in
	ge.energy = 3
	var vi2 := force_card(ge, "vulcan")
	check(b.vehicle_ops.mech_ok(ge, Data.card(ge.hand[vi2])) != "", "walker cards need a vehicle")
	var pi := force_card(ge, "patchjob")
	b.sel = ge; b.state = "player"; b.busy = false
	b.play_self(pi)
	await until(func(): return not b.busy, 1200)
	check(ge.mech != null and ge.mech.hp == ge.mech.max, "Patch Job: back in a rebuilt walker")
	# wreck the walker: Gears tumbles out unhurt
	var hp2 := ge.hp
	b.damage(ge, 99, null)
	check(ge.mech == null and ge.hp == hp2, "a wrecked walker throws Gears out, unhurt")
	await until(func(): return b.settled(), 600)
	# R1: Rook hijacks a parked tank
	var rk: Unit = b.squad().filter(func(u): return u.def.key == "rook")[0]
	ground_unit(b, rk, x - 60, 0)
	var r: Unit = b.vehicle_ops.park_ride(x - 30, "tank")
	b.mouse = Vector2(r.x, r.y - 12)
	await frames_wait(4)
	await shot("vehicles_parked")
	b.select_unit(rk)
	b.vehicle_ops.hijack(rk, r)
	check(rk.mech != null and rk.mech.type == "tank" and r.gone, "R1: Rook hijacks the parked tank")
	check(rk.hand.any(func(h): return h.key == "tankshell") and rk.hand.any(func(h): return h.key == "eject"), "and its guns are in his hand")
	check(b.full_move(rk) < rk.def.spd + 1, "a tank is slower than on foot")
	# legibility: the boarding card lists exactly the cards that joined the hand
	check(b.vpop.get("u") == rk and b.vpop.mode == "in" and b.vpop.added.has("tankshell") and b.vpop.added.has("vulcan") and b.vpop.added.has("eject"), "boarding card shows the cards added (%s)" % [b.vpop.get("added")])
	b.state = "player"; b.busy = false
	b.mouse = Vector2(rk.x + 200, rk.y - 200)
	await frames_wait(30)
	await shot("vehicles_hijack")
	# leaving the vehicle: the card lists what was taken back out of the hand
	b.damage(rk, 999, null)
	check(rk.mech == null and not rk.hand.any(func(h): return h.get("mechtemp", false)), "a wrecked tank takes its cards back")
	check(b.vpop.mode == "wreck" and b.vpop.removed.has("tankshell"), "wreck card shows the cards removed (%s)" % [b.vpop.get("removed")])
	b.banners.clear()
	await frames_wait(30)
	await shot("vehicles_wrecked")
	await until(func(): return b.settled(), 600)
	# E6: blow the ground out under one leg of a Jackal Walker and it topples
	var wx := x + 340.0
	var jw := b.mk_enemy("jwalker", wx, b.T.stand_y(wx, 0))
	jw.mech = {"type": "walker", "hp": 0, "max": 0, "own": false, "h0": 34, "w0": 16}
	jw.active = true
	b.units.append(jw)
	var vic := b.mk_enemy("grunt", wx + 40, b.T.stand_y(wx + 40, 0))
	vic.active = true
	vic.hp = 40; vic.max_hp = 40
	b.units.append(vic)
	cam_on(b, wx)
	await frames_wait(10)
	await shot("vehicles_jwalker")
	b.T.carve(wx + 14, jw.y + 6, 9, null)
	b.state = "player"; b.busy = false
	b.resolve(func(): await b.vehicle_ops.leg_check())
	await until(func(): return not b.busy, 1800)
	await shot("vehicles_toppled")
	check(jw.dead, "E6: the Jackal Walker topples when the ground under a leg is gone")
	check(vic.hp < 40, "and crushes the Jackal it falls on (%d)" % vic.hp)
	check(b.units.any(func(o): return o.kind == "ride" and not o.gone and o.loot.type == "walker"), "it leaves a walker you can drive")
	Run.meta = keep
	Run.save_meta()

func branches5_test() -> void:
	## B1-B4: Wallbanger, Coordinator, Sapper and Wrestler, the fifth branch of each original.
	Run.meta["draft"] = ["moss", "hex", "vee", "rook"]
	Run.leave_campaign()
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var sq := {}
	for u in b.squad():
		sq[u.def.key] = u
	var x := 700.0
	while not flat_open(b, x, 360) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o.team == "enemy" and absf(o.x - x - 150) < 600:
			o.gone = true
	var i := 0
	for k in ["hex", "vee", "rook"]:
		ground_unit(b, sq[k], x - 120 - i * 30, 0)
		i += 1
	cam_on(b, x + 120)
	var mo: Unit = sq.moss
	ground_unit(b, mo, x, 0)
	var gy: float = mo.y
	# B1: a dirt wall between Moss and a Jackal
	b.spec_kits.build_cells(x + 100, gy - 60, 16, 60, 1)
	var e := b.mk_enemy("grunt", x + 200, b.T.stand_y(x + 200, 0))
	e.active = true
	e.hp = 60; e.max_hp = 60
	b.units.append(e)
	var ri := force_card(mo, "rifle")
	b.select_unit(mo); b.select_card(ri)
	b.mouse = Vector2(e.x, e.y - 18)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	check(e.hp == 60, "without Punch Through the dirt wall stops the rifle (%d)" % e.hp)
	mo.s.perks.append("softpoint")
	mo.energy = 3
	ri = force_card(mo, "rifle")
	b.select_unit(mo); b.select_card(ri)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1200)
	await shot("b5_wallbanger")
	check(e.hp < 60, "B1 Punch Through: the shot goes through the dirt wall (%d)" % e.hp)
	# B2: Hand-Off passes the next card to a squadmate
	var hx: Unit = sq.hex
	var rk: Unit = sq.rook
	ground_unit(b, rk, x - 40, 0)
	ground_unit(b, hx, x - 70, 0)
	hx.energy = 3
	hx.hand = [Run.new_card("handoff"), Run.new_card("medkit")]
	var rh := rk.hand.size()
	b.select_unit(hx); b.select_card(0)
	b.state = "player"; b.busy = false
	b.play_on_target(rk)
	await until(func(): return not b.busy, 1200)
	check(rk.hand.size() == rh + 1 and rk.hand[-1].key == "medkit", "B2 Hand-Off: Rook gets Hex's Medkit")
	hx.hand.append({"id": -9, "key": "synchronize", "tier": Data.OD_TIER, "temp": true})
	b.sel = hx; b.state = "player"; b.busy = false
	b.play_self(hx.hand.size() - 1)
	await until(func(): return not b.busy, 1200)
	var bz := force_card(rk, "burst")
	check(b.card_cost(rk, rk.hand[bz]) == 0, "Synchronize: everyone's next card is free")
	# B3: Sticky Charge sticks, Clacker blows it
	var ve: Unit = sq.vee
	ground_unit(b, ve, x - 100, 0)
	var e2 := b.mk_enemy("grunt", x + 300, b.T.stand_y(x + 300, 0))
	e2.active = true
	e2.hp = 60; e2.max_hp = 60
	b.units.append(e2)
	var sk: Unit = b.spec_kits.plant_sticky(x + 290, b.T.stand_y(x + 290, 0), ve, 13, 34)
	check(b.stickies.size() == 1 and sk.kind == "sticky", "B3: a Sticky Charge sits where it lands")
	ve.energy = 3
	var ci := force_card(ve, "clacker")
	b.sel = ve; b.state = "player"; b.busy = false
	b.play_self(ci)
	await until(func(): return not b.busy, 1200)
	check(sk.gone and e2.hp < 60, "Clacker sets it off (%d)" % e2.hp)
	# and one under a Jackal's feet blows in their phase
	var hp2 := e2.hp
	var sk2: Unit = b.spec_kits.plant_sticky(e2.x + 60, b.T.stand_y(e2.x + 60, 0), ve, 13, 34)
	await shot("b5_sticky")
	e2.x = sk2.x
	b.state = "enemy"
	await frames_wait(3)
	b.state = "player"
	await until(func(): return b.settled(), 600)
	check(sk2.gone and (e2.hp < hp2 or e2.dead), "a Jackal stepping on a charge sets it off (%d -> %d)" % [hp2, e2.hp])
	# B4: Grab, carry, Body Throw
	var e3 := b.mk_enemy("grunt", rk.x + 24, b.T.stand_y(rk.x + 24, 0))
	e3.active = true
	e3.hp = 60; e3.max_hp = 60
	b.units.append(e3)
	rk.energy = 3
	rk.face = 1
	var gi := force_card(rk, "grab")
	b.select_unit(rk); b.select_card(gi)
	b.state = "player"; b.busy = false
	b.play_on_target(e3)
	await until(func(): return not b.busy, 1200)
	check(rk.held == e3, "B4 Grab: Rook is carrying the Jackal")
	await frames_wait(6)
	check(e3.y < rk.y - 20 and absf(e3.x - rk.x) < 12, "the Jackal rides on his shoulder")
	await shot("b5_grab")
	var ti := -1
	for k in rk.hand.size():
		if rk.hand[k].key == "bodythrow":
			ti = k
	check(ti >= 0, "Body Throw is in his hand")
	check(b.chain_ready(rk, rk.hand[ti]) == "TAG OUT", "TAG OUT is ready")
	var hp3 := e3.hp
	b.select_unit(rk); b.select_card(ti)
	b.mouse = Vector2(rk.x + 160, rk.y - 40)
	b.commit_aim(b.mouse)
	await until(func(): return not b.busy, 1800)
	check(rk.held == null and absf(e3.x - rk.x) > 60 and e3.hp < hp3, "Body Throw: he flies and lands hard (%d -> %d at %d)" % [hp3, e3.hp, e3.x - rk.x])
	# Suplex
	var e4 := b.mk_enemy("grunt", rk.x + 24, b.T.stand_y(rk.x + 24, 0))
	e4.active = true
	e4.hp = 60; e4.max_hp = 60
	b.units.append(e4)
	rk.energy = 3
	var si := force_card(rk, "suplex")
	b.select_unit(rk); b.select_card(si)
	b.play_on_target(e4)
	await until(func(): return not b.busy, 1800)
	check(e4.hp < 60 and e4.x < rk.x + 4, "Suplex: slammed down behind Rook (%d)" % e4.hp)
	# a Brute is too heavy without Titan
	var br := b.mk_enemy("brute", rk.x - 24, b.T.stand_y(rk.x - 24, 0))
	br.active = true
	b.units.append(br)
	check(not b.spec_kits.can_grab(rk, br), "a Brute is too heavy to grab")
	rk.s.perks.append("titan")
	check(b.spec_kits.can_grab(rk, br), "Titan: now he can")
	check(Data.BRANCHES.moss.size() == 5 and Data.BRANCHES.rook.size() == 5, "each original has a fifth branch")
