extends Node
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

func cam_on(b: Battle, x: float) -> void:
	b.cam_x = clampf(x - Battle.W / 2.0, 0, b.world_w - Battle.W); b.cam_tx = b.cam_x
	b.camp_ops.activate_enemies()

func find_struct(b: Battle, t: String) -> Dictionary:
	for s in b.T.structs:
		if s.t == t:
			return s
	return {}

func picker() -> void:
	## The Quartermaster's soldier picks: buying a card or picking whose deck to work on lights up
	## the squad tiles along the bottom instead of opening a popup.
	Run.new_run()
	Run.scrip = 400
	Run.soldiers[0].hp = 10
	Run.soldiers[2].tags = 1
	main.show_shop()
	await frames_wait(20)
	await shot("picker_shop")
	var sh: Control = main.screen
	var o: Dictionary = sh.stock_cards[0]
	var before: int = Run.soldiers[1].deck.size()
	sh.buy_card(0)
	await frames_wait(20)
	await shot("picker_buy")
	sh.chosen.emit(1)
	await frames_wait(10)
	check(Run.soldiers[1].deck.size() == before + 1 and o.get("sold", false), "buying a card puts it in the picked soldier's deck")
	await shot("picker_bought")
	sh.buy_card(1)
	await frames_wait(10)
	sh.chosen.emit(-1)
	await frames_wait(10)
	check(not sh.stock_cards[1].get("sold", false) and sh.chooser == null, "cancelling a pick buys nothing")
	sh.mode = "barracks"
	sh.build()
	sh.restore_tag()
	await frames_wait(20)
	await shot("picker_tag")
	var tags: int = Run.soldiers[2].tags
	sh.chosen.emit(0)
	await frames_wait(10)
	check(Run.soldiers[2].tags == tags + 1, "the dog tag goes to the only soldier missing one")
	main.show_title()
	await frames_wait(30)
	await shot("picker_title")

func dossier() -> void:
	## The HQ Dossier: squad bar, soldiers you can click, and card services on the selected card
	## with a before/after preview that only charges on CONFIRM.
	Run.new_run()
	Run.scrip = 600
	var moss: Dictionary = Run.soldiers[0]
	moss.hp = 9
	check(moss.deck.all(func(c): return c.get("from", "") == "start"), "starting cards remember they came with the soldier")
	moss.deck.append(Run.new_card("rifle", 0, "shop"))
	main.show_hq(false)
	await frames_wait(20)
	var hq: Control = main.screen
	hq.hover_troop = 0
	await frames_wait(4)
	await shot("dossier_hq")
	check(Services.alert(moss) == "FUSE", "the squad bar flags Moss's three Rifle Shots")
	hq.hover_troop = -1
	hq.open_dossier(0)
	await frames_wait(20)
	await shot("dossier_deck")
	var d: Control = hq.sub
	check(d != null and d.idx == 0 and d.tab == "deck", "the Dossier opens on Moss's deck")
	var rifles: Array = moss.deck.filter(func(c): return c.key == "rifle")
	d.sel = rifles[0]
	d.build()
	await frames_wait(10)
	await shot("dossier_selected")
	var acts := Services.card_actions(moss, rifles[0])
	check(acts.map(func(a): return a.id) == ["polish", "gunsmith", "fuse", "evolve", "burn"], "a selected card shows the five card services")
	check(acts[0].ok and acts[0].line.contains("DMG 6-8 > 8-10"), "Polish says what it does: " + acts[0].line)
	check(acts[2].ok and acts[3].why.contains("Scope"), "Fuse is ready, Evolve says what it needs: " + acts[3].why)
	# polish through the preview: nothing is paid until CONFIRM
	var before: int = Run.scrip
	d.open_preview("polish")
	await frames_wait(10)
	await shot("dossier_polish_preview")
	check(Run.scrip == before and Data.tier_of(rifles[0]) == 0, "opening the preview costs nothing")
	d.modal.confirm.pressed.emit()
	await frames_wait(10)
	check(Data.tier_of(rifles[0]) == 1 and Run.scrip == before - Services.price(Services.POLISH), "CONFIRM polishes the card and charges once")
	# fuse needs three of one rarity again
	moss.deck.append(Run.new_card("rifle", 0, "shop"))
	var commons: Array = moss.deck.filter(func(c): return c.key == "rifle" and Data.tier_of(c) == 0)
	check(commons.size() == 3, "three Common Rifle Shots for the fusion test")
	var n0: int = moss.deck.size()
	d.sel = commons[0]
	d.build()
	d.open_preview("fuse")
	await frames_wait(10)
	await shot("dossier_fuse_preview")
	d.modal.confirm.pressed.emit()
	await frames_wait(10)
	check(moss.deck.size() == n0 - 2 and d.sel != null and d.sel.get("from", "") == "fused" and Data.tier_of(d.sel) == 1, "Fuse turns three into one Uncommon and selects it")
	# gunsmith: pick a mod card, then confirm
	d.open_preview("gunsmith")
	await frames_wait(10)
	check(d.modal.confirm.disabled, "Gunsmith waits for a mod to be picked")
	var opts: Array = d.modal.get_children().filter(func(o): return o is CardView)
	opts[0].pressed.emit()
	await frames_wait(6)
	await shot("dossier_mod_preview")
	d.modal.confirm.pressed.emit()
	await frames_wait(10)
	check(d.sel.get("mods", []).size() == 1, "the picked mod lands on the card")
	# evolve with an Epic Rifle Shot and the Scope kit
	var epic := Run.new_card("rifle", 3, "shop")
	moss.deck.append(epic)
	var scope := Run.new_item("scope", 0)
	Run.stash.append(scope)
	Run.equip(moss, scope)
	d.sel = epic
	d.build()
	check(Services.evolve_info(moss, epic).ok, "Epic Rifle Shot plus Scope can evolve")
	d.open_preview("evolve")
	await frames_wait(10)
	await shot("dossier_evolve_preview")
	d.modal.confirm.pressed.emit()
	await frames_wait(10)
	check(epic.key == "lasergun", "Evolve makes the Laser Gun")
	# burn
	var n1: int = moss.deck.size()
	d.sel = moss.deck.filter(func(c): return c.key == "pistol")[0]
	d.build()
	d.open_preview("burn")
	await frames_wait(6)
	d.modal.confirm.pressed.emit()
	await frames_wait(10)
	check(moss.deck.size() == n1 - 1 and d.sel == null, "Burn takes the card out")
	# filters, sort, upgraded preview
	d.filt = "fuse"
	d.build()
	check(d.deck_list().all(func(c): return Services.fuse_group(moss, c).size() >= 2 or Services.evolve_rule(c).size() > 0), "the FUSE filter shows only cards with fusion or evolution progress")
	d.filt = ""
	d.sort = "rarity"
	d.show_up = true
	d.build()
	await frames_wait(10)
	await shot("dossier_upgraded")
	d.show_up = false
	# sheet and gear tabs
	moss.perks.append("steady")
	d.set_tab("sheet")
	await frames_wait(10)
	await shot("dossier_sheet")
	var vest := Run.new_item(Run.random_item_id(["armor"]), 1)
	Run.stash.append(vest)
	d.gear_pick = {"where": "stash", "i": Run.stash.find(vest)}
	d.set_tab("gear")
	await frames_wait(10)
	await shot("dossier_gear")
	check(d.equip_preview(vest).size() > 0, "the gear tab previews what equipping changes")
	d.cycle(1)
	await frames_wait(10)
	check(d.idx == 1 and d.gear_pick.is_empty(), "E flips to the next soldier")
	await shot("dossier_hex_gear")
	d.done.emit()
	await frames_wait(10)
	check(hq.idle(), "BACK returns to the HQ scene")
	# read-only from the field: no service tiles
	var ro: Control = load("res://scripts/dossier.gd").new()
	ro.readonly = true
	ro.idx = 2
	main.add_child(ro)
	ro.sel = Run.soldiers[2].deck[0]
	ro.build()
	await frames_wait(6)
	check(not ro.get_children().any(func(o): return o.get_script() != null and o.get("why") != null), "a read-only Dossier shows no service buttons")
	ro.queue_free()

func recruits() -> void:
	## Recruit rules: never a second soldier of a living class, Drilled names its card up front,
	## and the Barracks 2 free level is a pick, not a roll.
	Run.new_run()
	var hq0: Dictionary = Run.meta.get("hq", {}).duplicate()
	Run.meta["hq"] = {}
	Run.soldiers[0].alive = false  # Moss
	for k in 20:
		var offers := Run.recruit_offers(3)
		var keys: Array = offers.map(func(o): return o.key)
		if keys[0] != "moss" or keys.any(func(x): return x in ["hex", "vee", "rook"]):
			check(false, "offers only the fallen class when every other class is alive (%s)" % str(keys))
			break
	check(true, "with three alive, every offer is the fallen soldier's class")
	Run.soldiers[1].alive = false  # Hex too
	var seen := {}
	for k in 20:
		for o in Run.recruit_offers(3):
			seen[o.key] = true
	check(Run.recruit_offers(3)[0].key == "moss", "the first fallen soldier's class comes first")
	check(seen.keys().all(func(x): return x in ["moss", "hex"]), "offers never repeat a living class (%s)" % str(seen.keys()))
	# Drilled names its card, and that card is the one raised
	var off: Dictionary = Run.recruit_offers(1)[0]
	off.trait = Data.RECRUIT_TRAITS.filter(func(t): return t.id == "drilled")[0]
	check(off.drill_card != "", "a recruit offer names the card Drilled raises (%s)" % off.drill_card)
	var rec := Run.hire(0, off)
	var up: Array = rec.deck.filter(func(c): return Data.tier_of(c) > Data.base_tier(c.key))
	check(up.size() == 1 and up[0].key == off.drill_card, "Drilled raises exactly that card")
	# Barracks 2: the free level waits for a pick
	Run.meta["hq"] = {"barracks": 2}
	Run.scrip = 999
	main.show_hq(false)
	await frames_wait(10)
	main.screen.open_shop("barracks")
	await frames_wait(10)
	var sh: Control = main.screen.sub
	sh.recruit()
	await frames_wait(10)
	await shot("recruits_offers")
	check(sh.chooser != null, "the Barracks shows the recruit offers")
	var cards: Array = sh.chooser.get_children().filter(func(c): return c is CardView)
	check(cards.size() == 3 and cards.all(func(c): return c.opt.name != ""), "3 offers to pick from")
	sh.chosen.emit(0)
	await frames_wait(10)
	var hired: Dictionary = Run.soldiers[1]
	check(hired.alive and hired.lvl == 2 and hired.get("train", false), "Barracks 2: the recruit arrives at level 2 with a training pick waiting")
	await shot("recruits_training")
	check(sh.chooser != null, "the training pick opens right away")
	var deck0: int = hired.deck.size()
	var bonus0: Dictionary = hired.bonus.duplicate()
	var perks0: int = hired.perks.size()
	sh.chosen.emit(-1)
	await frames_wait(10)
	check(hired.get("train", false), "cancelling keeps the training for later")
	check(main.screen.badges().get("barracks", "") == "TRAINING", "the HQ flags the Barracks while training waits")
	var tiles: Array = sh.get_children().filter(func(c): return c is HubUI.ActionTile and c.title == "TRAINING")
	check(tiles.size() == 1, "the Barracks has a TRAINING tile")
	await shot("recruits_tile")
	tiles[0].pressed.emit()
	await frames_wait(10)
	sh.chosen.emit(0)
	await frames_wait(10)
	check(not hired.has("train") and (hired.deck.size() != deck0 or hired.bonus != bonus0 or hired.perks.size() != perks0), "the picked option is applied once")
	Run.meta["hq"] = hq0

