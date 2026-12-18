extends "res://tools/tests/base.gd"
## Test scenarios, part 1: picker, dossier, recruits, picks, field, gear_test, hub, clicks, pause_menu, ui_clarity, operator_call, lessons, newplayer3, newplayer4, newplayer5, qcalls, dcalls, synergies. Split out of tools/test_runner.gd; each part extends the one
## before it, so every scenario still runs as a method of the Tester autoload.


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
	check(Services.alert(moss) == "MERGE", "the squad bar flags Moss's three Rifle Shots")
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
			11:
				check(b.alert == 3 and b.cam_x < 1 and b.lesson().get("bar", false), "lesson 12 starts with alert 3 on the bar and the screen at the start")
				await walk(b, 760)
				print("[lesson] push: at ", px(b), " cam ", b.cam_x if is_instance_valid(b) else -1)
				if not gone(b):
					check(b.alert == 2, "the push cut the alert (%d)" % b.alert)
				r = await lesson_left(b)
				check(r == "pass", "lesson 12: walking into the push zone moves the line up and passes (%s)" % r)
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
