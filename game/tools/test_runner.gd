extends "res://tools/tests/t08_bosses.gd"
## The Tester autoload: reads the --iatest arguments and runs one scenario. The helpers and the bot live
## in tools/tests/base.gd and the scenarios in tools/tests/tNN_*.gd, chained by inheritance.


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--iatest"):
		set_process(false)
		return
	for a in args:
		if a.begins_with("--scenario="):
			scenario = a.substr(11)
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--mission="):
			mission_arg = int(a.substr(10))
		elif a.begins_with("--seed="):
			seed_arg = int(a.substr(7))
		elif a.begins_with("--start="):
			start_arg = int(a.substr(8))
		elif a.begins_with("--biome="):
			biome_arg = a.substr(8)
		elif a.begins_with("--boss="):
			boss_arg = a.substr(7)
		elif a.begins_with("--clip="):
			clip_arg = a.substr(7)
		elif a.begins_with("--runs="):
			runs_arg = int(a.substr(7))
		elif a == "--weekly":
			weekly_arg = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	await get_tree().process_frame
	main = get_tree().current_scene
	run.call_deferred()

func run() -> void:
	print("[test] scenario ", scenario)
	# X1/X2: specialists a previous test freed would change the squad and the recruit pool; every
	# scenario starts from the four originals
	Run.meta["unlocked"] = Run.meta.get("unlocked", []).filter(func(k): return not str(k).begins_with("cls_"))
	Run.meta.erase("draft")
	match scenario:
		"title":
			main.show_title()
			await frames_wait(30)
			await shot("title")
		"start":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			await frames_wait(10)
			await shot("start")
			b.mouse = Vector2(420, 380)
			await frames_wait(4)
			await shot("start_move")
		"aim":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var u: Unit = b.sel
			var idx := force_card(u, "rifle")
			b.select_card(idx)
			var e := nearest_enemy(b, u)
			b.mouse = Vector2(e.x, e.y - e.h * 0.8)
			await frames_wait(20)
			await shot("aim")
			b.commit_aim(b.mouse)
			await frames_wait(6)
			await shot("aim_fire")
			await until(func(): return not b.busy)
			await shot("aim_after")
		"arc":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var u: Unit = b.squad_alive()[2]
			b.select_unit(u)
			var idx := force_card(u, "frag")
			b.select_card(idx)
			b.mouse = Vector2(u.x + 160, u.y - 120)
			await frames_wait(10)
			await shot("arc")
			b.commit_aim(b.mouse)
			await frames_wait(170)
			await shot("arc_boom")
			await until(func(): return not b.busy)
			idx = force_card(u, "bazooka")
			b.select_card(idx)
			var e := nearest_enemy(b, u)
			b.mouse = Vector2(e.x, e.y - 10)
			await frames_wait(6)
			await shot("rocket_aim")
			b.commit_aim(b.mouse)
			await frames_wait(30)
			await shot("rocket_boom")
		"topple":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var tw: Dictionary = b.T.structs.filter(func(s): return s.t == "tower")[0]
			# blow out the tower's post with a charge and watch it come down
			b.explode(tw.x, b.T.ground_at(tw.x) - 14, 14, 0, b.sel)
			await frames_wait(40)
			await shot("topple_1")
			await frames_wait(60)
			await shot("topple_2")
		"level":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var u: Unit = b.sel
			b.give_xp(u, 20)
			b.resolve(func(): await b.wait(2))
			await frames_wait(120)
			await shot("levelup")
			main.hud.picked.emit(2)
			await frames_wait(30)
			main.hud.show_deck()
			await frames_wait(10)
			await shot("deck")
		"keywords":
			await keywords_test()
		"intel":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			await frames_wait(120)
			b.inspect = true
			b.mouse = Vector2(300, 300)
			main.hud.cards[1].hover = true
			await frames_wait(10)
			await shot("intel")
			b.inspect = false
			b.sel.energy = 0
			b.sel.move_left = 0
			b.ui_dirty = true
			b.end_turn()
			await frames_wait(10)
			await shot("done_confirm")
		"rarity":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var opts: Array = []
			for t in 5:
				opts.append({"kind": "card", "key": ["rifle", "frag", "medkit", "snipe", "knife"][t], "tier": t})
			b.resolve(func(): await b.ask("supply", "RARITY CHECK", "Common to Legendary.", opts))
			await frames_wait(60)
			await shot("rarity")
			main.hud.picked.emit(-1)
			print("[rarity] weights m0 ", Run.tier_weights())
			var counts := [0, 0, 0, 0, 0]
			for i in 2000:
				counts[Run.roll_tier()] += 1
			print("[rarity] 2000 rolls ", counts)
		"loot":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var u: Unit = b.sel
			var cr := b.mk_unit(); cr.team = "neutral"; cr.kind = "crate"; cr.x = u.x + 60; cr.y = b.T.stand_y(cr.x, 0); cr.w = 16; cr.h = 14
			b.units.append(cr)
			var sb := b.mk_unit(); sb.team = "neutral"; sb.kind = "strongbox"; sb.x = u.x + 110; sb.y = b.T.stand_y(sb.x, 0); sb.w = 20; sb.h = 14
			b.units.append(sb)
			b.drop_loot(u.x + 150, u.y - 30, {"type": "letter", "key": "H"})
			b.drop_loot(u.x + 180, u.y - 30, {"type": "item", "item": Run.roll_item(3)})
			var e: Unit = b.units.filter(func(x): return x.team == "enemy")[0]
			b.make_elite(e, "armored")
			await frames_wait(60)
			await shot("loot_field")
			b.damage(cr, 5, u, {})
			b.damage(sb, 5, u, {"blast": true})
			await frames_wait(60)
			await shot("loot_open")
			b.autopick = 0
			for l in b.units.filter(func(x): return x.kind == "loot" and not x.gone):
				b.collect(u, l)
			b.resolve(func(): await b.wait(2))
			await until(func(): return not b.busy)
			print("[loot] hand ", u.hand.map(func(c): return c.key), " stash ", Run.stash.map(func(i): return i.id), " equip ", u.s.equip)
			await shot("loot_after")
			b.camp_ops.sweep_loot(INF)
		"combos":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var sq: Array = b.squad_alive()
			var u: Unit = b.sel
			var es: Array = b.units.filter(func(x): return x.team == "enemy" and not x.dead)
			var e: Unit = es[0]
			e.hp = 60; e.max_hp = 60
			# mark: next hit crits
			b.add_status(e, "mark", 2, u)
			var h0 := e.hp
			b.damage(e, 10, u, {})
			print("[combos] mark 10 -> ", h0 - e.hp, " mark left ", e.has_st("mark"))
			# burn ticks
			b.add_status(e, "burn", 2, u)
			h0 = e.hp
			b.tick_statuses("enemy")
			print("[combos] burn tick ", h0 - e.hp, " burn left ", e.st.get("burn", 0))
			# crossfire: hits from both sides
			var lft: Unit = sq[0]
			var rgt: Unit = sq[1]
			var ox := rgt.x
			rgt.x = e.x + 80
			b.damage(e, 1, lft, {})
			b.damage(e, 1, rgt, {})
			rgt.x = ox
			print("[combos] crossfire supp ", e.has_st("supp"))
			# momentum: third card refunds
			u.energy = 5
			while u.hand.size() < 3:
				u.hand.append(Run.new_card("dash"))
			for i in 3:
				b.spend_card(u, 0)
			print("[combos] momentum energy after 3 cards ", u.energy, " played ", u.played)
			# fuel-air: blast inside gas
			b.gases.append({"x": e.x, "y": e.y - 20, "r": 60.0, "turns": 3, "seed": 0.0, "owner": u})
			await frames_wait(30)
			await shot("combos_gas")
			b.explode(e.x, e.y - 20, 30, 1, u)
			print("[combos] gas left ", b.gases.size(), " burn ", e.has_st("burn"), " tags ", b.stats.tags)
			# pile-up: throw one Jackal into another
			if es.size() >= 2:
				var e2: Unit = es[1]
				e.x = e2.x - 30; e.y = e2.y - 4; e.vx = 7; e.vy = -1; e.air = true; e.last_hit_by = u; e.bumped = null
				await frames_wait(60)
				print("[combos] pileup stun ", e.has_st("stun"), e2.has_st("stun"))
			b.combo = 4
			b.add_status(es[-1], "toxic", 2, u)
			b.gases.append({"x": u.x + 120, "y": u.y - 20, "r": 56.0, "turns": 3, "seed": 1.0, "owner": u})
			await frames_wait(20)
			await shot("combos_status")
			# card fusion: Rook starts with three Rifle Shots
			var rook: Dictionary = Run.soldiers[3]
			var fg := Run.fusable(rook)
			print("[combos] rook fusable ", fg.size())
			var fc := Run.fuse(rook, fg[0])
			print("[combos] fused ", fc, " deck ", rook.deck.size())
			# gear triple merge
			for i in 3:
				Run.stash.append(Run.new_item("flak", 1))
			var g := Run.merge_group_of(Run.stash[0])
			print("[combos] merge group ", g.size(), " keep ", Run.merge_keep_options(g), " new ", Run.merge_new_options([]))
			var mi := Run.merge_items(g, [Run.merge_keep_options(g)[0], "move"])
			print("[combos] merged ", mi, " stash ", Run.stash.size())
			for i in 3:
				Run.stash.append(Run.new_item("scope", 3))
			var lg := Run.merge_items(Run.merge_group_of(Run.stash[-1]), ["regen"])
			print("[combos] legend ", Data.item_name(lg), " ", Data.item_stats(lg))
			Run.stash.append(Run.new_item("ghillie", 0))
			Run.stash.append(Run.new_item("ghillie", 0))
			Run.fabricate(Run.stash[-1])
			print("[combos] fab triple ", Run.merge_group_of(Run.stash[-1]).size())
			Run.scrip = 300
			main.show_shop()
			await frames_wait(10)
			await shot("combos_shop")
			main.screen.open_armory()
			await frames_wait(10)
			var arm = main.screen.get_children()[-1]
			arm.select({"where": "stash", "i": Run.stash.size() - 1})
			await frames_wait(5)
			arm.start_merge(Run.merge_group_of(Run.stash[-1]))
			await frames_wait(10)
			await shot("combos_merge")
		"archetypes":
			Run.new_run()
			var moss: Dictionary = Run.soldiers[0]
			print("[arch] offers ", Run.perk_offers(moss).map(func(o): return o.label + ":" + o.id))
			moss.perks.append_array(["steady", "patience", "deadeye"])
			print("[arch] moss od ", Run.od_key(moss), " arch ", Run.archetypes(moss))
			print("[arch] offers after ", Run.perk_offers(moss).map(func(o): return o.id))
			var c := Run.new_card("frag")
			print("[arch] frag mods ", Data.mod_options(c).map(func(m): return m.id))
			c["mods"] = ["sticky", "lean"]
			print("[arch] frag modded ", Data.card(c))
			var ks := Run.new_item("twinrev")
			print("[arch] keystone ", ks, " ", Data.item_name(ks))
			Run.equip(moss, ks)
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var mu: Unit = b.squad().filter(func(x): return x.def.key == "moss")[0]
			print("[arch] moss ks twinrev ", b.ks(mu, "twinrev"))
			mu.hand = [Run.new_card("tagshot"), Run.new_card("snipe"), Run.new_card("rifle")]
			mu.energy = 6
			mu.seq = [["tagshot", "AIM"]]
			print("[arch] chain ready snipe ", b.chain_ready(mu, mu.hand[1]))
			var sc := b.spend_card(mu, 1)
			print("[arch] spotted forcehead ", sc.get("forcehead", false))
			# six shooter: two AIM played, third AIM
			mu.seq = [["rifle", "AIM"], ["rifle", "AIM"]]
			mu.fl = {}
			mu.hand.append(Run.new_card("pistol"))
			var hs := mu.hand.size()
			print("[arch] six ready ", b.chain_ready(mu, mu.hand[-1]))
			b.spend_card(mu, mu.hand.size() - 1)
			print("[arch] six shooter temp ", mu.hand.map(func(x): return x.key + ("*" if x.get("free", false) else "")))
			# rook taunt + payback
			var rook: Unit = b.squad().filter(func(x): return x.def.key == "rook")[0]
			rook.s.perks.append("payback")
			rook.hand = [Run.new_card("taunt"), Run.new_card("digin")]
			rook.energy = 4
			b.play_self(0)
			await until(func(): return not b.busy)
			print("[arch] taunter ", b.taunter == rook, " ready ", b.chain_ready(rook, rook.hand[0]))
			b.play_self(0)
			await until(func(): return not b.busy)
			print("[arch] rook armor after taunt+digin ", rook.armor)
			# vee molotov/flashbang/shaped charge projectiles
			var vee: Unit = b.squad().filter(func(x): return x.def.key == "vee")[0]
			var es: Array = b.units.filter(func(x): return x.team == "enemy" and not x.dead)
			var e: Unit = es[0]
			e.hp = 80; e.max_hp = 80
			e.x = vee.x + 160; e.y = b.T.stand_y(e.x, 0); e.active = true
			b.sel = vee
			for k in ["molotov", "flashbang", "shapedcharge", "gasnade"]:
				vee.hand = [Run.new_card(k)]
				vee.energy = 3
				b.card_idx = 0
				b.commit_aim(Vector2(e.x, e.y - 10))
				await until(func(): return not b.busy, 700)
				print("[arch] ", k, " -> e st ", e.st, " hp ", e.hp, " gases ", b.gases.size())
			# overdrives
			for k in ["barrage", "napalmstrike", "collapse", "smokescreen"]:
				vee.hand = [{"id": -1, "key": k, "tier": Data.OD_TIER, "od": true}]
				b.card_idx = 0
				b.commit_aim(Vector2(e.x, e.y - 10))
				await until(func(): return not b.busy, 700)
				print("[arch] od ", k, " ok, smokes ", b.smokes.size(), " e hp ", e.hp)
			var hex: Unit = b.squad().filter(func(x): return x.def.key == "hex")[0]
			b.sel = hex
			for k in ["blight", "triagefield"]:
				hex.hand = [{"id": -1, "key": k, "tier": Data.OD_TIER, "od": true}]
				b.play_self(0)
				await until(func(): return not b.busy, 600)
			print("[arch] blight toxic ", es.filter(func(x): return x.has_st("toxic")).size(), "/", es.size())
			b.sel = rook
			rook.hand = [{"id": -1, "key": "breach", "tier": Data.OD_TIER, "od": true}]
			b.card_idx = 0
			b.commit_aim(Vector2(rook.x + 200, rook.y - 30))
			await until(func(): return not b.busy, 1500)
			print("[arch] breach done")
			await shot("archetypes")
			# level up modal with reroll/banish
			b.autopick = -1
			b.level_up(mu)
			await frames_wait(20)
			await shot("arch_levelup")
			b.hud.picked.emit(-2)
			await frames_wait(10)
			b.hud.picked.emit(-100)
			await frames_wait(10)
			b.hud.picked.emit(0)
			await frames_wait(10)
			print("[arch] rerolls ", Run.rerolls, " banishes ", Run.banishes, " banished ", Run.banished)
			Run.scrip = 300
			main.show_shop()
			await frames_wait(10)
			await shot("arch_shop")
			main.show_debrief({"kia": 0, "rounds": 8, "pows": 1, "pows_total": 1, "max_alert": 3})
			await frames_wait(5)
			main.screen.open_all()
			await frames_wait(90)
			main.screen.advance()
			await frames_wait(10)
			await shot("arch_command")
		"armory":
			Run.new_run()
			for i in 6:
				Run.stash.append(Run.roll_item(i % 5))
			Run.belt.append(Run.new_item("b_medkit"))
			Run.equip(Run.soldiers[0], Run.new_item("marksman", 3))
			Run.equip(Run.soldiers[3], Run.new_item("plate", 2))
			Run.equip(Run.soldiers[3], Run.new_item("steeltoe", 1))
			Run.scrip = 500
			main.show_shop()
			await frames_wait(10)
			main.screen.open_armory()
			await frames_wait(10)
			var arm = main.screen.get_children()[-1]
			arm.select({"where": "stash", "i": 0})
			await frames_wait(10)
			await shot("armory")
			print("[armory] moss deck ", Run.soldiers[0].deck.map(func(c): return c.key), " rook bonus ", Run.gear_bonus(Run.soldiers[3]))
		"debrief":
			Run.new_run()
			main.show_debrief({"kia": 0, "rounds": 8, "pows": 1, "pows_total": 1, "max_alert": 3})
			await frames_wait(10)
			await shot("debrief")
			main.screen.open_all()
			await frames_wait(40)
			await shot("debrief_open")
			await frames_wait(60)
			await shot("debrief_done")
		"shop":
			Run.new_run()
			Run.scrip = 400
			Run.soldiers[0].hp = 10
			Run.soldiers[3].alive = false
			main.show_shop()
			await frames_wait(20)
			await shot("shop")
		"picker":
			await picker()
		"flow":
			# title -> brief -> each mission (forced win) -> results -> shop -> next brief
			main.show_title()
			await frames_wait(20)
			start_run_hq()  # QUICK RUN; the first title button is CAMPAIGN now
			await frames_wait(20)
			await shot("flow_hq_start")
			main.screen.dial.emit()
			await frames_wait(20)
			await shot("flow_dial0")
			press_first()
			await frames_wait(20)
			await shot("flow_brief0")
			for m in 4:
				press_first()
				await frames_wait(5)
				var b: Battle = main.battle
				await until(func(): return b.state == "player" and not b.busy)
				await frames_wait(10)
				await shot("flow_m%d" % m)
				b.victory()
				await until(func(): return main.battle == null, 2000)
				await frames_wait(20)
				await shot("flow_result%d" % m)
				if m == 3:
					check(main.screen.get("mode") == "final", "beating the harbor finale wins the run")
					break
				press_first()
				await frames_wait(20)
				await shot("flow_debrief%d" % m)
				main.screen.open_all()
				await frames_wait(90)
				main.screen.done.emit()
				await frames_wait(30)
				await shot("flow_hq%d" % m)
				main.screen.open_shop("shop")
				await frames_wait(20)
				await shot("flow_shop%d" % m)
				main.screen.sub.done.emit()
				await frames_wait(10)
				main.screen.dial.emit()
				await frames_wait(20)
				await shot("flow_dial%d" % (m + 1))
				if m < 2:
					press_first()
				await frames_wait(20)
				print("[flow] intel ", Run.intel, " mission ", Run.mission)
				await shot("flow_brief%d" % (m + 1))
		"phase5":
			Run.new_run()
			Run.meta = {"feats": {}, "unlocked": [], "threat_max": 2, "wins": 1}
			main.show_title()
			await frames_wait(20)
			await shot("p5_title")
			Run.threat = 5
			Run.intel = "veterans"
			Run.trophies = ["A", "B", "C"]
			var b: Battle = main.start_battle(1)
			await until(func(): return b.state == "player" and not b.busy)
			print("[p5] hand size T3 ", b.hand_size(b.squad()[0]), " temp_luck ", Run.temp_luck, " relays ", b.units.filter(func(x): return x.kind == "relay").size())
			print("[p5] slug card ", b.squad()[0].hand.any(func(c): return c.key == "slugcall"))
			var sq: Array = b.squad()
			var by := {}
			for u in sq:
				by[u.def.key] = u
			# duo: moss + hex next to each other with Overdrives
			by.hex.x = by.moss.x + 40
			for u in sq:
				u.adr = 100
				b.grant_overdrive(u)
			b.refresh_duos()
			for u in sq:
				print("[p5] ", u.def.key, " duos ", u.hand.filter(func(c): return c.has("duo")).map(func(c): return c.key + "/" + c.duo))
			await shot("p5_duos")
			# Overwatch Net from moss
			var oi := -1
			for i in by.moss.hand.size():
				if by.moss.hand[i].key == "ownet":
					oi = i
			if oi >= 0:
				b.sel = by.moss
				b.play_self(oi)
				await until(func(): return not b.busy)
				print("[p5] ownet: overwatch ", sq.map(func(u): return u.overwatch), " hex od left ", by.hex.hand.any(func(c): return c.get("od", false) and not c.has("duo")))
			# slug
			b.vtech.call_slug(sq[0])
			await frames_wait(60)
			await shot("p5_slug")
			var sl = b.units.filter(func(x): return x.kind == "slug")[0]
			var e0: Array = b.units.filter(func(x): return x.team == "enemy" and not x.dead)
			for e in e0.slice(0, 3):
				e.x = sl.x + 150 + randf() * 80; e.y = b.T.stand_y(e.x, 0); e.active = true
			var hp0: int = e0.slice(0, 3).reduce(func(acc, e): return acc + e.hp, 0)
			await b.vtech.slug_act(sl)
			print("[p5] slug dmg ", hp0 - e0.slice(0, 3).reduce(func(acc, e): return acc + maxi(0, e.hp), 0), " slug x ", sl.x)
			# relay capture
			var r = b.units.filter(func(x): return x.kind == "relay")[0]
			var al0: int = b.alert
			var cap: Unit = b.squad_alive()[0]
			cap.x = r.x; cap.y = r.y
			await frames_wait(10)
			print("[p5] squad alive ", b.squad_alive().size(), " hp ", sq.map(func(u): return u.hp))
			b.end_turn(true)
			await until(func(): return b.state == "player" and not b.busy, 3000)
			print("[p5] relay taken ", r.loot.taken, " buff ", r.loot.buff, " alert ", al0, "->", b.alert, " slug gone ", sl.gone)
			await shot("p5_relay")
			# feats
			print("[p5] feat skeet x3 -> ", [Run.feat("skeet"), Run.feat("skeet"), Run.feat("skeet")], " unlocked ", Run.meta.unlocked)
			b.announce_unlock("Skeet Vest")
			await frames_wait(20)
			await shot("p5_unlock")
		"alive":
			# ambient life: idle gunfire, critters, flags, smoke; then a blast to scatter the critters
			for m in 3:
				Run.new_run()
				var b: Battle = main.start_battle(m)
				await until(func(): return b.state == "player" and not b.busy)
				await frames_wait(240)
				await shot("alive_m%d_a" % m)
				await until(func(): return b.tracers.size() > 0, 900)
				await frames_wait(1)
				await shot("alive_m%d_b" % m)
				b.explode(b.cam_x + 500, b.T.ground_at(b.cam_x + 500) - 4, 20, 0, null)
				await frames_wait(12)
				await shot("alive_m%d_blast" % m)
		"turnqol":
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			await frames_wait(10)
			await shot("qol_buttons")
			var sq: Array = b.squad_alive()
			b.sel = sq[0]
			var order: Array = []
			for i in 4:
				b.next_unit()
				order.append(b.sel.def.key)
			print("[qol] next order from ", sq[0].def.key, ": ", order)
			sq[1].hand.append(Run.new_card("sprint"))
			sq[1].hand.append(Run.new_card("frag"))
			var x0: Array = sq.map(func(u): return int(u.x))
			var e0: Array = sq.map(func(u): return u.energy)
			b.auto_advance()
			await until(func(): return not b.busy, 2000)
			print("[qol] move x ", x0, " -> ", sq.map(func(u): return int(u.x)))
			print("[qol] energy ", e0, " -> ", sq.map(func(u): return u.energy), " move_left ", sq.map(func(u): return int(u.move_left)))
			print("[qol] frag kept ", sq[1].hand.any(func(c): return c.key == "frag"), " sprint used ", not sq[1].hand.any(func(c): return c.key == "sprint"))
			await frames_wait(20)
			await shot("qol_after_move")
			for u in sq:
				u.energy = 0; u.move_left = 0; u.hand = []
			b.ui_dirty = true
			await frames_wait(10)
			print("[qol] ready ", b.ready_count(), " next label ", main.hud.next_btn.text)
			await shot("qol_end")
			b.next_unit()
			await frames_wait(10)
			print("[qol] state after NEXT with nobody ready ", b.state)
		"fx":
			# effects pass: brass and impacts on a shot, a helmet off a kill, a blast's flash and chunks
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var u: Unit = b.sel
			var e := nearest_enemy(b, u)
			b.select_card(force_card(u, "rifle"))
			b.mouse = Vector2(e.x, e.y - e.h * 0.6)
			await frames_wait(8)
			b.commit_aim(b.mouse)
			await frames_wait(5)
			await shot("fx_shot")
			await until(func(): return not b.busy)
			b.damage(e, 999, u)
			await frames_wait(14)
			await shot("fx_kill")
			b.explode(u.x + 150, b.T.ground_at(u.x + 150) - 4, 30, 0, null)
			await frames_wait(5)
			await shot("fx_blast")
			await frames_wait(40)
			await shot("fx_after")
			u.jetting = true  # just the thruster art, no flight
			await frames_wait(12)
			await shot("fx_jet")
			u.jetting = false
		"sfvfx":
			await sfvfx()
		"sfvfx2":
			await sfvfx2()
		"sfvfx3":
			await sfvfx3()
		"sfvfx4":
			await sfvfx4()
		"sfvfx5":
			await sfvfx5()
		"bakefog":
			SfWeather.bake_pngs(ProjectSettings.globalize_path("res://assets/vfx"))
			print("[bakefog] wrote assets/vfx/fog_*.png")
		"bot":
			await bot(mission_arg, 70)
		"levels":
			# pan across every mission and photograph each screen of the layout
			for m in 3:
				Run.new_run()
				var b: Battle = main.start_battle(m)
				await until(func(): return b.state == "player" and not b.busy)
				var x := 0.0
				var i := 0
				while x < b.world_w - Battle.W + Battle.W * 0.75:
					b.cam_x = minf(x, b.world_w - Battle.W); b.cam_tx = b.cam_x
					await frames_wait(6)
					await shot("level_m%d_%02d" % [m, i])
					x += Battle.W * 0.75
					i += 1
				# walk a soldier along the whole mission and list every spot where walking stops
				var u: Unit = b.squad()[0]
				var stops: Array = []
				var guard := 0
				while u.x < b.world_w - 80 and guard < 400:
					guard += 1
					b.cam_x = clampf(u.x - 200, 0, b.world_w - Battle.W); b.cam_tx = b.cam_x
					var sim := b.phys.sim_walk(u, u.x + 300, 300)
					if sim.used >= 1:
						u.x = sim.x; u.y = sim.y
						continue
					var L = null
					for l in b.T.ladders:
						if absf(l.x - u.x) < 30 and absf(l.bot - u.y) < 16:
							L = l
					var y = null
					var nx := u.x
					while y == null or y >= Battle.WATER_Y - 4:
						nx += 4
						y = b.T.stand_y(nx, maxf(0, u.y - 130))
						if nx > u.x + 400:
							break
					stops.append("%d%s%s" % [u.x, " ladder" if L != null else "", " water" if nx - u.x > 40 else ""])
					u.x = nx; u.y = y if y != null else u.y
				print("[walk] mission ", m, " stops ", stops)
				print("[levels] mission ", m, " width ", b.world_w, " structs ", b.T.structs.map(func(s): return s.t), " ladders ", b.T.ladders.size(), " mines ", b.units.filter(func(u): return u.kind == "mine").size())
		"hazards":
			await hazards()
		"ghost":
			# an armed card ghosts the hand; a Jackal lying behind the cards can still be clicked
			Run.new_run()
			var b: Battle = main.start_battle(0)
			await until(func(): return b.state == "player" and not b.busy)
			var u: Unit = b.sel
			var e := nearest_enemy(b, u)
			e.x = b.cam_x + 480
			# dig a pit so the Jackal stands behind the hand, whatever the level's ground looks like there
			var g := b.T.ground_at(e.x)
			b.T.fill_r(e.x - 18, g - 8, 36, 488 - g + 8, 0)
			b.T.paint_cells(e.x - 18, g - 8, 36, 488 - g + 8)
			e.y = 488.0; e.air = false; e.vy = 0
			var hp0 := e.hp
			b.select_card(force_card(u, "rifle"))
			var sp := Vector2(480, e.y - 6)
			var vp := get_viewport()
			var k: float = vp.get_visible_rect().size.x / 960.0
			vp.warp_mouse(sp * k)
			var mv := InputEventMouseMotion.new(); mv.position = sp * k; mv.global_position = sp * k
			Input.parse_input_event(mv)
			await frames_wait(20)
			Input.parse_input_event(mv)
			await frames_wait(2)
			await shot("ghost_aim")
			check(main.hud.hand_box.modulate.a < 0.6, "the hand fades while a card is armed (alpha %.2f)" % main.hud.hand_box.modulate.a)
			check(main.hud.cards.all(func(cv): return cv.mouse_filter == Control.MOUSE_FILTER_IGNORE), "over a unit the hand lets clicks through")
			var cl := InputEventMouseButton.new(); cl.button_index = MOUSE_BUTTON_LEFT; cl.pressed = true; cl.position = sp * k; cl.global_position = sp * k
			Input.parse_input_event(cl)
			var up := cl.duplicate(); up.pressed = false
			Input.parse_input_event(up)
			await frames_wait(4)
			check(b.card_idx == -1 and b.busy or e.hp < hp0, "clicking the Jackal behind the hand fires at it (card %d busy %s hp %d->%d)" % [b.card_idx, b.busy, hp0, e.hp])
			await until(func(): return not b.busy)
			await frames_wait(10)
			check(main.hud.hand_box.modulate.a > 0.9, "the hand comes back after the shot (alpha %.2f)" % main.hud.hand_box.modulate.a)
			await shot("ghost_after")
		"tags":
			await tags()
		"gate":
			await gate()
		"camp":
			await camp()
		"biomes":
			await biomes()
		"soldat":
			await soldat()
		"soldat2":
			await soldat2()
		"owcine":
			await owcine()
		"soldat3":
			await soldat3()
		"soldat4":
			await soldat4()
		"soldat5":
			await soldat5()
		"soldat6":
			await soldat6()
		"drill":
			await drill()
		"crumble":
			await crumble()
		"bp3":
			await bp3_test()
		"audit":
			await audit_test()
		"jumppack":
			await jumppack()
		"stranded":
			await stranded()
		"draft":
			await draft_test()
		"reinforce":
			await reinforce_test()
		"bolt":
			await bolt_test()
		"track":
			await track_test()
		"vehicles":
			await vehicles_test()
		"branches5":
			await branches5_test()
		"newclasses":
			await newclasses_test()
		"identity":
			await identity_test()
		"jackals2":
			await jackals2_test()
		"lights":
			await lights_test()
		"biomes2":
			await biomes2_test()
		"movingtrain":
			await movingtrain_test()
		"variety":
			await variety_test()
		"boarkits":
			await boarkits_test()
		"orders":
			await orders_test()
		"rares":
			await rares_test()
		"fork":
			await fork_test()
		"seeds":
			await seeds_test()
		"bosses5":
			await bosses5_test()
		"bosses4":
			await bosses4_test()
		"bosses3":
			await bosses3_test()
		"bosses2":
			await bosses2_test()
		"bossframe":
			await bossframe_test()
		"biomebosses":
			await biomebosses_test()
		"segments3":
			await segments3_test()
		"events10":
			await events10_test()
		"pickups":
			await pickups()
		"bossloot":
			await bossloot()
		"detours":
			await detours()
		"hq":
			await hq_upgrades()
		"doc":
			await doc()
		"detours2":
			await detours2()
		"dossier":
			await dossier()
		"hub":
			await hub()
		"gear":
			await gear_test()
		"field":
			await field()
		"picks":
			await picks()
		"recruits":
			await recruits()
		"aliens":
			await aliens()
		"aliens2":
			await aliens2()
		"aliens3":
			await aliens3()
		"aliens4":
			await aliens4()
		"aliens5":
			await aliens5()
		"warmap":
			await warmap()
		"company":
			await company()
		"ops":
			await ops()
		"story":
			await story()
		"lab":
			await lab()
		"ending":
			await ending()
		"aliens6":
			await aliens6()
		"aliens7":
			await aliens7()
		"aliens8":
			await aliens8()
		"playtest":
			await playtest()
		"bossbot":
			await bossbot()
		"kpicks":
			await kpicks()
		"deepfix":
			await deepfix()
		"newplayer8":
			await newplayer8()
		"mpicks":
			await mpicks()
		"lpicks":
			await lpicks()
		"launchfix":
			await launchfix()
		"launchpicks":
			await launchpicks()
		"campsweep":
			await campsweep()
		"bcalls":
			await bcalls()
		"campaignplay":
			await campaignplay()
		"campfix":
			await campfix()
		"wardeep":
			await wardeep()
		"warplus":
			await warplus()
		"warpeople":
			await warpeople()
		"warstory":
			await warstory()
		"warfront":
			await warfront()
		"warpincer":
			await warpincer()
		"straggler":
			await straggler()
		"hoverwedge":
			await hoverwedge()
		"drowncamp":
			await drowncamp()
		"worms":
			await worms()
		"pinball":
			await pinball()
		"tuning":
			await tuning()
		"clicks":
			await clicks()
		"pause":
			await pause_menu()
		"tour":
			await tour()
		"uiclarity":
			await ui_clarity()
		"newplayer3":
			await newplayer3()
		"newplayer4":
			await newplayer4()
		"dcalls":
			await dcalls()
		"pcalls":
			await pcalls()
		"newplayer5":
			await newplayer5()
		"newplayer6":
			await newplayer6()
		"tcalls":
			await tcalls()
		"xcalls":
			await xcalls()
		"runsave":
			await runsave()
		"vpicks2":
			await vpicks2()
		"vpicks3":
			await vpicks3()
		"vpicks":
			await vpicks()
		"settings":
			await settings_menu()
		"qcalls":
			await qcalls()
		"polish1":
			await polish1()
		"polish2":
			await polish2()
		"polish3":
			await polish3()
		"fieldfix":
			await fieldfix()
		"gearpick":
			await gearpick()
		"synergies":
			await synergies()
		"operator":
			await operator_call()
		"training", "lessons":
			await lessons()
		"guided":
			await guided_test()
		"tutfuzz":
			await tutfuzz_test()
		"nadeprobe":
			await nadeprobe()
		"survey":
			await survey()
		"clarity":
			await clarity()
		"trailer":
			await preload("res://tools/trailer.gd").new().run(self, clip_arg)
		"campaign":
			Run.new_run()
			for m in 3:
				Run.mission = m
				var ok := await bot(m, 60, false)
				print("[campaign] mission ", m, " won=", ok, " scrip=", Run.scrip, " alive=", Run.alive_count())
				if not ok:
					break
				Run.scrip += 0
		_:
			print("unknown scenario")
	print("[test] done")
	get_tree().quit()