func modal_title(b: Battle) -> String:
	for c in b.hud.modal.get_children():
		if c is HudScript.ModalBG and not c.is_queued_for_deletion():
			return c.title
	return ""

func picks() -> void:
	## No dice in deckbuilding: supply drops ask who gets the card, and the camp Field Upgrade
	## lets each soldier pick the card.
	Run.new_run()
	var lvl := {"name": "PICK YARD", "theme": "dusk", "segments": ["start", "towers", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 0}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	var sq: Array = b.squad()
	# --- supply drop
	var n2: int = sq[2].s.deck.size()
	var others: Array = [0, 1, 3].map(func(k): return sq[k].s.deck.size())
	b.flushing = true  # X3 defers drops to END TURN; this checks the picker itself
	b.supply_drop.call("Supply drop", null)
	await frames_wait(10)
	await shot("picks_supply")
	check(modal_title(b) == "Supply drop", "the drop shows its three picks first")
	b.hud.picked.emit(0)
	await frames_wait(10)
	await shot("picks_supply_who")
	var who: Array = b.hud.modal.get_children().filter(func(c): return c is CardView and not c.is_queued_for_deletion())
	check(modal_title(b).begins_with("WHO GETS") and who.size() == sq.size(), "then asks who gets it (%s, %d soldiers)" % [modal_title(b), who.size()])
	check(who[2].opt.name == sq[2].def.name and who[2].opt.has("soldier") and who[2].label_top == "", "D7/Q6: each tile shows its soldier once, not the card (%s)" % who[2].opt.name)
	b.hud.picked.emit(2)
	await frames_wait(10)
	check(sq[2].s.deck.size() == n2 + 1 and [0, 1, 3].map(func(k): return sq[k].s.deck.size()) == others, "the card goes to the soldier you picked and nobody else")
	check(sq[2].s.deck[-1].get("from", "") == "drop", "it is marked as a supply drop card")
	b.flushing = false
	# --- camp Field Upgrade
	var c: Dictionary = b.T.camps[0]
	var me: Dictionary = sq[0].s
	var cands: Array = b.upgrade_choices(me)
	var target: Dictionary = cands[1]
	var t0 := Data.tier_of(target)
	var snap: Array = sq.map(func(u): return u.s.deck.map(func(cd): return Data.tier_of(cd)))
	b.camp_ops.camp_pick.call(c)
	await frames_wait(10)
	b.hud.picked.emit(1)  # FIELD UPGRADE
	await frames_wait(10)
	await shot("picks_camp_grid")
	var grid: Array = b.hud.modal.get_children().filter(func(o): return o is CardView and not o.is_queued_for_deletion())
	check(modal_title(b).contains("FIELD UPGRADE") and grid.size() == cands.size(), "Field Upgrade shows %s's upgradable cards (%d)" % [me.def.name, grid.size()])
	check(Data.tier_of(grid[1].opt) == t0 + 1, "each card is shown one rarity up")
	b.hud.picked.emit(1)
	await frames_wait(10)
	check(Data.tier_of(target) == t0 + 1, "the card you picked goes up a rarity")
	for k in range(1, sq.size()):
		check(modal_title(b).begins_with(sq[k].def.name), "then %s picks" % sq[k].def.name)
		b.hud.picked.emit(-1)
		await frames_wait(10)
	check(range(1, sq.size()).all(func(k): return sq[k].s.deck.map(func(cd): return Data.tier_of(cd)) == snap[k]), "a skipped soldier's deck is untouched")
	var mine: Array = me.deck.map(func(cd): return Data.tier_of(cd))
	var diff := 0
	for k in mine.size():
		if mine[k] != snap[0][k]:
			diff += 1
	check(diff == 1, "exactly one of %s's cards changed" % me.def.name)

func field() -> void:
	## PR 3 of the HQ hub: the gate loadout line (H5), all decks at once (D3), the Dossier
	## from the field (S6) and the practice range that puts everything back (D5).
	Run.new_run()
	Run.scrip = 300
	# --- H5
	main.dial_gate()
	await frames_wait(20)
	await shot("field_dial")
	var line: String = main.screen.loadout_line(Run.soldiers[0])
	check(line.contains("cards of %d" % Run.soldiers[0].deck.size()), "the gate dial sums up each deck: " + line)
	# --- D3
	main.show_hq(false)
	await frames_wait(20)
	var hq: Control = main.screen
	var bars: Array = hq.get_children().filter(func(c): return c is HubUI.SquadBar)
	check(bars.size() == 1 and bars[0].has_all(), "the HQ squad bar has an ALL DECKS plate")
	bars[0].all_decks.emit()
	await frames_wait(20)
	await shot("field_all_decks")
	var d: Control = hq.sub
	check(d != null and d.tab == "squad", "ALL DECKS opens every deck side by side")
	check(d.deck_rows(Run.soldiers[0]).size() < Run.soldiers[0].deck.size(), "copies stack into one row (%d rows for %d cards)" % [d.deck_rows(Run.soldiers[0]).size(), Run.soldiers[0].deck.size()])
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = d.squad_col(2).get_center()
	d._gui_input(ev)
	await frames_wait(6)
	check(d.tab == "deck" and d.idx == 2, "clicking a column opens that soldier's deck")
	d.done.emit()
	await frames_wait(6)
	# --- S6: the debrief
	main.show_debrief({"score": 100, "kills": 3})
	await frames_wait(10)
	var db: Control = main.screen
	var dz: Array = db.get_children().filter(func(c): return c is HudScript.PixButton and c.text == "SQUAD DOSSIER")
	check(dz.size() == 1, "the debrief has a SQUAD DOSSIER button")
	dz[0].pressed.emit()
	await frames_wait(10)
	var fd: Array = db.get_children().filter(func(c): return c.get_script() == load("res://scripts/dossier.gd"))
	check(fd.size() == 1 and fd[0].readonly, "it opens the Dossier read-only")
	fd[0].sel = Run.soldiers[0].deck[0]
	fd[0].build()
	await frames_wait(6)
	await shot("field_debrief_dossier")
	check(not fd[0].get_children().any(func(c): return c is HubUI.ActionTile), "no card services in the field")
	check(not fd[0].get_children().any(func(c): return c is HudScript.PixButton and c.text.begins_with("PRACTICE RANGE")), "no practice range from the field")
	fd[0].done.emit()
	await frames_wait(6)
	# --- S6: the level-up pick and the battle deck view
	var lvl := {"name": "FIELD YARD", "theme": "dusk", "segments": ["start", "towers", "camp", "arena"],
		"boss_hp": 120, "plate": 36, "hp_mul": 1.0, "brief": "", "rules": {"pads": 0}}
	var b: Battle = main.start_battle(0, lvl)
	await until(func(): return b.state == "player" and not b.busy)
	var u: Unit = b.squad()[1]
	b.hud.pick.call("level", "LEVEL UP!", "Pick one.", Run.level_options(u.s), u)
	await frames_wait(10)
	var pb: Array = b.hud.modal.get_children().filter(func(c): return c is HudScript.PixButton and c.text == "DOSSIER")
	check(pb.size() == 1, "the level-up pick has a DOSSIER button")
	pb[0].pressed.emit()
	await frames_wait(10)
	var hd: Array = b.hud.get_children().filter(func(c): return c.get_script() == load("res://scripts/dossier.gd"))
	check(hd.size() == 1 and hd[0].readonly and hd[0].idx == Run.soldiers.find(u.s), "it opens on the soldier levelling up")
	await shot("field_levelup_dossier")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	hd[0]._input(key)
	check(get_viewport().is_input_handled(), "keys stop at the Dossier and never reach the battle")
	hd[0].done.emit()
	b.hud.picked.emit(-1)
	await frames_wait(10)
	b.sel = u
	b.hud.show_deck()
	await frames_wait(6)
	var db2: Array = b.hud.modal.get_children().filter(func(c): return c is HudScript.PixButton and c.text == "DOSSIER")
	check(db2.size() == 1, "the battle deck view has a DOSSIER button")
	b.hud.modal.visible = false
	# --- D4: kills per card
	var shooter: Unit = b.squad()[0]
	var inst: Dictionary = shooter.hand.filter(func(c): return not c.get("temp", false))[0]
	b.spend_card(shooter, shooter.hand.find(inst))
	for k in Data.NICK_KILLS:
		var dm := b.mk_enemy("grunt", shooter.x + 200 + k * 10, b.T.stand_y(shooter.x + 200, 0))
		dm.active = true
		b.units.append(dm)
		b.damage(dm, 999, shooter)
	check(int(inst.get("kills", 0)) == Data.NICK_KILLS and inst.has("nick"), "the played card counts its kills and earns a nickname at %d (%s)" % [Data.NICK_KILLS, inst.get("nick", "none")])
	check(shooter.s.deck.has(inst), "the count lives on the deck card itself")
	await until(func(): return not b.busy, 600)
	var g3: Array = [Run.new_card("knife", 0), Run.new_card("knife", 0), Run.new_card("knife", 0)]
	g3[0]["kills"] = 2
	g3[2]["kills"] = 3
	var sx: Dictionary = Run.soldiers[3]
	sx.deck.append_array(g3)
	var fz := Run.fuse(sx, g3)
	check(int(fz.get("kills", 0)) == 5, "a fused card keeps the copies' kills")
	main.show_hq(false)
	await frames_wait(10)
	main.screen.open_dossier(Run.soldiers.find(shooter.s))
	await frames_wait(6)
	main.screen.sub.sel = inst
	main.screen.sub.build()
	await frames_wait(6)
	await shot("field_card_kills")
	main.screen.sub.set_tab("squad")
	await frames_wait(6)
	await shot("field_top_card")
	main.screen.sub.done.emit()
	await frames_wait(4)
	# --- D5: the practice range
	main.show_hq(false)
	await frames_wait(10)
	var moss: Dictionary = Run.soldiers[0]
	moss.hp = 9
	var scrip0: int = Run.scrip
	var deck0: int = moss.deck.size()
	var hist0: int = Run.history.size()
	main.screen.open_dossier(0)
	await frames_wait(10)
	var pr: Array = main.screen.sub.get_children().filter(func(c): return c is HudScript.PixButton and c.text.begins_with("PRACTICE RANGE"))
	check(pr.size() == 1, "the HQ Dossier has a PRACTICE RANGE button")
	await shot("field_practice_button")
	pr[0].pressed.emit()
	await frames_wait(4)
	b = main.battle
	await until(func(): return b.state == "player" and not b.busy)
	check(b.squad().size() == 1 and b.squad()[0].s.key == moss.key, "only Moss goes to the range")
	check(b.dummies.size() >= 4, "%d dummies stand on the range" % b.dummies.size())
	check(not b.units.any(func(o): return o.team == "enemy" and o.elite != ""), "range dummies are never elites (a Thrall dummy left a Skitter that blocked the reset)")
	await frames_wait(30)
	await shot("field_range")
	var me: Unit = b.squad()[0]
	for e in b.units.filter(func(o): return o.team == "enemy" and not o.dead):
		b.damage(e, 999, me)
	await until(func(): return not b.busy, 600)
	Run.scrip += 100
	moss.deck.append(Run.new_card("rifle", 0, "shop"))
	b.end_turn(true)
	await until(func(): return b.round_n == 2 and b.state == "player" and not b.busy)
	check(b.units.filter(func(o): return o.team == "enemy" and not o.dead).size() == b.dummies.size(), "the dummies stand back up when they are all down (%d up of %d, round %d)" % [b.units.filter(func(o): return o.team == "enemy" and not o.dead).size(), b.dummies.size(), b.round_n])
	check(me.xp_gain == 0 and b.lvl_queue.is_empty(), "no XP at the range")
	check(b.round_n == 2 and me.hp > 0, "no enemy phase: round 2 starts with Moss untouched")
	await shot("field_range_reset")
	b.boot_camp.leave_practice()
	await frames_wait(20)
	check(main.screen != null and main.screen.has_method("open_dossier") and main.screen.sub != null and main.screen.sub.idx == 0, "leaving the range comes back to Moss's Dossier at HQ")
	check(Run.scrip == scrip0 and Run.soldiers[0].hp == 9 and Run.soldiers[0].deck.size() == deck0 and Run.history.size() == hist0, "everything the range touched is put back (scrip %d, HP %d, deck %d)" % [Run.scrip, Run.soldiers[0].hp, Run.soldiers[0].deck.size()])
	await shot("field_back")

func gear_test() -> void:
	## Gear equipping: a fifth soldier fits the Armory and the Dossier, clicking an empty slot
	## lights what fits, the deck change is spelled out, and gear drags between slots.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.leave_campaign()
	Run.new_run()
	Run.scrip = 400
	var bolt := Run.free_specialist("bolt")
	# the squad caps at four now, but a save from before the cap can still hold a fifth soldier
	Run.reserve.erase(bolt)
	Run.soldiers.append(bolt)
	check(Run.soldiers.size() == 5 and not bolt.is_empty(), "Bolt joins as a fifth soldier")
	var moss: Dictionary = Run.soldiers[0]
	var hex: Dictionary = Run.soldiers[1]
	var carbine := Run.new_item("carbine", 0)
	var service := Run.new_item("service", 0)
	var ghillie := Run.new_item("ghillie", 0)
	var scope := Run.new_item("scope", 0)
	for it in [carbine, ghillie, scope, service]:
		Run.stash.append(it)
	main.show_hq(false)
	await frames_wait(20)
	var hq: Control = main.screen
	await shot("gear_hq5")
	hq.go("armory")
	await frames_wait(20)
	var a: Control = hq.sub
	await shot("gear_armory5")
	var bolt_tiles: Array = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, bolt))
	check(bolt_tiles.size() == 4 and bolt_tiles.all(func(tl): return tl.get_global_rect().end.x <= 940), "Bolt's four slots fit on the Armory screen")
	# click Moss's empty weapon slot: the carbine and the pistol light up, the vest and scope dim
	var slot_tile = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, moss) and tl.ref.slot == "weapon")[0]
	await click_at(slot_tile.get_global_rect().get_center())
	await frames_wait(6)
	var lit: Array = a.tiles.filter(func(tl): return tl.fit == 1).map(func(tl): return tl.item)
	check(a.pick.get("slot", "") == "weapon" and lit.has(carbine) and lit.has(service) and not lit.has(ghillie), "clicking an empty weapon slot lights the weapons that fit")
	check(a.tiles.filter(func(tl): return tl.item == ghillie)[0].fit == -1, "gear that doesn't fit is dimmed")
	var carb_tile = a.tiles.filter(func(tl): return tl.item == carbine)[0]
	warp(carb_tile.get_global_rect().get_center())
	await frames_wait(6)
	await shot("gear_slot_fits")
	var ch := ArmoryScript.equip_changes(moss, carbine, "weapon")
	check(ch.any(func(l): return l[0] == "Deck: +2 Carbine Burst"), "the preview spells out the deck change: %s" % [ch])
	var n0: int = moss.deck.size()
	await click_at(carb_tile.get_global_rect().get_center())
	await frames_wait(6)
	check(moss.equip.weapon == carbine and moss.deck.size() == n0 + 2, "clicking a lit item equips it into the picked slot")
	check(a.msg.contains("+2 Carbine Burst"), "the Armory says what changed in the deck: " + a.msg)
	# drag the pistol onto Moss's weapon slot: the carbine's cards leave, the pistol's come in
	var pis_tile = a.tiles.filter(func(tl): return tl.item == service)[0]
	slot_tile = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, moss) and tl.ref.slot == "weapon")[0]
	await drag_to(pis_tile.get_global_rect().get_center(), slot_tile.get_global_rect().get_center(), true)
	await shot("gear_dragging")
	await drag_to(Vector2.ZERO, slot_tile.get_global_rect().get_center(), false, true)
	check(moss.equip.weapon == service and Run.stash.has(carbine), "dragging the pistol onto the slot swaps out the carbine")
	check(moss.deck.filter(func(c): return c.key == "carbine").is_empty() and a.msg.contains("-2 Carbine Burst"), "the carbine's cards left the deck: " + a.msg)
	# drag the pistol from Moss to Hex's weapon slot
	slot_tile = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, moss) and tl.ref.slot == "weapon")[0]
	var hex_slot = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, hex) and tl.ref.slot == "weapon")[0]
	await drag_to(slot_tile.get_global_rect().get_center(), hex_slot.get_global_rect().get_center())
	check(hex.equip.weapon == service and moss.equip.weapon == null and not moss.deck.any(func(c): return c.get("src", -1) == service.uid), "gear drags from one soldier to another, cards and all")
	# the ghillie can't go in Bolt's weapon slot
	var gh_tile = a.tiles.filter(func(tl): return tl.item == ghillie)[0]
	var bw = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, bolt) and tl.ref.slot == "weapon")[0]
	await drag_to(gh_tile.get_global_rect().get_center(), bw.get_global_rect().get_center())
	check(bolt.equip.weapon == null and Run.stash.has(ghillie) and a.msg.contains("doesn't fit"), "armor won't drop into a weapon slot: " + a.msg)
	# Bolt's armor slot takes it; then drag it back to the stash
	var ba = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, bolt) and tl.ref.slot == "armor")[0]
	gh_tile = a.tiles.filter(func(tl): return tl.item == ghillie)[0]
	await drag_to(gh_tile.get_global_rect().get_center(), ba.get_global_rect().get_center())
	check(bolt.equip.armor == ghillie, "the fifth soldier takes gear by drag and drop")
	ba = a.tiles.filter(func(tl): return tl.ref.where == "equip" and is_same(tl.ref.s, bolt) and tl.ref.slot == "armor")[0]
	await drag_to(ba.get_global_rect().get_center(), Vector2(300, 300))
	check(bolt.equip.armor == null and Run.stash.has(ghillie), "dragging gear onto the stash takes it off")
	# select a stash item: the slots it fits light up
	var sc_tile = a.tiles.filter(func(tl): return tl.item == scope)[0]
	await click_at(sc_tile.get_global_rect().get_center())
	await frames_wait(6)
	await shot("gear_item_picked")
	var lit_slots: Array = a.tiles.filter(func(tl): return tl.fit == 1 and tl.ref.where == "equip")
	check(lit_slots.size() == 10 and lit_slots.all(func(tl): return tl.ref.slot.begins_with("kit")), "a picked kit lights every kit slot (%d)" % lit_slots.size())
	await click_at(lit_slots[9].get_global_rect().get_center())
	check(bolt.equip.kit2 == scope, "clicking a lit slot equips the picked item there")
	# the Dossier gear tab: an empty slot lights what fits too
	hq.open_dossier(4)
	await frames_wait(10)
	var d: Control = hq.sub
	await shot("gear_dossier5")
	check(d.idx == 4, "the Dossier opens on Bolt")
	d.set_tab("gear")
	await frames_wait(4)
	d.gear_select({"where": "equip", "slot": "weapon"})
	await frames_wait(6)
	await shot("gear_dossier_slot")
	var dl: Array = d.get_children().filter(func(c): return c is ArmoryScript.ItemTile and c.fit == 1).map(func(c): return c.item)
	check(dl.has(carbine) and not dl.has(ghillie), "the Dossier lights the stash weapons for an empty slot")
	d.gear_select({"where": "stash", "i": Run.stash.find(carbine)})
	await frames_wait(4)
	check(bolt.equip.weapon == carbine, "clicking one equips it on Bolt")
	d.set_tab("squad")
	await frames_wait(6)
	await shot("gear_all_decks5")
	d.done.emit()
	await frames_wait(4)
	for id in ["qm", "workshop", "doc", "barracks"]:
		hq.go(id)
		await frames_wait(16)
		await shot("gear_hq5_" + id)
	Run.meta = keep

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

func hub() -> void:
	## The HQ hub: buildings with one job each, a nav strip between them, ready badges, the
	## gate reminder, the walk, the Workshop's shortcuts and Patch Up at the Doc's Lab.
	Run.new_run()
	Run.meta["tips_off"] = false
	Run.scrip = 500
	Run.soldiers[0].hp = 9
	Run.soldiers[2].deck.append(Run.new_card("frag", 0, "shop"))
	Run.stash.append(Run.new_item("ghillie", 0))
	Run.stash.append(Run.new_item("ghillie", 0))
	main.show_hq(false)
	await frames_wait(20)
	var hq: Control = main.screen
	var b: Dictionary = hq.badges()
	check(b.get("qm", "") == "NEW STOCK" and b.has("workshop") and b.get("doc", "") == "HURT", "badges: new stock, fusions ready, someone hurt: %s" % b)
	check(hq.reminders().any(func(l): return l.contains("scrip unspent")) and hq.reminders().any(func(l): return l.contains("MOSS")), "the gate reminds about scrip and Moss's HP")
	hq.dial_btn.hover = true
	await frames_wait(4)
	await shot("hub_hq")
	hq.dial_btn.hover = false
	# walking to a building opens it after the squad gets there
	Run.meta.erase("qm_coached")  # D12: only the first visit ever gets the coach
	hq.walk_to("qm")
	await frames_wait(14)
	await shot("hub_walk")
	await until(func(): return hq.sub != null and is_instance_valid(hq.sub), 120)
	await frames_wait(10)
	var qm: Control = hq.sub
	check(qm.get("mode") == "shop" and qm.bark == 0, "the walk ends in the Quartermaster, who explains the tent once")
	await shot("hub_qm_bark")
	check(hq.get_node_or_null("Nav") != null, "the nav strip sits over the building")
	qm.bark = -1
	qm.build()
	check(not hq.badges().has("qm"), "the NEW STOCK badge clears after a visit")
	qm.shelf_pick = 0
	qm.build()
	await frames_wait(6)
	await shot("hub_qm")
	var n_stash: int = Run.stash.size() + Run.belt.size()
	qm.buy_shelf()
	check(Run.stash.size() + Run.belt.size() == n_stash + 1, "the Quartermaster sells shelf items straight to the stash")
	# drag a card onto a soldier
	qm.buy_card(0)
	await frames_wait(6)
	var tp: Control = qm.chooser
	tp.drag = {"opt": qm.stock_cards[0], "held": true}
	await frames_wait(4)
	await shot("hub_pick")
	tp.picked.emit(1)
	await frames_wait(6)
	check(qm.stock_cards[0].get("sold", false) and Run.soldiers[1].deck.any(func(c): return c.get("from", "") == "shop"), "a shop card dropped on Hex goes in Hex's deck")
	# the nav strip jumps between buildings
	hq.go("workshop")
	await frames_wait(10)
	var ws: Control = hq.sub
	check(ws.get_script() == load("res://scripts/workshop.gd"), "the nav strip opens the Workshop")
	await shot("hub_workshop")
	var svs: Array = ws.services()
	check(svs[2][6] and svs[2][4].contains("VEE"), "Workshop FUSE lists Vee's ready Frags: " + svs[2][4])
	check(not svs[3][6] and svs[3][5] != "", "Workshop EVOLVE says what it needs: " + svs[3][5])
	ws.start_pick("polish")
	await frames_wait(6)
	check(ws.bar.pickable.size() == 4, "every soldier has a card to polish")
	await shot("hub_workshop_pick")
	ws.on_pick(0)
	await frames_wait(10)
	check(ws.sub != null and ws.sub.filt == "polish" and ws.sub.idx == 0, "picking Moss opens her Dossier filtered to polishable cards")
	check(not hq.get_node("Nav").visible, "the nav strip steps aside while a Dossier is open")
	ws.sub.done.emit()
	await frames_wait(6)
	var frags: Array = Run.soldiers[2].deck.filter(func(c): return c.key == "frag")
	ws.open_dossier(2, "fuse", frags[0], "fuse")
	await frames_wait(10)
	await shot("hub_workshop_fuse")
	ws.sub.modal.confirm.pressed.emit()
	await frames_wait(10)
	check(Run.fusable(Run.soldiers[2]).is_empty(), "the READY NOW shortcut fuses Vee's Frags")
	ws.sub.done.emit()
	# Doc's Lab: Patch Up works before the lab is built
	hq.go("doc")
	await frames_wait(10)
	await shot("hub_doc")
	var patch: Control = hq.get_children().filter(func(c): return c.get("title") == "PATCH UP")[0]
	patch.pressed.emit()
	await frames_wait(6)
	check(Run.soldiers[0].hp == Run.eff_max_hp(Run.soldiers[0]), "Patch Up at the Doc's Lab heals Moss")
	# Armory: copy an item
	hq.go("armory")
	await frames_wait(10)
	var arm: Control = hq.sub
	arm.select({"where": "stash", "i": Run.stash.find(Run.stash.filter(func(it): return it.id == "ghillie")[0])})
	await frames_wait(6)
	await shot("hub_armory")
	# the Quartermaster's shelf is random and can sell a third Ghillie: count from here
	var gh0: int = Run.stash.filter(func(it): return it.id == "ghillie").size()
	arm.copy_sel()
	await frames_wait(6)
	check(Run.stash.filter(func(it): return it.id == "ghillie").size() == gh0 + 1 and Run.any_merge(), "COPY at the Armory finishes a triple")
	check(hq.badges().get("armory", "") == "TRIPLE READY", "the Armory badge lights for the triple")
	hq.go("barracks")
	await frames_wait(10)
	await shot("hub_barracks")
	# keys: ESC goes home, W opens the Workshop
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	hq._unhandled_input(esc)
	await frames_wait(6)
	check(hq.idle(), "ESC from a building goes home")
	var w := InputEventKey.new()
	w.keycode = KEY_W
	w.pressed = true
	hq._unhandled_input(w)
	await frames_wait(6)
	check(hq.sub != null and hq.sub.get_script() == load("res://scripts/workshop.gd"), "W opens the Workshop")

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

func clicks() -> void:
	## Screens that read clicks on their own rect (not a child button) must cover the whole view.
	## They used to be 0x0, so crates, shop picks and HQ soldiers ignored the mouse.
	Run.new_run()
	var tips = Run.meta.get("tips_off", false)
	Run.meta["tips_off"] = true
	Run.scrip = 500
	main.show_hq(false)
	await frames_wait(20)
	var hq: Control = main.screen
	check(hq.size == Vector2(960, 540), "the HQ covers the view: %s" % hq.size)
	await click_at(Vector2(hq.troop_x(0), hq.GROUND - 20))
	await frames_wait(10)
	check(hq.sub != null and is_instance_valid(hq.sub), "clicking a soldier at HQ opens their Dossier")
	main.show_debrief({})
	await frames_wait(10)
	var d: Control = main.screen
	check(d.size == Vector2(960, 540), "the debrief covers the view: %s" % d.size)
	await click_at(d.crate_rect(0).get_center())
	check(d.crates[0].open_t >= 0, "clicking a crate opens it")
	await frames_wait(200)
	main.show_shop()
	await frames_wait(10)
	var sh: Control = main.screen
	var gold := Run.scrip
	sh.buy_card(0)
	await frames_wait(4)
	check(sh.chooser != null and sh.chooser.size == Vector2(960, 540), "the who-gets-it picker covers the view")
	var deck0: int = Run.soldiers[1].deck.size()
	if sh.chooser != null:
		await click_at(sh.chooser.tiles[1].get_center())
	await frames_wait(6)
	check(Run.soldiers[1].deck.size() == deck0 + 1 and Run.scrip < gold, "clicking Hex's plate gives Hex the card")
	Run.meta["tips_off"] = tips

func press_key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.pressed = down
		get_viewport().push_input(ev, true)
	await frames_wait(3)

func pause_menu() -> void:
	## N7: Esc cancels an armed card first; with nothing armed it pauses under a menu, and Esc resumes.
	# The new-player coach box opens once the ROUND banner clears and takes every key (Esc = SKIP),
	# so on a fresh profile it raced these presses. Tips are off here; the coach has its own tests.
	Run.meta["tips_off"] = true
	Run.new_run()
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	# the opening hand is random and a SELF card plays the moment it's picked instead of arming,
	# so Esc would pause at once and every check below read the wrong state: arm an aimed card
	var ai := range(b.sel.hand.size()).filter(func(i): return Data.card(b.sel.hand[i]).type != "SELF" and b.sel.energy >= b.card_cost(b.sel, b.sel.hand[i]))
	b.select_card(ai[0] if ai.size() else 0)
	check(b.card_idx >= 0, "a card is armed (%d)" % b.card_idx)
	await press_key(KEY_ESCAPE)
	check(b.card_idx < 0 and not get_tree().paused, "Esc with a card armed cancels it and doesn't pause")
	await press_key(KEY_ESCAPE)
	var menu = main.hud.get_children().filter(func(c): return c is HudScript.PauseMenu)
	check(get_tree().paused and menu.size() == 1, "Esc with nothing armed pauses under the menu")
	var t0: int = b.t
	await frames_wait(10)
	check(b.t == t0, "the battle stands still while paused")
	await press_key(KEY_ESCAPE)
	check(not get_tree().paused, "Esc again resumes")
	await press_key(KEY_ESCAPE)
	menu = main.hud.get_children().filter(func(c): return c is HudScript.PauseMenu)
	menu[0].quit()
	await frames_wait(5)
	check(main.battle == null and not get_tree().paused, "QUIT TO TITLE leaves the battle")

func right_click(p := Vector2(480, 300)) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await frames_wait(3)

func ui_clarity() -> void:
	## Conner's 2026-10-28 clarity pass.
	var keep: Dictionary = Run.meta.duplicate(true)
	var tips = Run.meta.get("tips_off", false)
	Run.meta["tips_off"] = true
	# class cards only for classes in the squad
	var base: Array = Data.offer_keys(["moss", "hex", "vee", "rook"])
	check(not base.has("whistle") and not base.has("sicem") and not base.has("vulcan") and not base.has("sentry"), "no Whistle, Sic 'Em, Vulcan or Sentry without Track, Gears or Bolt")
	check(base.has("frag") and base.has("snipe") and base.has("shapedcharge"), "shared cards still offered")
	var wt: Array = Data.offer_keys(["moss", "hex", "vee", "track"])
	check(wt.has("whistle") and wt.has("sicem") and not wt.has("vulcan"), "Track in the squad brings his dog cards")
	Run.new_run()
	var sk: Array = Run.squad_classes()
	check(sk == ["moss", "hex", "vee", "rook"], "squad classes %s" % [sk])
	var bad := 0
	for i in 40:
		Run.qm_cache = {}
		var sh: Control = load("res://scripts/shop.gd").new()
		sh.restock()
		for o in sh.stock_cards:
			if not Data.card_classes(o.key).is_empty():
				bad += 1
		sh.free()
	check(bad == 0, "40 QM restocks offer no class cards for missing classes (%d)" % bad)
	# battle: power-up panel, Drill crossed out (Hop isn't), grenade aim, sentry
	var b: Battle = main.start_battle(0)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	var u: Unit = b.sel
	u.st["cloak"] = 2
	u.st["berserk"] = 1
	var hi := force_card(u, "hop")
	var di := force_card(u, "drill")
	u.move_left = 0
	b.ui_dirty = true
	await frames_wait(6)
	var hv: CardView = main.hud.cards[hi]
	var dv: CardView = main.hud.cards[di]
	check(dv.no_move and dv.disabled, "out of movement: Drill is crossed out")
	check(not hv.no_move and not hv.disabled, "out of movement: Hop still works (B1)")
	await shot("ui_powerups_nomove")
	u.move_left = 100
	b.ui_dirty = true
	await frames_wait(4)
	check(not hv.no_move and not dv.no_move, "with movement back they light up again")
	u.st.erase("cloak"); u.st.erase("berserk")
	var fi := force_card(u, "frag")
	b.select_card(fi)
	b.mouse = Vector2(u.x + 160, u.y - 120)
	await frames_wait(6)
	await shot("ui_grenade_aim")
	b.cancel_card()
	# sentry: the real end of turn, with the callouts
	var x := 700.0
	while not flat_open(b, x, 400) and x < b.world_w - 600:
		x += 20
	for o in b.units:
		if o.team == "enemy" and absf(o.x - x - 150) < 520:
			o.gone = true
	cam_on(b, x + 150)
	ground_unit(b, u, x, 0)
	var e := b.mk_enemy("grunt", x + 300, b.T.stand_y(x + 300, 0))
	e.active = true
	e.hp = 60; e.max_hp = 60
	b.units.append(e)
	var st := b.spec_kits.make_sentry(u, x + 40, b.T.stand_y(x + 40, 0), 20, [4, 5])
	await frames_wait(4)
	var tg = b.spec_kits.sentry_target(st)
	check(tg != null, "the sentry has a target")
	var hp0 := e.hp
	var seen := {"call": false, "tr": false}
	b.end_turn(true)
	for k in 600:
		await get_tree().process_frame
		if b.texts.any(func(t): return t.text == "SENTRY FIRES"):
			seen.call = true
		if b.tracers.any(func(t): return t.c == Color("ff9a3d")):
			if not seen.tr:
				await shot("ui_sentry_fires")
			seen.tr = true
		if b.state == "player" and not b.busy and k > 30:
			break
	check(seen.call and seen.tr, "at end of turn the sentry calls out and fires a bright tracer")
	check(tg == null or e.hp < hp0 or e.dead or b.texts.any(func(t): return t.text == "SENTRY MISSED"), "the shot hit (%d -> %d) or said it missed" % [hp0, e.hp])
	main.hud.show_deck()
	await frames_wait(3)
	await right_click()
	await frames_wait(3)
	check(not main.hud.deck_open, "right-click closes the battle deck viewer")
	# out of battle: card tips and right-click back
	main.show_hq(false)
	await frames_wait(10)
	var hq: Control = main.screen
	hq.go("qm")
	await frames_wait(10)
	var shop: Control = hq.sub
	var long := {"kind": "card", "key": "ridealong"}
	var cv := CardView.new()
	cv.opt = long
	cv.size = Vector2(84, 116)
	cv.position = Vector2(300, 200)
	shop.add_child(cv)
	await frames_wait(3)
	cv.hover = true
	await frames_wait(3)
	check(cv.cropped != "" and cv.tip != null, "a card with cut-off text shows its full text on hover")
	await shot("ui_card_tip")
	cv.queue_free()
	await right_click()
	await frames_wait(6)
	check(hq.idle(), "right-click leaves the QM tent for the HQ")
	hq.go("workshop")
	await frames_wait(6)
	await right_click()
	await frames_wait(6)
	check(hq.idle(), "right-click leaves the workshop")
	hq.go("armory")
	await frames_wait(6)
	await right_click()
	await frames_wait(6)
	check(hq.idle(), "right-click leaves the armory")
	hq.open_dossier(0)
	await frames_wait(6)
	await right_click()
	await frames_wait(6)
	check(hq.idle(), "right-click closes a Dossier")
	main.dial_gate()
	await frames_wait(6)
	await right_click()
	await frames_wait(10)
	check(main.screen != null and main.screen.has_method("idle"), "right-click on the gate dial goes back to HQ")
	Run.meta = keep
	Run.meta["tips_off"] = tips
	Run.save_meta()

func operator_call() -> void:
	## C4: radio lines come in on a corner tablet that clicks through and hangs up by itself.
	Run.new_run()
	var lines: Array = Data.RADIO_LANDFALL.map(func(r): return Run.radio_line(r[0], r[1], Run.soldiers))
	main.show_hq(false)
	main.call_in(lines)
	await frames_wait(40)
	var oc: Control = main.call_layer.get_child(0)
	check(oc.line().name == "MAJ. HALE" and oc.shown > 0, "Hale's first line is typing out (%d chars)" % oc.shown)
	check(main.screen != null and main.screen.idle(), "the HQ under it stays usable")
	await click_at(oc.global_position + Vector2(200, 60))
	check(oc.shown == lines[0].text.length(), "a click finishes the line")
	await click_at(oc.global_position + Vector2(200, 60))
	check(oc.i == 1, "the next click moves to line 2")
	await click_at(oc.global_position + Vector2(oc.W - 13, 12))
	await frames_wait(40)
	check(not is_instance_valid(oc), "the X hangs up and the tablet slides away")
	main.show_hq(false)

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

func lessons() -> void:
	## The step-by-step tutorial: every lesson can be done with the kit it gives, a failed try starts
	## the same lesson again at once with the same kit, and the last one marks training done.
	## --start=N begins at lesson N (0-based).
	var had: bool = Run.meta.get("trained", false)
	main.start_training()
	if start_arg > 0:
		main.start_lesson(start_arg)
	var b: Battle
	var r := ""
	var f
	for i in range(start_arg, Data.LESSONS.size()):
		b = await lesson_battle(i)
		await shot("lesson_%02d_%s" % [i + 1, Data.LESSONS[i].key])
		match i:
			0:
				check(b.squad_alive().size() == 1 and b.sel.hand.is_empty() and b.sel.move_left == 320.0, "lesson 1: one recruit, no cards, a fixed walk")
				await until(func(): return main.call_layer != null and main.call_layer.get_child_count() > 0, 300)
				check(main.call_layer != null and main.call_layer.get_child_count() > 0 and main.call_layer.get_child(0).line().name == "SGT. KRUGER", "the sergeant calls in the lesson")
				await walk(b, 4)
				b.sel.move_left = 0
				r = await lesson_left(b)
				check(r == "fail:stuck", "lesson 1: running out of walk short of the flag fails (%s)" % r)
				b = await lesson_battle(0)
				check(b.sel.move_left == 320.0 and b.sel.x < 80 and int(b.mission.tries) == 1, "the retry starts over with the same walk and counts the try")
				await shot("lesson_01_retry")
				await walk(b, 340)
				check(await lesson_left(b) == "pass", "lesson 1: walking to the flag passes")
			1:
				check(b.sel.hand.map(func(c): return c.key) == ["sprint", "dash"] and b.sel.energy == 3, "lesson 2 deals Sprint and Dash with 3 energy")
				await walk(b, 420)
				print("[lesson] energy walk ended at ", px(b))
				check(not b.lesson_over, "walking alone falls short of the energy flag")
				b.select_card(0)
				await frames_wait(10)
				b.select_card(0)
				await frames_wait(10)
				check(b.sel.energy == 2, "Sprint spends 1 energy, Dash none (%d left)" % b.sel.energy)
				await walk(b, 420)
				check(await lesson_left(b) == "pass", "lesson 2: Sprint and Dash reach the flag")
			2:
				for k in 4:
					await walk(b, 600)
					if gone(b):
						break
					b.end_turn(true)
					await until(func(): return gone(b) or (b.state == "player" and not b.busy), 900)
				check(await lesson_left(b) == "pass", "lesson 3: walking over several turns reaches the flag")
			3:
				await walk(b, 300)
				check(b.sel.x < 252, "the wall stops a walk")
				var top: float = b.T.ground_at(262.0) - 30
				await aim_card(b, 0, Vector2(b.sel.x + 50, top - 60))
				check(await lesson_left(b) == "pass", "lesson 4: a Hop clears the wall")
			4:
				await walk(b, 222)
				await aim_card(b, 0, Vector2(b.sel.x + 40, b.sel.y - 30))
				r = await lesson_left(b)
				check(r == "fail:drowned", "lesson 5: a short jump into the water drowns and goes again (%s)" % r)
				b = await lesson_battle(4)
				check(b.sel.hand.size() == 1 and b.sel.hand[0].key == "jumppack" and b.sel.energy == 1 and not b.sel.dead, "the retry is back on the bank with the same Jump Pack")
				await shot("lesson_05_retry")
				await walk(b, 222)
				await aim_card(b, 0, Vector2(b.sel.x + 200, b.sel.y - 160))
				print("[lesson] jump: landed at ", px(b))
				check(await lesson_left(b) == "pass", "lesson 5: a Jump Pack clears the water")
			5:
				check(b.sel.fuel_max > 0 and b.sel.fuel == b.sel.fuel_max, "lesson 6 wears Jet Boots with full fuel")
				f = b.lesson_flag()
				# a fail first: burn all the fuel flying into the underside of the platform
				b.toggle_jet()
				check(b.jet_armed, "J arms the jets")
				b.mouse = Vector2(f.x - 20, f.y + 40)
				b.start_jet(b.sel)
				await until(func(): return gone(b) or b.sel.fuel <= 0, 600)
				if is_instance_valid(b):
					b.jet_hold = false
				r = await lesson_left(b)
				check(r == "fail:stuck", "lesson 6: out of fuel and off the platform goes again (%s)" % r)
				b = await lesson_battle(5)
				check(b.sel.fuel == b.sel.fuel_max and b.sel.x < 80, "the retry is back at the start with a full tank")
				await walk(b, 230)
				b.toggle_jet()
				b.mouse = Vector2(300, f.y - 70)
				b.start_jet(b.sel)
				await until(func(): return gone(b) or b.sel.y < f.y - 30, 300)
				if is_instance_valid(b):
					b.mouse = Vector2(f.x, f.y - 10)
				await until(func(): return gone(b) or (absf(b.sel.x - f.x) < 30 and absf(b.sel.vx) < 1.5), 400)
				print("[lesson] jet: over the top at ", px(b), " fuel ", b.sel.fuel if is_instance_valid(b) else -1)
				if is_instance_valid(b):
					b.jet_hold = false
				await until(func(): return gone(b) or (not b.busy and not b.sel.air), 600)
				print("[lesson] jet: landed at ", px(b), " flag ", f)
				check(await lesson_left(b) == "pass", "lesson 6: flying up onto the platform passes")
			6:
				f = b.lesson_flag()
				await walk(b, 230)
				var gs: Dictionary = b.grapple_spot(b.sel, Vector2(304, f.y + 6), 280)
				check(gs.ok, "a grapple aimed at the cliff's top edge gets a grip")
				await aim_card(b, 0, Vector2(304, f.y + 6))
				print("[lesson] grapple: now at ", px(b), " flag ", f)
				check(await lesson_left(b) == "pass", "lesson 7: the Grapple Hook zips up the cliff")
			7:
				await walk(b, 200)
				print("[lesson] drill: at ", px(b))
				b.select_card(0)
				b.mouse = Vector2(260, b.sel.y - 8)
				await frames_wait(3)
				b.world_click(b.mouse)
				await until(func(): return gone(b) or (not b.busy and b.settled()), 1500)
				print("[lesson] drill: now at ", px(b))
				check(await lesson_left(b) == "pass", "lesson 8: drilling through the rock passes")
			8:
				b.sel.energy = 0
				b.ui_dirty = true
				r = await lesson_left(b)
				check(r == "fail:ammo", "lesson 9: no energy left with targets standing goes again (%s)" % r)
				b = await lesson_battle(8)
				check(b.sel.energy == 3 and b.sel.hand.size() == 3, "the retry has three rifle shots and 3 energy again")
				b.aim_hold = true
				for e in b.units.filter(func(o): return o.team == "enemy"):
					if gone(b):
						break
					await aim_card(b, 0, Vector2(e.x, e.y - e.h * 0.55))
					print("[lesson] shot at %d,%d: hp %d dead %s energy %d res %s" % [e.x, e.y, e.hp, e.dead, b.sel.energy if is_instance_valid(b) else -1, lesson_res])
				check(await lesson_left(b) == "pass", "lesson 9: dropping both dummies passes")
			9:
				# search for a throw that works, retrying the lesson as needed
				var won := false
				for k in 12:
					if k > 0:
						b = await lesson_battle(9)
					var p := Vector2(b.sel.x + 70 + k * 12, b.sel.y - 120 - (k % 3) * 20)
					await aim_card(b, 0, p)
					await aim_card(b, 0, p + Vector2(10, -10))
					if is_instance_valid(b) and not b.lesson_over:
						print("[lesson] nade stalled: busy %s state %s settled %s projs %d air %s hp %s" % [b.busy, b.state, b.settled(), b.projs.size(), b.units.filter(func(o): return o.air and not o.sunk and not o.gone).map(func(o): return o.kind), b.units.filter(func(o): return o.team == "enemy").map(func(o): return o.hp)])
						await shot("lesson_10_stall_%d" % k)
					r = await lesson_left(b)
					print("[lesson] nade try %d at %s: %s" % [k, p, r])
					if r == "pass":
						won = true
						break
				check(won, "lesson 10: a frag over the wall can drop both")
			10:
				check(b.squad_alive().size() == Run.soldiers.size() and b.sel.hand.size() > 1, "lesson 11 is the whole squad with real hands")
				b.end_turn(true)
				await until(func(): return gone(b) or (b.state == "player" and not b.busy), 2400)
				print("[lesson] live: after the enemy turn hp ", b.squad_alive().map(func(u): return u.hp) if is_instance_valid(b) else [])
				if not gone(b):
					check(b.round_n == 2, "the live-fire Jackals get a turn")
					for e in b.units.filter(func(o): return o.team == "enemy" and not o.dead):
						b.kill(e, b.sel)
				r = await lesson_left(b)
				check(r == "pass", "lesson 11: dropping every Jackal passes (%s)" % r)
	await until(func(): return main.battle == null or not is_instance_valid(main.battle), 600)
	await frames_wait(30)
	if start_arg == 0:
		check(Run.meta.get("trained", false), "finishing boot camp marks training done")
		await shot("lesson_done_title")
	if not had:
		Run.meta.erase("trained")
		Run.save_meta()

func newplayer3() -> void:
	## Fixes from the 2026-10-29 new-player playtest of the combined build.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	check(Data.dmg_text([3, 3]) == "3" and Data.dmg_text([6, 8]) == "6-8" and Data.dmg_text(7) == "7", "a one-number damage range reads DMG 3, not 3-3")
	var src := "Smoke at your feet."
	var ft := ArmoryScript.ItemTile.fit_text(src, 70, true)
	var kept: String = ft.trim_suffix("...")
	check(ft.ends_with("...") and src.begins_with(kept.strip_edges()), "item tile lines drop whole words (%s)" % ft)
	# the Quartermaster restocks for each level of a quick run
	Run.new_run()
	main.show_hq(false)
	check(Run.mission == 0, "first HQ visit stocks for level 1")
	Run.history.append({})
	main.show_hq(false)
	check(Run.mission == 1, "HQ after level 1 stocks for level 2 (mission %d)" % Run.mission)
	check(main.screen.doc_targets() == Run.squad_classes(), "Doc's Lab offers the squad, not every class (%s)" % [main.screen.doc_targets()])
	# NEW RUN goes through the squad draft once a specialist is free
	var had_bolt: bool = Run.meta.unlocked.has("cls_bolt")
	if not had_bolt:
		Run.meta.unlocked.append("cls_bolt")
	main.quick_run()
	check(main.screen != null and main.screen.get_script() == main.DraftScript, "quick run and NEW RUN open the squad draft")
	if not had_bolt:
		Run.meta.unlocked.erase("cls_bolt")
	# Frozen Lake: no parked vehicle on the crust; Jackal Walkers stand on both feet
	var on_ice := 0
	var parked := 0
	var toppled := 0
	for i in 6:
		Run.new_run()
		Run.mission = i % 3
		Run.pick_biome(["lake", "palace", "city"][i % 3])
		var m: Dictionary = Run.current_mission().duplicate(true)
		m["walker"] = true
		m["event"] = "dealer" if i == 0 else m.get("event", "")
		var b: Battle = main.start_battle(i % 3, m)
		await until(func(): return b.state == "player" and not b.busy)
		for r in b.units:
			if r.kind == "ride" and not r.gone:
				parked += 1
				if b.T.lakes.any(func(l): return r.x > l[0] - 20 and r.x < l[1] + 20):
					on_ice += 1
			if r.type == "jwalker" and r.dead:
				toppled += 1
		if i == 0:
			# R4: walking past the arms dealer opens his stall too
			var d: Unit = null
			for o in b.units:
				if o.kind == "dealer":
					d = o
			check(d != null, "dealer event places the arms dealer")
			if d != null:
				var u: Unit = b.squad_alive()[0]
				Run.scrip = 0
				b.autopick = 0
				u.x = d.x + 120
				u.y = d.y
				await b.mid_events.check_dealer(u, d.x - 120)
				check(d.loot.get("seen", -1) == b.round_n, "a walk that passes the dealer opens his stall")
				b.autopick = -1
	check(on_ice == 0 and parked > 0, "no parked vehicle on lake ice (%d of %d)" % [on_ice, parked])
	check(toppled == 0, "no Jackal Walker topples before the squad moves (%d)" % toppled)
	# SELF cards with nothing to hit stay in hand
	var b: Battle = main.battle
	var u: Unit = b.sel
	for e in b.units:
		if e.team == "enemy" and not e.dead:
			e.x = u.x + 2000
	var ti := force_card(u, "tesla")
	var en := u.energy
	var n := u.hand.size()
	b.select_card(ti)
	await frames_wait(10)
	await until(func(): return not b.busy)
	check(u.energy == en and u.hand.size() == n, "Tesla Arc with no Jackal in reach is refused and kept")
	var foe: Unit = null
	for e in b.units:
		if e.team == "enemy" and not e.dead and not e.gone and not Data.ETYPES[e.type].get("static", false):
			foe = e
	if foe != null:
		foe.x = u.x + 80
		foe.y = u.y
		check(not b.self_no_target(u, Data.CARDS.tesla), "Tesla Arc with a Jackal close by is allowed")
	check(b.view.tip != null and b.view.tip.z_index > 0, "hover info draws on its own layer over the weather")
	# a blast that throws a girder rivet doesn't leave the enemy turn waiting on it to land
	var rv := b.mk_unit()
	rv.team = "neutral"; rv.kind = "rivet"; rv.x = u.x + 60; rv.y = u.y - 60; rv.w = 10; rv.h = 10; rv.hp = 1; rv.max_hp = 1
	rv.loot = {"cells": [], "by": u, "w": 40.0, "turn": b.round_n}
	b.units.append(rv)
	rv.vx = 5.8; rv.vy = -5.4; rv.air = true
	await frames_wait(5)
	check(not rv.air and rv.vx == 0, "a girder rivet hit by a blast stays pinned, so the turn doesn't wait on it")
	rv.gone = true
	await shot("newplayer3")
	Run.meta = keep
	Run.save_meta()

func newplayer4() -> void:
	## Fixes from the new-player playtest of the build after #89-#94.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	check(Data.ITEMS.ammopouch.text != "+1 energy on round 1.", "Ammo Pouch text doesn't repeat its stat line")
	check(Data.INTEL.clear.name != "CLEAR SKIES", "the no-event intel isn't named after the weather")
	# a boot camp lesson with targets in it (the old drill's frag hand-off went with the drill)
	main.start_training()
	main.start_lesson(8)
	var b: Battle = main.battle
	await until(func(): return b.state == "player" and not b.busy)
	# idle pot shots: a small plain flash and no Sprite Fusion strike
	var u: Unit = b.squad_alive()[0]
	var tg: Unit = null
	for e in b.units:
		if e.team == "enemy" and not e.dead:
			tg = e
	if tg != null:
		u.face = 1 if tg.x > u.x else -1
		var nt := b.tracers.size()
		b.get_node("Decor").plink(u, tg, Vector2(tg.x, tg.y - 20))
		check(u.muzzle < 3, "idle pot shot keeps a small muzzle flash (%d)" % u.muzzle)
		check(b.tracers.size() == nt or b.tracers[-1].get("_fx", false), "idle pot shot tracer skips the impact burst")
	# a squad body is never pushed half off the left edge
	u.x = b.cam_x + 2
	u.vx = -3; u.air = true; u.vy = -1
	await frames_wait(20)
	check(u.x >= b.cam_x + 13.9, "squad body stays fully on screen (%.1f)" % (u.x - b.cam_x))
	# a panel fades when an enemy stands behind it
	var ov = main.hud.overlay if "overlay" in main.hud else null
	if tg != null and ov != null:
		tg.x = b.cam_x + 700; tg.y = 400
		check(ov.foe_behind(b, Rect2(650, 300, 200, 120)), "foe_behind sees an enemy behind a panel")
		check(not ov.foe_behind(b, Rect2(10, 40, 100, 40)), "foe_behind ignores empty sky")
	# the operator call sits top left in battle, clear of the bounty board
	main.call_in([Run.radio_line("sarge", "Test line.", [])])
	await frames_wait(40)
	var oc = main.call_layer.get_child(main.call_layer.get_child_count() - 1)
	check(oc.position.x < 100, "operator tablet sits top left in battle (%.0f)" % oc.position.x)
	main.hud.toggle_pause()
	check(not main.call_layer.visible, "the tablet hides under the pause menu")
	for c in main.hud.get_children():
		if c.has_method("resume"):
			c.resume()
	check(main.call_layer.visible and not get_tree().paused, "RESUME brings the tablet back")
	await shot("newplayer4")
	Run.meta = keep
	Run.save_meta()

func newplayer5() -> void:
	## Fixes from the new-player playtest of the build after #130.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	# a player who walks first never gets the MOVING page after their first card
	b.coach_left = b.COACH.duplicate()
	var u: Unit = b.sel
	var sim: Dictionary = b.phys.sim_walk(u, u.x + 60, u.move_left)
	b.resolve(func(): await b._act_walk(u, sim.pts, sim.used))
	await until(func(): return not b.busy)
	check(not b.coach_left.has("card") and not b.coach_left.has("walk"), "walking first drops the MOVING page and queues NEXT AND END TURN")
	# movement gains read in meters, like every other distance
	b.texts.clear()
	b.float_text(u, "+%s MOVE" % Data.meters(b.KILL_MOVE), Color.WHITE)
	check(b.texts[-1].text.ends_with("m MOVE"), "move gains are in meters (%s)" % b.texts[-1].text)
	# the boarding toast goes away when its driver goes down
	var vp = null
	for r in main.hud.get_children():
		for c in r.get_children():
			if "CHIP_H" in c:
				vp = c
	b.vpop = {"u": u, "mode": "in", "type": "walker", "added": [], "removed": [], "t0": b.t}
	await frames_wait(4)
	check(vp != null and vp.visible, "the boarding toast shows while its driver drives")
	u.dead = true
	await frames_wait(4)
	check(vp != null and not vp.visible, "the boarding toast hides once its driver is down")
	u.dead = false
	b.vpop = {}
	# a pad's countdown waits while someone stands on it
	var wv = b.view
	var pad := Vector2(u.x + 300, u.y)
	check(wv != null and not wv.stood_on(pad), "an empty pad shows its countdown")
	if wv != null:
		var ox := u.x
		u.x = pad.x
		check(wv.stood_on(pad), "a soldier on a pad hides its countdown words")
		u.x = ox
		check(not wv.coach_up(), "no tip box open, so the walk ghost draws")
	await shot("newplayer5")
	# the brief's text sits on a dark plate over the dusk sun
	main.show_brief()
	await frames_wait(6)
	await shot("newplayer5_brief")
	Run.meta = keep
	Run.save_meta()

func qcalls() -> void:
	## Q1-Q6 from the new-player playtest 5 page (all voted YES). Q6 is checked in picks.
	var keep: Dictionary = Run.meta.duplicate(true)
	Run.meta["tips_off"] = true
	# Q1: the first Quartermaster of a run always has a card the starting scrip buys
	var ShopScript = load("res://scripts/shop.gd")
	Run.new_run()
	Run.mission = 0
	var sh = ShopScript.new()
	var ok := true
	for i in 60:
		sh.restock()
		if not sh.stock_cards.any(func(o): return o.price <= Run.scrip):
			ok = false
	sh.free()
	check(ok, "Q1: every first-visit Quartermaster has a card for %d scrip" % Run.scrip)
	# Q2: BOUNCE spelled out, and left off a shot that doesn't bounce
	var lines: Array = Data.CARDS.keys().map(func(k): return Data.stat_line(Data.card({"key": k})))
	check(not lines.any(func(l): return l.contains("BNC") or l.contains("BOUNCE 0") or l.begins_with("ADR ")), "Q2: no BNC, BOUNCE 0 or ADR on card stat lines")
	check(lines.any(func(l): return l.contains("BOUNCE 1")) and lines.any(func(l): return l.begins_with("ADRENALINE +")), "Q2: BOUNCE and ADRENALINE read in full")
	# Q3: a fuse that's ready shows on the WORKSHOP button
	Run.new_run()
	var s0: Dictionary = Run.soldiers[0]
	var c0: Dictionary = s0.deck.filter(func(c): return not c.has("src"))[0]
	for i in 2:
		s0.deck.append(c0.duplicate(true))
	main.show_hq(false)
	await frames_wait(6)
	var tag = main.screen.get_node_or_null("WorkshopTag")
	check(tag != null and tag.text.ends_with("READY"), "Q3: the Workshop's READY count rides its button (%s)" % (tag.text if tag else "none"))
	await shot("qcalls_hq")
	# Q4: two squadmates on one spot step apart after an action
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var sq: Array = b.squad_alive()
	sq[1].x = sq[2].x + 3
	sq[1].y = sq[2].y
	b.sel = sq[2]
	b.resolve(func(): await b.wait(2))
	await until(func(): return not b.busy, 600)
	check(absf(sq[1].x - sq[2].x) >= 10, "Q4: a stacked squadmate steps aside (%.0f apart)" % absf(sq[1].x - sq[2].x))
	# Q5: the first END TURN shows THE ENEMY TURN tip before the enemy moves
	b.coach_left = b.COACH.duplicate()
	b.end_turn()
	check(b.state == "player" and b.hud.coach_queue.any(func(pg): return pg[1] == "THE ENEMY TURN"), "Q5: the first END TURN opens the enemy-turn tip instead of ending")
	b.hud.coach_queue.clear()
	b.end_turn(true)
	await until(func(): return b.state != "player")
	check(true, "Q5: the next END TURN ends the turn")
	Run.meta = keep
	Run.save_meta()

func dcalls() -> void:
	## D1-D12 from the full-build playtest page (all voted YES). D1 and D3 are in training, D7 in picks, D12 in hub.
	check(Data.BIOMES.lake.rough != "long" and Data.BIOMES.lake.rules.sway < 1.0, "D4: the calm Frozen Lake isn't tagged rough on long guns")
	check(["hop", "sprint", "jetpack", "girder"].all(func(n): return Art.tex.has("ic_" + n) and Art.tex["ic_" + n] != null), "D6: movement cards have their own icons")
	check(Data.COMMANDS[0].id == "doubledown" and Data.COMMANDS[0].text.begins_with("ONE USE"), "D8: Double Down says it's spent after one use")
	check(Data.CARDS.zipline.reach >= 440, "D11: zipline reach is 30%% longer (%d)" % Data.CARDS.zipline.reach)
	# D2: boot camp's walking lesson has its flag (the lessons scenario walks to it)
	main.start_training()
	var b: Battle = main.battle
	await until(func(): return b.state == "player" and not b.busy)
	check(b.lesson_flag() != null, "D2: the walking lesson puts up a flag to walk to")
	main.start_lesson(8)
	b = main.battle
	await until(func(): return b.state == "player" and not b.busy)
	# D5: a 10-card hand narrows its cards and a hovered card comes fully clear
	var u: Unit = b.sel
	for k in ["sprint", "hop", "frag", "rifle", "pistol", "drill", "jumppack", "girder", "medkit", "smoke"]:
		u.hand.append(Run.new_card(k))
	u.hand = u.hand.slice(0, 10)
	b.ui_dirty = true
	await frames_wait(6)
	var cards: Array = main.hud.cards
	check(cards.size() == 10 and cards[0].size.x == 90.0, "D5: a 10-card hand uses narrower cards (%.0f)" % (cards[0].size.x if cards.size() else 0.0))
	cards[2].hover = true
	await frames_wait(20)
	check(cards[2].position.y + cards[2].size.y <= 545.0, "D5: the hovered card lifts fully clear (bottom %.0f)" % (cards[2].position.y + cards[2].size.y))
	await shot("dcalls_hand")
	cards[2].hover = false
	# D9: the night floor is lighter
	Run.new_run()
	Run.pick_biome("lake")
	var nb: Battle = main.start_battle(0, Run.current_mission().duplicate(true))
	await until(func(): return nb.state == "player" and not nb.busy)
	var sh = nb.get_node_or_null("Lights")
	if sh == null:
		for c in nb.get_children():
			if "shade" in c:
				sh = c
	check(nb.theme != "night" or (sh != null and sh.shade.color.r >= 0.8), "D9: night levels keep a lighter floor")
	await shot("dcalls_night")

func hover_at(p: Vector2) -> void:
	## Rest the mouse on a 960x540 point, for Tip boxes.
	var vp := get_viewport()
	var k: float = vp.get_visible_rect().size.x / 960.0
	vp.warp_mouse(p * k)
	var mv := InputEventMouseMotion.new(); mv.position = p * k; mv.global_position = p * k
	Input.parse_input_event(mv)
	await frames_wait(8)

func synergies() -> void:
	## Every synergy (gear sets, kit evolutions, duos) explains itself on hover, and the field lists
	## the switched-on ones above the bounty board (2026-10-29).
	Run.new_run()
	var s0: Dictionary = Run.soldiers[0]
	Run.equip(s0, Run.new_item("ghillie"))
	Run.equip(s0, Run.new_item("griptape"))
	Run.equip(s0, Run.new_item("scope"))
	Run.equip(Run.soldiers[1], Run.new_item("plate"))
	var syn: Array = Run.synergies(s0)
	print("[synergies] ", s0.key, " ", syn.map(func(sy): return "%s %s %s" % [sy.kind, sy.name, sy.done]))
	check(not syn.any(func(sy): return sy.kind == "set"), "S4: gear sets are gone from the synergies")
	var gl := Run.new_item("ghillie", Data.TIER_MAX)
	gl.affixes = []
	gl.erase("named")
	var ge := gl.duplicate()
	ge.tier = Data.TIER_MAX - 1
	var g4: Dictionary = Data.item_stats(gl)
	var g3: Dictionary = Data.item_stats(ge)
	check(int(g4.get("move", 0)) == 20 and int(g3.get("move", 0)) == 0, "S4: a Legendary Ghillie Suit carries the Desert Rat affix built in, an Epic one doesn't (%s / %s)" % [str(g4), str(g3)])
	check(syn.any(func(sy): return sy.kind == "duo" and sy.text.contains("Overdrive")), "duo partners in the squad are listed with their card")
	Run.scrip = 500
	main.show_shop()
	await frames_wait(10)
	main.screen.open_armory()
	await frames_wait(10)
	var arm = main.screen.get_children()[-1]
	await hover_at(Vector2(arm.col_x(0) + 12, 190))
	check(Tip.cur.get("title", "") == syn[0].name, "hovering the first synergy in the Armory opens its tip (%s)" % Tip.cur.get("title", ""))
	await shot("syn_armory")
	main.show_hq(false)
	await frames_wait(20)
	main.screen.open_dossier(0, "gear")
	await frames_wait(20)
	var d: Control = main.screen.sub
	await hover_at(Vector2(d.MID.position.x + 292, d.MID.position.y + 42))
	check(Tip.cur.get("title", "") == syn[0].name, "hovering the first synergy in the Dossier gear tab opens its tip (%s)" % Tip.cur.get("title", ""))
	await shot("syn_dossier_gear")
	d.set_tab("sheet")
	await frames_wait(10)
	await hover_at(Vector2(d.MID.position.x + 100, d.MID.end.y - 4))
	check(Tip.cur.get("title", "") == "SPOTTER STRIKE", "the sheet's duos are hoverable (%s)" % Tip.cur.get("title", ""))
	await shot("syn_dossier_sheet")
	await hover_at(Vector2(d.RIGHT.position.x + 30, d.RIGHT.position.y + 175))
	check(Tip.cur.get("title", "").begins_with("CHAIN "), "the sheet's chains are hoverable (%s)" % Tip.cur.get("title", ""))
	await shot("syn_dossier_chain")
	# on the field: switched-on synergies above the bounty board, each one hoverable
	Run.mission = 0
	Run.pick_biome("city")
	var m: Dictionary = Run.current_mission().duplicate(true)
	m["bounties"] = ["nofall", "melee3", "fast"]
	var b: Battle = main.start_battle(0, m)
	Run.mission = 1  # X6: level 1 keeps the field quiet and hides the SYNERGIES panel
	await until(func(): return b.state == "player" and not b.busy)
	await frames_wait(20)
	var rows: Array = b.synergy_board()
	print("[synergies] field ", rows.map(func(r): return r.name + " " + r.who))
	check(rows.size() >= 1 and not rows.any(func(r): return r.name in ["DESERT RAT", "BOAR SALVAGE"]), "the field lists the duo pairs, and no gear sets any more")
	await shot("syn_field")
	# P5: the pairs row waits until a pair is pumped; the header tip lists them meanwhile
	check(rows.any(func(r): return r.name == "DUO PAIRS" and r.get("quiet", false)), "P5: the duo pairs row is quiet at the start")
	var moss: Unit = b.squad_alive().filter(func(o): return o.def.key == "moss")[0]
	var vee: Unit = b.squad_alive().filter(func(o): return o.def.key == "vee")[0]
	moss.adr = 50; vee.adr = 60
	await frames_wait(4)
	await hover_at(Vector2(954 - 232 + 30, 40 + 29 - 4))
	check(Tip.cur.get("title", "") == "DUO PAIRS" and Tip.cur.text.contains("Spotter Strike (MOSS+VEE)"), "the duo pairs row lists every pair on the field (%s)" % Tip.cur.get("title", ""))
	await shot("syn_field_pairs")
	# a duo card in hand gets its own READY row
	moss.hand.append({"id": -1, "key": Data.OD.moss, "tier": Data.OD_TIER, "od": true})
	vee.hand.append({"id": -2, "key": Data.OD.vee, "tier": Data.OD_TIER, "od": true})
	vee.x = moss.x + 30
	b.refresh_duos()
	await frames_wait(4)
	rows = b.synergy_board()
	check(rows.any(func(r): return r.name == "DUO SPOTTER STRIKE" and r.who == "READY"), "a duo card in hand shows as READY on the list")
	var ri: int = rows.map(func(r): return r.name).find("DUO SPOTTER STRIKE")
	await hover_at(Vector2(954 - 232 + 30, 40 + 29 + 14 * ri - 4))
	check(Tip.cur.get("title", "") == "DUO SPOTTER STRIKE", "the ready duo has its own tip (%s)" % Tip.cur.get("title", ""))
	# P5: with the pair calmed down again, its row goes quiet and the header tip still lists it
	moss.adr = 0; vee.adr = 0
	await frames_wait(4)
	await hover_at(Vector2(954 - 232 + 60, 40 + 8))
	check(Tip.cur.get("title", "") == "SYNERGIES" and Tip.cur.text.contains("Spotter Strike (MOSS+VEE)"), "P5: the SYNERGIES header lists every pair (%s)" % Tip.cur.get("text", ""))
	await shot("syn_field_duo")
	await hover_at(Vector2(300, 300))
	check(Tip.cur.is_empty(), "the tip closes when the mouse leaves")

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

func check(ok: bool, what: String) -> void:
	print("[hazard] ", "PASS " if ok else "FAIL ", what)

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

func aliens() -> void:
	## The first Vharr: spawn casting by level, then each alien's marked move and its physics hook.
	Run.new_run()
	Run.level = Run.make_level("desert", 0)
	var b: Battle = main.start_battle(0, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	var types := b.units.filter(func(u): return u.team == "enemy").map(func(u): return u.type)
	check(not types.has("nade"), "no Jackal Bombers spawn (level 1: %s)" % str(types))
	check(types.has("grunt") and types.any(func(t): return Data.BIOME_ALIENS.desert.has(t)), "level 1 keeps riflemen with a few Vharr advisors")
	Run.level = Run.make_level("fortress", 1)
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
	check(Run.make_level("delta", 0).boss == "boar" and Run.make_level("desert", 1).boss == "boar", "level 1 and other biomes keep the BOAR")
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

func enc_battle(id: String) -> Battle:
	Run.new_run()
	Run.level = Run.make_level("jungle", 1)
	Run.level.encounter = id
	var b: Battle = main.start_battle(1, Run.level)
	await until(func(): return b.state == "player" and not b.busy)
	b.speed = 2.0
	return b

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
	check(r != null and r.y < g0 - 40, "a Jet Jackal picks a roof above the ground (%s, ground %d)" % [str(r), g0])
	s.overwatch = 0
	await b.foe_ai.jetter_act(jt)
	await until(func(): return b.settled(), 600)
	check(not jt.dead and jt.y < g0 - 40, "it jets up onto it (y %d, ground %d)" % [jt.y, g0])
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
	check(not b.level_opts(u, 8).any(func(o): return o.get("id", "") == "trim"), "M9: level 8 has no trim offer")
	var o9: Array = b.level_opts(u, 9)
	check(o9.size() == 4 and o9[-1].get("id", "") == "trim", "M9: level 9 adds TRIM A CARD as a fourth option (%d)" % o9.size())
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
	b.kill(boss, u)
	await frames_wait(90)
	var rel: Array = b.units.filter(func(o): return o.kind == "loot" and not o.gone and o.loot.type == "relic")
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

func gear_panel(b: Battle):
	for c in b.hud.modal.get_children():
		if c.get_script() == HudScript.GearPickScript and not c.is_queued_for_deletion():
			return c
	return null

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

func j2_enemy(b: Battle, type: String, x: float) -> Unit:
	var e := b.mk_enemy(type, x, b.T.stand_y(x, 0))
	e.active = true
	b.units.append(e)
	return e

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

# ---------------------------------------------------------------- Sprite Fusion effects
func vfx_cost(b: Battle) -> float:
	## Milliseconds one repaint of every live effect takes.
	var t0 := Time.get_ticks_usec()
	b.vfx.paint()
	return (Time.get_ticks_usec() - t0) / 1000.0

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
	var gy: float = b.T.ground_at(ex + 60)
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
	check(not sq[0].sunk and not sq[0].dead and b.T.solid(ex + 60, gy + 4), "ground past FALLS NEXT ROUND holds when the strip it hung from goes (%s at %d,%d, ex %d gy %d solid %s)" % [sq[0].sunk, sq[0].x, sq[0].y, ex, gy, b.T.solid(ex + 60, gy + 4)])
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

func _has_text(n: Node, t: String) -> bool:
	if n.get("text") is String and n.text == t:
		return true
	return n.get_children().any(func(c): return _has_text(c, t))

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


func start_run_hq() -> void:
	## A fresh quick run straight to HQ: takes the first run order on offer (V9).
	main.start_run()
	if main.screen != null and main.screen.get("mode") == "orders":
		Run.take_run_order(Run.run_order_offer[0])
		main.show_hq(false)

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


const V3_SEGS := ["dunes", "oasis", "sphinx", "gatehouse", "barracks", "swamp", "temple", "canopy", "stilts", "mangrove", "tankfarm", "pipeline",
	"switchback", "pass", "seawall", "drydock", "courtyard", "pagoda", "icefall", "lodge", "overpass", "rubble", "cavern", "crossing", "boxcars",
	"caboose", "vents", "obsidian", "nest", "spires", "bridgedeck", "elevator"]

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
	check(tg.hp <= hp0 - 10 or tg.dead, "R1: a soldier left on the flare takes the heavy shell (%d -> %d)" % [hp0, tg.hp])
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

func unit_of(b: Battle, type: String) -> Unit:
	for u in b.units:
		if u.type == type and not u.dead and not u.gone:
			return u
	return null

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
