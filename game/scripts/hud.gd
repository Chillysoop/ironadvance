extends CanvasLayer
## Battle HUD: a riveted metal top bar (score, scrip, alert sirens, radio clock,
## wind sock), dog-tag roster, the card hand rising from the bottom edge, the
## NEXT / MOVE / END TURN buttons, banners and the pick-one modal for rewards and level-ups.

signal picked(i: int)
const Services := preload("res://scripts/services.gd")

var b: Battle
var overlay: Control
var hand_box: Control
var roster_box: Control
var end_btn: PixButton
var next_btn: PixButton
var move_btn: PixButton
var undo_btn: PixButton   # A2: take back the last walk
var swap_btn: PixButton   # C1: Rummage, swap a card for 1 energy
var deck_btn: PixButton
var jet_btn: PixButton
var wing_btn: PixButton   # W9: jump between the two halves of the pincer
var modal: Control
var cards: Array = []
var tags: Array = []
var deck_view: Control = null
var deck_counts := ""  # the pile counts line on the battle deck viewer
var deck_open := false    # the DECK viewer is up (it waits on nothing, so Esc may close it)
var hand_x0 := 270.0      # left edge of the hand, so the action meter can sit beside it
var coach_queue: Array = []  # N1/N5: [who, title, text] pages waiting for a quiet player turn
var coach_box: Control = null
var water_rail: Control
var targeting := false    # a card is armed: the hand ghosts out so it doesn't hide what you aim at

const INK := Color(0.05, 0.035, 0.03)
const LESSON_X := 532.0   # the tutorial's lesson card, top right under the bar (the tablet takes the left)
const LESSON_Y := 42.0
const LESSON_W := 420.0
const HubUI := preload("res://scripts/hub_ui.gd")
const Diary := preload("res://scripts/diary.gd")
const GearPickScript := preload("res://scripts/gear_pick.gd")

func setup(battle: Battle) -> void:
	b = battle
	b.hud = self
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	overlay = Overlay.new()
	overlay.hud = self
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	roster_box = Control.new()
	roster_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(roster_box)
	hand_box = Control.new()
	hand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hand_box)
	# the water (or lava) line sits behind the hand: mark where it is open, on top of the cards
	water_rail = WaterRail.new()
	water_rail.hud = self
	water_rail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	water_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(water_rail)
	var vp := VehiclePop.new()
	vp.hud = self
	vp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vp)
	# NEXT is the big plunger now; END TURN and MOVE (auto-advance) are small buttons above it
	wing_btn = PixButton.new()
	wing_btn.color = Color("53d4e2")
	wing_btn.position = Vector2(6, 404)
	wing_btn.size = Vector2(150, 26)
	wing_btn.pressed.connect(func(): b.camp_ops.switch_wing())
	wing_btn.visible = false
	root.add_child(wing_btn)
	next_btn = PixButton.new()
	next_btn.text = "NEXT"
	next_btn.sub = "SPACE"
	next_btn.color = Color("ff4d3d")
	next_btn.position = Vector2(830, 502)
	next_btn.size = Vector2(122, 32)
	next_btn.pressed.connect(func(): Sfx.play("click"); b.next_unit())
	root.add_child(next_btn)
	end_btn = PixButton.new()
	end_btn.text = "END TURN"
	end_btn.color = Color("9aa2ae")
	end_btn.position = Vector2(894, 478)
	end_btn.size = Vector2(58, 22)
	end_btn.pressed.connect(func(): Sfx.play("click"); b.end_turn())
	root.add_child(end_btn)
	move_btn = PixButton.new()
	move_btn.text = "MOVE"
	move_btn.color = Color("62d26f")
	move_btn.position = Vector2(830, 478)
	move_btn.size = Vector2(58, 22)
	move_btn.pressed.connect(func(): Sfx.play("click"); b.auto_advance())
	root.add_child(move_btn)
	# A2 + C1 sit above the belt (above LEAVE RANGE on the range)
	var ty := 366.0 if b.practice() else 396.0
	undo_btn = PixButton.new()
	undo_btn.text = "UNDO"
	undo_btn.sub = "BKSP"
	undo_btn.color = Color("9aa2ae")
	undo_btn.position = Vector2(830, ty)
	undo_btn.size = Vector2(58, 24)
	undo_btn.pressed.connect(func(): b.undo_last_walk())
	root.add_child(undo_btn)
	swap_btn = PixButton.new()
	swap_btn.text = "SWAP"
	swap_btn.sub = "1E  R"
	swap_btn.color = Color("ffd23a")
	swap_btn.position = Vector2(894, ty)
	swap_btn.size = Vector2(58, 24)
	swap_btn.pressed.connect(func(): b.toggle_rummage())
	root.add_child(swap_btn)
	jet_btn = PixButton.new()
	jet_btn.text = "JET"
	jet_btn.sub = "J"
	jet_btn.color = Color("53d4e2")
	jet_btn.size = Vector2(46, 26)
	jet_btn.visible = false
	jet_btn.pressed.connect(func(): b.toggle_jet())
	root.add_child(jet_btn)
	deck_btn = PixButton.new()
	deck_btn.text = "DECK"
	deck_btn.color = Color("53d4e2")
	deck_btn.position = Vector2(830, 456)
	deck_btn.size = Vector2(58, 20)
	deck_btn.pressed.connect(show_deck)
	root.add_child(deck_btn)
	var menu := PixButton.new()  # the game menu (same as Esc); volumes live in its SETTINGS
	menu.text = "MENU"
	menu.color = Color("9aa2ae")
	menu.position = Vector2(894, 456)
	menu.size = Vector2(58, 20)
	menu.pressed.connect(func(): Sfx.play("click"); toggle_pause())
	root.add_child(menu)
	# the belt always fits the button column (830..952), so a fourth slot never pokes out over the hand
	var nb := Run.belt_max()
	var bgap := 4.0 if nb <= 3 else 3.0
	var bw := floorf((122.0 - bgap * (nb - 1)) / nb)
	for i in nb:
		var bs := BeltSlot.new()
		bs.hud = self
		bs.idx = i
		bs.position = Vector2(830 + i * (bw + bgap), 424)
		bs.size = Vector2(bw, 30)
		root.add_child(bs)
	if b.practice():
		var lv := PixButton.new()
		lv.text = "LEAVE RANGE"
		lv.color = Color("62d26f")
		lv.position = Vector2(830, 394)
		lv.size = Vector2(122, 26)
		lv.pressed.connect(func(): Sfx.play("click"); b.boot_camp.leave_practice())
		root.add_child(lv)
	if b.in_lesson():
		# the tutorial: try a lesson again (T) or skip it, from the lesson card top left
		var rt := PixButton.new()
		rt.text = "RETRY"
		rt.sub = "T"
		rt.color = Color("ffb23e")
		rt.position = Vector2(LESSON_X + LESSON_W - 126, LESSON_Y + 4)
		rt.size = Vector2(60, 24)
		rt.pressed.connect(func(): Sfx.play("click"); b.boot_camp.lesson_fail("retry"))
		root.add_child(rt)
		var sk := PixButton.new()
		sk.text = "SKIP >>"
		sk.color = Color("9aa2ae")
		sk.position = Vector2(LESSON_X + LESSON_W - 62, LESSON_Y + 4)
		sk.size = Vector2(56, 24)
		sk.pressed.connect(func(): Sfx.play("click"); b.boot_camp.lesson_skip())
		root.add_child(sk)
		if not b.lesson().get("live", false):
			# boot camp keeps the screen to what the lesson uses: no undo, swap, deck, belt or NEXT yet
			for c in [undo_btn, swap_btn, deck_btn, move_btn, next_btn]:
				c.visible = false
			for c in root.get_children():
				if c is BeltSlot:
					c.visible = false
	if b.in_lesson():
		var gl := GuideLayer.new()
		gl.hud = self
		gl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(gl)
	modal = Control.new()
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.visible = false
	root.add_child(modal)
	coach_box = Control.new()
	coach_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	coach_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(coach_box)
	for i in 8:
		var tg := Tag.new()
		tg.hud = self
		# a fifth for a guest (S3); up to eight once the Iron Harbor pincer joins up (W9), stacked upward
		tg.position = Vector2(6, 434 + i * 26 if i < 4 else 408 - (i - 4) * 26)
		tg.size = Vector2(150, 24)
		roster_box.add_child(tg)
		tags.append(tg)
	refresh()

func refresh() -> void:
	if b == null:
		return
	var sq := b.camp_ops.bar_squad()
	wing_btn.visible = b.pincer.get("on", false)
	if wing_btn.visible:
		var other := "B" if b.pincer.view == "a" else "A"
		wing_btn.text = ("SQUAD %s >>" if other == "B" else "<< SQUAD %s") % other
		wing_btn.sub = "G   %d ALIVE" % b.squad_alive().filter(func(s): return b.wing(s) != b.pincer.view).size()
		wing_btn.disabled = not (b.state == "player" and not b.busy)
	var compact := sq.size() > 5  # T3: the joined-up pincer's eight tags go half height, in the usual four's space
	for i in tags.size():
		tags[i].u = sq[i] if i < sq.size() else null
		tags[i].visible = i < sq.size()
		tags[i].position = Vector2(6, 434 + i * 13) if compact else Vector2(6, 434 + i * 26 if i < 4 else 408 - (i - 4) * 26)
		tags[i].size = Vector2(150, 12 if compact else 24)
	var u := b.sel
	var my_turn := b.state == "player" and not b.busy
	end_btn.disabled = not my_turn
	next_btn.disabled = not my_turn
	move_btn.disabled = not my_turn
	undo_btn.disabled = not b.can_undo()
	swap_btn.disabled = not (b.rummage_armed or b.can_rummage(u))
	swap_btn.text = "CANCEL" if b.rummage_armed else "SWAP"
	jet_btn.visible = my_turn and u != null and not u.dead and u.fuel_max > 0
	jet_btn.disabled = u == null or u.fuel <= 0
	jet_btn.position = Vector2(maxf(160.0, hand_x0 - 52), 410)
	# rebuild the hand when its contents change
	var want: Array = []
	if u != null and not u.dead and b.state == "player":
		want = u.hand
	var same := want.size() == cards.size()
	if same:
		for i in want.size():
			if cards[i].opt != want[i]:
				same = false
	if not same:
		for c in cards:
			c.queue_free()
		cards.clear()
		var n := want.size()
		# D5: past 8 cards the hand narrows so fewer names get cut under the next card
		var cw := 100.0 if n <= 8 else 90.0
		var gap := 6.0
		# keep clear of the energy panel on the left and the belt/buttons on the right;
		# a big hand overlaps its cards instead of covering the panel
		var lo := 218.0
		var hi := 826.0
		var step := cw + gap
		if n > 1 and n * cw + (n - 1) * gap > hi - lo:
			step = (hi - lo - cw) / (n - 1)
		var total := cw + maxf(0, n - 1) * step
		var x0 := maxf(lo, 480 - total / 2.0)
		hand_x0 = x0
		for i in n:
			var cv := CardView.new()
			cv.opt = want[i]
			cv.hand_mode = true
			cv.size = Vector2(cw, 138)
			cv.base_y = 470
			cv.position = Vector2(x0 + i * step, 470)
			cv.hotkey = str(i + 1)
			cv.peek = step if i < n - 1 and step < cw else 0.0
			var idx := i
			cv.pressed.connect(func(): b.select_card(idx))
			hand_box.add_child(cv)
			cards.append(cv)
	for i in cards.size():
		var cv: CardView = cards[i]
		var inst: Dictionary = cv.opt
		var c := Data.card(inst)
		cv.cost = b.card_cost(u, inst)
		cv.selected = b.card_idx == i
		cv.no_move = b.out_of_move(u, c)
		cv.disabled = not my_turn or u.energy < cv.cost or cv.no_move
		cv.stamp = ""
		if b.rummage_armed:
			# C1: every card that can go back into the deck is clickable and marked SWAP
			cv.disabled = not my_turn or not b.swappable(inst)
			cv.stamp = "SWAP" if not cv.disabled else ""
		cv.supercharged = u.adr >= 50 and not inst.get("od", false) and Data.is_attack(c)
		cv.chain = b.chain_ready(u, inst) if my_turn else ""
	overlay.queue_redraw()

func call_playing() -> bool:
	## L2: a radio call that has started playing keeps the coach waiting until it hangs up.
	for c in get_tree().get_nodes_in_group("op_call"):
		if is_instance_valid(c) and c.started and c.i >= 0:
			return true
	return false

func _process(_d: float) -> void:
	if b == null:
		return
	# D1: one box at a time, so the coach waits for the mission banner to clear
	if coach_queue.size() and coach_box.get_child_count() == 0 and b.state == "player" and not b.busy and not modal.visible and not deck_open and b.banners.is_empty() and not call_playing():
		var cb := Coach.new()
		cb.hud = self
		coach_box.add_child(cb)
	# While a card is armed the hand sinks and fades, and over a unit it lets the click through,
	# so a Jackal lying behind the cards can still be aimed at and hit.
	targeting = b.card_idx >= 0 and b.state == "player"
	var over_unit: bool = targeting and b.unit_at_p(b.get_global_mouse_position()) != null
	var near_hand := hand_box.get_local_mouse_position().y > 440
	# X10: the selected soldier down in a pit behind the hand shows through it until the mouse comes near
	var buried: bool = b.sel != null and not b.sel.dead and b.sel.y - b.sel.h * 0.5 > 440.0 and not near_hand
	hand_box.modulate.a = lerpf(hand_box.modulate.a, (0.2 if near_hand else 0.45) if targeting else (0.45 if buried else 1.0), 0.3)
	for cv in cards:
		cv.ghost = targeting
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE if over_unit else Control.MOUSE_FILTER_STOP
	# NEXT says how many soldiers can still act; once nobody can, it turns into END TURN.
	# The small END TURN button still asks twice while anyone can act.
	var n := b.ready_count() if b.state == "player" else 0
	if b.end_confirm_t > 0:
		end_btn.text = "AGAIN?"
		end_btn.color = Color("ffd23a") if b.t % 16 < 8 else Color("ff4d3d")
	else:
		end_btn.text = "END TURN"
		end_btn.color = Color("9aa2ae")
	if n > 0:
		next_btn.text = "NEXT"
		next_btn.sub = "%d CAN ACT" % n
		next_btn.color = Color("ff4d3d")
	elif b.state == "enemy":
		next_btn.text = "ENEMY TURN"
		next_btn.sub = ""
		next_btn.color = Color("9aa2ae")
	else:
		next_btn.text = "END TURN"
		var pr: int = b.pending_rewards() if b.state == "player" else 0
		next_btn.sub = ("+%d REWARD%s WAITING" % [pr, "" if pr == 1 else "S"]) if pr > 0 else "SPACE"  # X3
		next_btn.color = Color("ff4d3d") if b.t % 40 < 20 or b.state != "player" else Color("ff7a3d")

func preview_cost() -> int:
	## Energy the hovered (or armed) card would spend, for the blinking bolts.
	for cv in cards:
		if cv.hover and not cv.disabled:
			return cv.cost
	if b.card_idx >= 0 and b.card_idx < cards.size():
		return cards[b.card_idx].cost
	return 0

func hint_text() -> String:
	if b.state == "enemy":
		return "The enemies are moving. Hold SPACE to speed it up (F: always fast)."
	var u := b.sel
	if b.state != "player" or u == null:
		return ""
	if b.jet_armed:
		return "JET BOOTS: hold the mouse button to fly toward the cursor. Let go to drop. Fuel %d/%d." % [u.fuel, u.fuel_max]
	if u.hang and b.card_idx < 0:
		return "TOP GUN: %s hangs at the top of the jump. Play an attack card for one mid-air shot (a kill is +15 adrenaline). Click the ground or ESC to drop." % u.def.name
	if b.card_idx >= 0 and b.card_idx < u.hand.size():
		var c := Data.card(u.hand[b.card_idx])
		if c.get("roll", false):
			return "COMBAT ROLL: click left or right of %s. Rolls through crawl-height gaps without using movement; the next enemy shot goes over your head." % u.def.name
		if c.get("rush", false):
			return "OVERDRIVE: aim the launch. Anyone in the way gets smashed into the scenery."
		if c.get("drill", false):
			return "DRILL: aim through the terrain in your way. It bores until your movement runs out; click, SPACE or ESC stops it early."
		if c.get("bodythrow", false):
			return "BODY THROW: aim the arc. The enemy you're holding takes the landing, and so does anyone it hits."
		if c.has("daisy"):
			return "DAISY CHAIN: click left or right. Six Sticky Charges go down in a line."
		if c.get("eject", false):
			return "EJECT: aim the empty vehicle. It charges at the cursor and explodes; the driver pops out."
		if c.get("dog", "") == "bite":
			return "SIC 'EM: click an enemy inside the ring around Rex. He leaps over and bites."
		if c.get("dog", "") == "fetch":
			return "FETCH: click loot, a crate or a POW inside the ring around Rex. He grabs it and brings it back."
		if c.get("zipline", false):
			return "ZIPLINE: click where to land. Squadmates in the brackets ride along."
		if c.has("magnet"):
			return ("TONGUE" if c.get("tongue", false) else ("MAGNET GUN" if c.magnet < 0 else "REPULSOR")) + ": aim the line. The first body it touches gets " + ("yanked to you." if c.magnet < 0 else "thrown away.")
		if c.has("iaido"):
			return "IAIDO: aim the cut. Everything on the line takes it, terrain too."
		if c.has("mindlink"):
			return "MINDLINK: click an enemy (30 HP or less) in the ring. It fights its own side this enemy phase."
		if c.has("flare"):
			return "FLARE: lob it. Enemies in the light take +3 from every hit for 2 turns."
		if c.get("beacon", false) and c.get("bombs", 3) != 3:
			return "%s: lob it onto the enemies. %d shells land there when their phase starts." % [c.name.to_upper(), c.bombs]
		if c.get("grapple", false):
			return "%s: aim at a ledge or roof edge in reach. The line turns green when it will grip; click to zip up." % c.name.to_upper()
		if c.get("girder", false):
			return "GIRDER: click where the beam goes, even in mid-air. Shoot its bolt later to drop it."
		if c.get("jump", false):
			if b.in_lesson():
				return "%s: aim the arc. You land soft." % c.name.to_upper()  # boot camp has no push zone yet
			return "%s: aim the arc. You land soft. Landing in the push zone counts as a push." % c.name.to_upper()
		if c.get("beacon", false):
			return "BEACON: lob it onto the enemies. Three bombs land there when their phase starts."
		if b.armed_fuse() != null:
			return "GRENADE: aim the throw. The mouse wheel (or [ and ]) sets the fuse from 1 to 4 seconds; only the start of the throw is shown, so judge the bounces like in Worms."
		return Data.TYPES[c.type].hint
	if u.mech != null and u.mech.max > 0:
		var V: Dictionary = Data.VEHICLES[u.mech.type]
		return "%s is driving the %s (HP %d/%d): it takes every hit until it breaks. %s %s" % [u.def.name, V.name, maxi(0, u.mech.hp), u.mech.max, V.pitch, "Click ground to move." if u.move_left > 1 else ""]
	if b.tutorial() and b.tut_step in [b.TUT_SHOOT, b.TUT_CRATE, b.TUT_THROW, b.TUT_PUSH]:
		# training: the bar repeats the sergeant's current order, not the general walking hint
		if b.tut_step == b.TUT_PUSH and b.camp_ops.push_blockers().size():
			return "The PUSH ZONE is locked while enemies are left short of the line. Finish them, then walk someone in."
		return Data.TUT_LINES[b.tut_step][1 if b.tut_step == b.TUT_PUSH else 0]
	if b.in_lesson():
		return ""  # boot camp: the lesson card says what to do
	if seasoned():
		return ""  # X10: after the first mission the walking hints stop covering the ground
	if u.move_left > 1:
		return "Click ground to move %s. Hold ALT for intel. Click a ladder top to climb. Ending in the push zone scrolls early and cuts the alert." % u.def.name
	return "%s is out of movement. Play cards, switch soldier (TAB) or end the turn." % u.def.name

func seasoned() -> bool:
	## X10: the player has finished a mission before (this run or any earlier one)
	return Run.mission > 0 or Run.history.size() > 0 or int(Run.meta.get("wins", 0)) > 0 or Run.campaign()

# ---------------------------------------------------------------- modal: pick one
func pick(kind: String, title: String, sub: String, opts: Array, who = null) -> int:
	deck_open = false
	for c in modal.get_children():
		c.queue_free()
	var bg := ModalBG.new()
	bg.title = title
	bg.sub = sub
	bg.who = who
	bg.kind = kind
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(bg)
	var n := opts.size()
	var cw := 132.0
	var gap := 18.0
	if n >= 4 and who != null:
		# M9: a fourth option (TRIM A CARD) has to fit between the soldier's figure and the NOW panel
		cw = 120.0
		gap = 8.0
	var x0 := 480 - (n * cw + (n - 1) * gap) / 2.0 + (40 if who != null else 0)
	if n >= 4 and who != null:
		x0 = 236.0
	for i in n:
		var o: Dictionary = opts[i]
		var cv := CardView.new()
		cv.opt = o
		cv.size = Vector2(cw, 176)
		cv.position = Vector2(x0 + i * (cw + gap), 196)
		if o.get("label", "") != "":
			cv.label_top = o.label
		elif o.has("u"):
			cv.label_top = "TO %s" % o.u.def.name
		var idx := i
		cv.pressed.connect(func():
			Sfx.play("coin")
			picked.emit(-100 - idx if bg.banish else idx))
		modal.add_child(cv)
		bg.views.append(cv)
	var skip := PixButton.new()
	skip.text = {"level": "SKIP +15$", "loot": "TO STASH", "dealer": "LEAVE"}.get(kind, "SKIP")
	skip.color = Color("9aa2ae")
	skip.size = Vector2(120 if kind in ["level", "loot"] else 90, 26)
	skip.position = Vector2(480 - skip.size.x / 2, 392)
	skip.pressed.connect(func(): picked.emit(-1))
	modal.add_child(skip)
	if kind == "level":
		# P4: reroll the three options, or banish one from this soldier's pool for the run
		var rr := PixButton.new()
		rr.text = "REROLL (%d)" % Run.rerolls
		rr.color = Color("53d4e2")
		rr.size = Vector2(120, 26)
		rr.position = Vector2(480 - 60 - 130, 392)
		rr.disabled = Run.rerolls <= 0
		rr.pressed.connect(func(): picked.emit(-2))
		modal.add_child(rr)
		var bn := PixButton.new()
		bn.text = "BANISH (%d)" % Run.banishes
		bn.color = Color("ff7a3d")
		bn.size = Vector2(120, 26)
		bn.position = Vector2(480 + 60 + 10, 392)
		bn.disabled = Run.banishes <= 0
		bn.pressed.connect(func():
			bg.banish = not bg.banish
			bn.text = "PICK ONE TO BANISH" if bg.banish else "BANISH (%d)" % Run.banishes)
		modal.add_child(bn)
	# S6: check any deck before picking
	var who_i := 0
	if who != null and who is Unit:
		who_i = Run.soldiers.find(who.s)
	elif n and opts[0].has("u"):
		who_i = Run.soldiers.find(opts[0].u.s)
	elif b.sel != null:
		who_i = Run.soldiers.find(b.sel.s)
	modal.add_child(dossier_button(Vector2(700, 392), maxi(0, who_i)))
	modal.visible = true
	Sfx.play("levelup" if kind == "level" else "select")
	var r: int = await picked
	modal.visible = false
	for c in modal.get_children():
		c.queue_free()
	return r

func gear_pick(title: String, it: Dictionary, units: Array, finder) -> Dictionary:
	## A find mid-level: who gets it, what they wear, what's new and what it swaps with (gear_pick.gd).
	## Returns {u, slot}; slot "" sends it to the stash.
	deck_open = false
	for c in modal.get_children():
		c.queue_free()
	var bg := ModalBG.new()  # draws nothing for "gear"; tests read the title off it
	bg.title = title
	bg.kind = "gear"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(bg)
	var gp = GearPickScript.new()
	gp.title = title
	gp.it = it
	gp.units = units
	gp.finder = finder
	gp.chose.connect(func(i): picked.emit(i))
	modal.add_child(gp)
	modal.visible = true
	Sfx.play("select")
	var r: int = await picked
	var out: Dictionary = gp.result(r)
	modal.visible = false
	for c in modal.get_children():
		c.queue_free()
	return out

func pick_grid(kind: String, title: String, sub: String, opts: Array, who = null) -> int:
	## A pick-one over many cards (a whole deck), in rows of eight.
	deck_open = false
	for c in modal.get_children():
		c.queue_free()
	var bg := ModalBG.new()
	bg.title = title
	bg.sub = sub
	bg.who = who
	bg.kind = "deck"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(bg)
	var cw := 84.0
	var per_row := 8
	var ch := 116.0
	var pitch := 128.0
	if opts.size() > 24:
		# a big deck: ten smaller cards a row, four rows
		cw = 68.0; per_row = 10; ch = 82.0; pitch = 87.0
	var gx := 480.0 - (per_row * (cw + 6) - 6) / 2.0 + 26.0
	for i in opts.size():
		var cv := CardView.new()
		cv.opt = opts[i]
		cv.size = Vector2(cw, ch)
		cv.position = Vector2(gx + (i % per_row) * (cw + 6), 156 + (i / per_row) * pitch)
		if opts[i].get("label", "") != "":
			cv.label_top = opts[i].label
		var idx := i
		cv.pressed.connect(func(): Sfx.play("coin"); picked.emit(idx))
		modal.add_child(cv)
	var skip := PixButton.new()
	skip.text = "SKIP"
	skip.color = Color("9aa2ae")
	skip.size = Vector2(100, 26)
	skip.position = Vector2(430, 506)
	skip.pressed.connect(func(): picked.emit(-1))
	modal.add_child(skip)
	if who != null and who is Unit:
		modal.add_child(dossier_button(Vector2(540, 506), maxi(0, Run.soldiers.find(who.s))))
	modal.visible = true
	Sfx.play("select")
	var r: int = await picked
	modal.visible = false
	for c in modal.get_children():
		c.queue_free()
	return r

func show_deck() -> void:
	var u := b.sel
	if u == null:
		return
	if modal.visible:
		return
	for c in modal.get_children():
		c.queue_free()
	var bg := ModalBG.new()
	bg.title = "%s  LV%d  %s" % [u.def.name, u.s.lvl, Run.title_of(u.s).to_upper()]
	var perks: Array = u.s.perks.map(func(p): return Data.perk(u.def.key, p).name)
	var arch: Array = Run.archetypes(u.s).map(func(a): return "%s %s" % [a[0], ["I", "II", "III"][a[1] - 1]])
	bg.sub = "%s: %s   Abilities: %s%s" % [u.def.trait[0], u.def.trait[1], ", ".join(perks) if perks.size() else "none yet", ("   (" + ", ".join(arch) + ")") if arch.size() else ""]
	bg.who = u
	bg.kind = "deck"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(bg)
	# three piles, each labelled: the draw pile sorted (its order stays a secret), the hand, then
	# what's been played. Cards shrink to fit, so a 40-card deck never runs under the buttons.
	var by_name := func(a, c): return Data.card(a).name < Data.card(c).name
	var draw_p: Array = u.draw.duplicate()
	draw_p.sort_custom(by_name)
	var hand_p: Array = u.hand.filter(func(c): return not c.get("od", false))
	var all: Array = []
	var tags: Array = []
	for pile in [[draw_p, "DRAW"], [hand_p, "HAND"], [u.disc, "PLAYED"]]:
		for c in pile[0]:
			all.append(c)
			tags.append(pile[1])
	deck_counts = "DRAW PILE %d   IN HAND %d   PLAYED %d   PLAYED CARDS SHUFFLE BACK IN WHEN THE DRAW PILE RUNS OUT" % [draw_p.size(), hand_p.size(), u.disc.size()]
	var cw := 84.0
	var ch := 116.0
	var per_row := 8
	var pitch := 124.0
	if all.size() > 48:
		cw = 48.0; ch = 64.0; per_row = 14; pitch = 68.0
	elif all.size() > 30:
		cw = 58.0; ch = 78.0; per_row = 12; pitch = 82.0
	elif all.size() > 16:
		cw = 68.0; ch = 92.0; per_row = 10; pitch = 100.0
	# right of the soldier figure (x 130 on), centred in what's left
	var gx := 130.0 + (760.0 - (per_row * (cw + 6) - 6)) / 2.0
	for i in all.size():
		var cv := CardView.new()
		cv.opt = all[i]
		cv.size = Vector2(cw, ch)
		cv.position = Vector2(gx + (i % per_row) * (cw + 6), 166 + (i / per_row) * pitch)
		cv.mini = all.size() > 16
		# a mini card shows its rules on hover; full-size ones already show them
		cv.mouse_filter = Control.MOUSE_FILTER_PASS if cv.mini else Control.MOUSE_FILTER_IGNORE
		if i == 0 or tags[i] != tags[i - 1]:
			cv.label_top = tags[i]
		# past four rows the rest would run under the buttons: say how many more there are
		if cv.position.y + ch > 500:
			cv.queue_free()
			deck_counts += "    +%d MORE" % (all.size() - i)
			break
		modal.add_child(cv)
	bg.foot = deck_counts
	var close := PixButton.new()
	close.text = "CLOSE"
	close.color = Color("ffb23e")
	close.size = Vector2(100, 26)
	close.position = Vector2(430, 506)
	close.pressed.connect(close_deck)
	modal.add_child(close)
	var dz := dossier_button(Vector2(540, 506), maxi(0, Run.soldiers.find(u.s)))
	dz.pressed.connect(close_deck)
	modal.add_child(dz)
	modal.visible = true
	deck_open = true

func toggle_pause() -> void:
	## N7: Esc with nothing armed pauses the battle under a small menu.
	if get_tree().paused:
		return
	var pm := PauseMenu.new()
	pm.hud = self
	add_child(pm)
	get_tree().paused = true
	set_call_shown(false)

func set_call_shown(on: bool) -> void:
	## The operator's tablet sits on a higher layer: tuck it away while the pause menu is up.
	var m = get_parent()
	if m != null and "call_layer" in m and m.call_layer != null:
		m.call_layer.visible = on

func close_deck() -> bool:
	## Esc or CLOSE on the deck viewer. True when there was one to close.
	if not deck_open:
		return false
	deck_open = false
	modal.visible = false
	return true

func dossier_button(pos: Vector2, i: int) -> PixButton:
	var bt := PixButton.new()
	bt.text = "DOSSIER"
	bt.color = Color("53d4e2")
	bt.size = Vector2(110, 26)
	bt.position = pos
	bt.pressed.connect(func(): Sfx.play("click"); open_dossier(i))
	return bt

func open_dossier(i: int) -> Control:
	## S6: the HQ Dossier over the battle, read-only.
	return HubUI.field_dossier(self, i)

# ================================================================ widgets
static func back_to_hq(cb: Callable, text := "<< BACK TO HQ") -> PixButton:
	## R11: every HQ room leaves through the same red button in the same corner.
	var bt := PixButton.new()
	bt.text = text
	bt.color = Color("ff4d3d")
	bt.size = Vector2(190, 44)
	bt.position = Vector2(746, 482)
	bt.pressed.connect(func(): Sfx.play("click"); cb.call())
	return bt

static func menu_button(pos: Vector2, size := Vector2(110, 26)) -> Control:
	## A small MENU button (same as Esc) for screens that have room for one.
	var bt := PixButton.new()
	bt.text = "MENU"
	bt.sub = "ESC" if size.y >= 30 else ""
	bt.small = true
	bt.color = Color("9aa2ae")
	bt.size = size
	bt.position = pos
	bt.pressed.connect(func():
		var m = bt.get_tree().current_scene
		if m != null and m.has_method("open_menu"):
			m.open_menu())
	return bt

class PixButton extends Control:
	signal pressed
	var text := ""
	var sub := ""
	var color := Color("ffb23e")
	var disabled := false
	var hover := false
	var small := false        # force the small font on a tall button
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func(): hover = true; queue_redraw())
		mouse_exited.connect(func(): hover = false; queue_redraw())
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if not disabled:
				pressed.emit()
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var c := color if not disabled else Color("4a505a")
		var press := 2.0 if hover and not disabled else 0.0
		draw_rect(Rect2(0, 2, w, h - 2), Color(0.05, 0.035, 0.03))
		draw_rect(Rect2(0, press, w, h - 2), Color(0.05, 0.035, 0.03))
		draw_rect(Rect2(1, 1 + press, w - 2, h - 4), c.darkened(0.35))
		draw_rect(Rect2(1, 1 + press, w - 2, h - 8), c)
		draw_rect(Rect2(1, 1 + press, w - 2, 2), c.lightened(0.35))
		for p in [Vector2(4, 4), Vector2(w - 6, 4)]:
			draw_rect(Rect2(p.x, p.y + press, 2, 2), c.darkened(0.5))
		var ty := (h - 2) / 2.0 + 5 + press
		if sub != "":
			ty -= 5
		# a label too wide for the big font drops to the small one instead of spilling past the edges
		var fs := 8 if h < 30 or small or Art.text_width(text, 16) > w - 12 else 16
		Art.text(self, text, Vector2(w / 2.0, ty), fs, Color.WHITE if not disabled else Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER, 2)
		if sub != "":
			# a sub line that would run over the corner rivets closes up its double spaces
			var st := sub
			while Art.text_width(st, 8) > w - 14 and st.contains("  "):
				st = st.replace("  ", " ")
			Art.text(self, st, Vector2(w / 2.0, ty + 12), 8, Color.WHITE if not disabled else Color("c8ccd2"), HORIZONTAL_ALIGNMENT_CENTER, 2)

class BeltSlot extends Control:
	## One consumable on the squad belt. Click to use it on the selected soldier.
	var hud
	var idx := 0
	var hover := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func(): hover = true)
		mouse_exited.connect(func(): hover = false)
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if idx < Run.belt.size():
				hud.b.use_belt(idx)
			else:
				Sfx.play("deny")
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		Tip.clear(self)
		var ink := Color(0.05, 0.035, 0.03)
		draw_rect(Rect2(0, 0, size.x, size.y), ink)
		draw_rect(Rect2(1, 1, size.x - 2, size.y - 2), Color("2a2e34") if not hover else Color("3a4048"))
		if idx >= Run.belt.size():
			Art.text(self, "BELT" if size.x >= 34 else "-", Vector2(size.x / 2, 19), 8, Color("4a505a"), HORIZONTAL_ALIGNMENT_CENTER)
			Tip.zone(self, Rect2(Vector2.ZERO, size), "EMPTY BELT SLOT", Data.keyword("belt").text + " Belt items you find land here on their own.", Color("62d26f"))
			return
		var it: Dictionary = Run.belt[idx]
		var icon: String = Data.BELT_ICONS.get(Data.ITEMS[it.id].use, "ic_card")
		draw_texture_rect(Art.tex[icon], Rect2(size.x / 2 - 8, 3, 16, 16), false)
		# the first word whole, in the small font when the pixel font would spill past the slot
		var word: String = Data.item_name(it).split(" ")[0].to_upper()
		if Art.text_width(word, 8) <= size.x - 4:
			Art.text(self, word, Vector2(size.x / 2, 28), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER)
		elif Art.text_width(word, 16, true) <= size.x - 2:
			Art.text(self, word, Vector2(size.x / 2, 28), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
		else:
			Art.text(self, word.substr(0, 4), Vector2(size.x / 2, 28), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
		Tip.zone(self, Rect2(Vector2.ZERO, size), "BELT: " + Data.item_name(it).to_upper(), "%s Click to use it on the selected soldier: no card, no energy." % Data.ITEMS[it.id].text, Color("62d26f"))

class Tag extends Control:
	## A soldier's dog tag in the roster: portrait, name, level, HP and adrenaline.
	var hud
	var u: Unit = null
	var hover := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func(): hover = true)
		mouse_exited.connect(func(): hover = false)
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and u != null:
			accept_event()
			if hud.b.state == "player":
				hud.b.select_unit(u)
	func _process(_d: float) -> void:
		queue_redraw()
	func jets_ready(x: Unit) -> bool:
		## Jet Boots still full this turn: the soldier can fly, so the tag shouldn't stamp them DONE.
		return x.fuel_max > 0 and x.fuel >= x.fuel_max and not x.trapped
	func _draw() -> void:
		if u == null:
			return
		var w := size.x
		var h := size.y
		var sel: bool = u == hud.b.sel
		var base := Color("9aa2ae") if not u.dead else Color("4a3a3a")
		var x0 := 8.0 if sel else 0.0
		draw_rect(Rect2(x0, 0, w, h), Color(0.05, 0.035, 0.03))
		draw_rect(Rect2(x0 + 1, 1, w - 2, h - 2), base.darkened(0.25))
		draw_rect(Rect2(x0 + 1, 1, w - 2, 1), base.lightened(0.2))
		draw_circle(Vector2(x0 + 6, h / 2.0), 2.5, Color(0.05, 0.035, 0.03))
		if sel:
			draw_rect(Rect2(x0 - 1, -1, w + 2, h + 2), Color("ffd23a"), false, 1.0)
		elif hover:
			draw_rect(Rect2(x0, 0, w, h), Color(1, 1, 1, 0.5), false, 1.0)
		if h < 20:
			# T3: compact tag, name and HP bar only
			Art.text(self, u.def.name, Vector2(x0 + 12, 9), 8, Color.WHITE if not u.dead else Color("8a7a7a"))
			if u.dead:
				Art.text(self, "DOWN" if u.downed else "KIA", Vector2(x0 + w - 4, 9), 8, Color("ffb23e") if u.downed else Color("ff4d3d"), HORIZONTAL_ALIGNMENT_RIGHT)
				return
			var cx := x0 + 72.0
			var cw := w - 76.0
			draw_rect(Rect2(cx, 4, cw, 4), Color(0.05, 0.035, 0.03))
			draw_rect(Rect2(cx, 4, roundf(cw * u.hp / float(u.max_hp)), 4), Color("62d26f") if u.hp > u.max_hp * 0.3 else Color("ff4d3d"))
			if hud.b.state == "player" and not hud.b.can_act(u):
				draw_rect(Rect2(x0 + 1, 1, w - 2, h - 2), Color(0.05, 0.035, 0.03, 0.55))
			return
		# portrait: head crop of the idle frame
		var m: Dictionary = Art.meta[u.sheet]
		draw_texture_rect_region(Art.tex[u.sheet], Rect2(x0 + 11, 1, 22, 22), Rect2(4, 2, 11, 11) if m.frame[0] == 24 else Rect2(6, 3, 11, 11))
		if u.dead:
			draw_texture_rect(Art.tex.ic8_skull, Rect2(x0 + 16, 6, 12, 12), false)
		Art.draw_tags(self, Vector2(x0 + 20, 16), u.s.tags, 0.75)
		Art.text(self, u.def.name, Vector2(x0 + 36, 11), 8, Color.WHITE if not u.dead else Color("8a7a7a"))
		var b: Battle = hud.b
		var waiting: int = b.pending_rewards(u)
		if waiting > 0 and not u.dead:
			# X3: promotions and finds wait for END TURN; the tag shows how many
			var tx := "+%d LV%d" % [waiting, u.s.lvl]
			Art.text(self, tx, Vector2(x0 + w - 4, 11), 8, Color("62d26f"), HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			Art.text(self, "LV%d" % u.s.lvl, Vector2(x0 + w - 4, 11), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_RIGHT)
		var stamp := ""
		if not u.dead and b.state == "player":
			# energy pips after the name, then a DONE stamp once they have nothing left
			var nb := maxi(3, u.energy)
			var px := maxf(74.0, 40.0 + Art.text_width(u.def.name, 8))  # a long recruit name pushes the pips right
			for i in nb:
				var bx := x0 + px + i * 7
				draw_rect(Rect2(bx, 4, 5, 7), Color(0.05, 0.035, 0.03))
				draw_rect(Rect2(bx + 1, 5, 3, 5), Color("ffd23a") if i < u.energy else Color("3b3f45"))
			if not b.can_act(u) and not jets_ready(u):
				draw_rect(Rect2(x0 + 1, 1, w - 2, h - 2), Color(0.05, 0.035, 0.03, 0.55))
				stamp = "PINNED" if u.trapped else "DONE"  # T6; drawn after the bars so they don't cover it
			if b.inspect:
				# P7: ALT intel sits on the plate's top row, instead of stacked over the squad
				var info := "%dE MV%s ADR%d%s" % [u.energy, Data.meters(maxf(0, u.move_left)), u.adr, " OW" if u.overwatch > 0 else ""]
				draw_rect(Rect2(x0 + 34, 2, w - 36, 11), Color(0.05, 0.035, 0.03, 0.95))
				Art.text(self, info, Vector2(x0 + 36, 11), 8, Color("62d26f") if b.can_act(u) else Color("9aa2ae"))
		if not u.dead:
			var bw := w - 40
			draw_rect(Rect2(x0 + 36, 14, bw, 4), Color(0.05, 0.035, 0.03))
			draw_rect(Rect2(x0 + 36, 14, roundf(bw * u.hp / float(u.max_hp)), 4), Color("62d26f") if u.hp > u.max_hp * 0.3 else Color("ff4d3d"))
			draw_rect(Rect2(x0 + 36, 19, roundf(bw * u.adr / 100.0), 2), Color("ffb23e") if u.adr >= 100 else Color("ff7a3d"))
			var xp_lo := Run.xp_floor(u.s)
			var xp_hi := Run.xp_for_next(u.s)
			var f := clampf(float(u.s.xp - xp_lo) / maxf(1, xp_hi - xp_lo), 0, 1)
			draw_rect(Rect2(x0 + 36, 22, roundf(bw * f), 1), Color("53d4e2"))
		else:
			Art.text(self, "DOWN" if u.downed else "KIA", Vector2(x0 + 36, 21), 8, Color("ffb23e") if u.downed else Color("ff4d3d"))
		if stamp != "":
			# a dark plate over the right end of the bars, so the stamp reads instead of mixing with HP
			var sw := Art.text_width(stamp, 8) + 6
			draw_rect(Rect2(x0 + w - 6 - sw, 13, sw + 3, 10), Color(0.05, 0.035, 0.03, 0.92))
			Art.text(self, stamp, Vector2(x0 + w - 6, 21), 8, Color("ff4d3d"), HORIZONTAL_ALIGNMENT_RIGHT, 1)

class PauseMenu extends Control:
	## N7: the game menu. In battle Esc pauses under it; everywhere else (HQ, its rooms, the
	## debrief, the results) Esc or a MENU button opens it. It says what is saved, saves on the
	## spot outside battle, and quits to the title or out of the game. Runs while the tree is paused.
	var hud = null         # the battle HUD, or null outside battle
	var main = null        # the game (main.gd)
	var page := "menu"     # "menu", "controls", "manual" (S8), "bug" (H1), "quit" or "exit"
	var man_page := 0
	var n_menu := 5
	var note := ""         # what is saved, shown under the title
	const CONTROLS := [
		["CLICK A CARD / 1-9", "Arm a card, then click to fire"],
		["RIGHT-CLICK / ESC", "Cancel the armed card"],
		["CLICK GROUND", "Walk the selected soldier"],
		["CLICK A SOLDIER / TAB, E, Q", "Select a soldier"],
		["SPACE", "NEXT soldier; hold in the enemy turn to speed it up"],
		["F", "Always fast-forward enemy turns (on/off)"],
		["ENTER", "END TURN (asks twice while anyone can act)"],
		["M", "Auto-move with mobility cards"],
		["BACKSPACE", "Undo the last walk, if nothing happened on it"],
		["R", "Swap a card for a new draw (1 energy, once a turn)"],
		["WHEEL / [ ]", "Set a grenade's fuse"],
		["SHIFT", "Hold a steady aim (ends that soldier's walking)"],
		["ALT / V", "Intel on every soldier"],
		["J", "Jet Boots, when equipped"],
	]
	const HQ_CONTROLS := [
		["RIGHT-CLICK / ESC", "Go back a step; at HQ itself, open this menu"],
		["H", "HQ"],
		["Q", "Quartermaster"],
		["W", "Workshop"],
		["A", "Armory"],
		["D", "Doc's Lab"],
		["B", "Barracks"],
		["M", "Memorial"],
		["U", "Upgrade HQ"],
		["G", "Dial the gate (the War Room in a campaign)"],
		["1-5", "Open a soldier's Dossier"],
		["Q / E   TAB", "In a Dossier: next soldier, next tab"],
		["F12", "Save a screenshot, any time"],
	]
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		if main == null and hud != null:
			main = hud.get_parent()
		note = save_now()
		build()
	func battle():
		## The battle under the menu, or null.
		if hud != null and is_instance_valid(hud) and is_instance_valid(hud.b):
			return hud.b
		return null
	func lesson() -> bool:
		var b = battle()
		return b != null and b.in_lesson()
	func live_run() -> bool:
		## A quick run (or Daily Op) still going: not over, not a lesson.
		if Run.campaign() or Run.soldiers.is_empty() or Run.alive_count() == 0:
			return false
		var sc = main.get("screen") if main != null else null
		if sc != null and is_instance_valid(sc) and str(sc.get("mode") if sc.get("mode") != null else "") in ["lost", "final"]:
			return false  # the run is over and its save already cleared
		return true
	func save_now() -> String:
		## Outside battle the game saves the moment the menu opens. Says what is on disk.
		var b = battle()
		if b != null:
			if b.in_lesson() or b.tutorial():
				return "Boot camp keeps nothing, so there is nothing to save."
			if b.practice():
				return "Nothing on the practice range is kept."
			if Run.campaign():
				return "The war was saved at HQ before this op. Quitting now loses only this op."
			if Run.run_head().size():
				return "Your run was saved just before this level."
			return ""
		if Run.campaign():
			Run.save_campaign()
			return "SAVED. The war is in campaign slot %d." % (int(Run.camp.slot) + 1)
		if live_run():
			Run.mission = Run.history.size()
			# the run order or the level is already picked here: come back to this screen, not HQ
			# (HQ would roll a new dial, and the level picked here was already burned)
			var sc = main.get("screen") if main != null else null
			var md := str(sc.get("mode")) if sc != null and is_instance_valid(sc) and sc.get("mode") != null else ""
			if md in ["orders", "route", "brief"] and not Run.level.is_empty() or md == "orders":
				Run.save_run(md)
				return "SAVED. CONTINUE RUN on the title brings you back to this screen."
			Run.save_run()
			return "SAVED. CONTINUE RUN on the title brings you back to HQ."
		return ""
	func calls(on: bool) -> void:
		## The operator's tablet sits on a higher layer: tuck it away while the menu is up.
		if main != null and "call_layer" in main and main.call_layer != null:
			main.call_layer.visible = on
	func build() -> void:
		for c in get_children():
			c.queue_free()
		var opts: Array = []
		var in_b: bool = battle() != null
		var saves: bool = not in_b and (Run.campaign() or live_run())  # outside battle, quitting saves first
		match page:
			"menu":
				opts = [["RESUME", Color("62d26f"), resume], ["CONTROLS", Color("53d4e2"), func(): go("controls")], ["FIELD MANUAL", Color("b48cff"), func(): man_page = 0; go("manual")], ["SETTINGS", Color("53d4e2"), settings],
					["REPORT A BUG", Color("ffb23e"), func(): go("bug")],
					["SAVE AND QUIT" if saves else "QUIT TO TITLE", Color("ff4d3d"), func(): go("quit")],
					["QUIT GAME", Color("9aa2ae"), func(): go("exit")]]
				if OS.has_feature("web"):
					opts.pop_back()  # a browser tab closes itself
				if lesson() and int(battle().mission.get("lesson_i", 0)) > 0:
					opts.insert(4, ["BACK TO LESSON 1", Color("9aa2ae"), restart_camp])  # H2
				n_menu = opts.size()
			"bug":
				opts = [["OPEN THE FOLDER", Color("ffb23e"), func(): Sfx.play("click"); Diary.open_folder()], ["SCREENSHOT NOW", Color("53d4e2"), shot_now], ["BACK", Color("9aa2ae"), func(): go("menu")]]
			"controls":
				opts = [["BACK", Color("9aa2ae"), func(): go("menu")]]
			"manual":
				opts = [["BACK", Color("9aa2ae"), func(): go("menu")]]
				if manual(battle()).size() > MAN_ROWS:
					opts.append(["MORE", Color("b48cff"), func(): man_page = (man_page + 1) % ceili(manual(battle()).size() / float(MAN_ROWS)); go("manual")])
			"quit":
				opts = [["SAVE AND QUIT" if saves else "QUIT", Color("ff4d3d"), quit], ["STAY", Color("62d26f"), func(): go("menu")]]
			"exit":
				opts = [["QUIT GAME", Color("ff4d3d"), exit_game], ["STAY", Color("62d26f"), func(): go("menu")]]
		var y := 300.0 if page != "controls" else 446.0
		if page == "menu":
			y = 178.0
		elif page == "bug":
			y = 400.0
		for i in opts.size():
			var bt := PixButton.new()
			bt.process_mode = Node.PROCESS_MODE_ALWAYS
			bt.text = opts[i][0]
			bt.color = opts[i][1]
			bt.size = Vector2(240, 34)
			if page in ["quit", "exit"]:
				bt.size = Vector2(240, 36)
				bt.position = Vector2(480 - 250 + i * 260, y)
			elif page == "manual":
				bt.size = Vector2(180, 32)
				bt.position = Vector2(480 - 95 * opts.size() + 5 + i * 190, 456)
			elif page == "bug":
				bt.size = Vector2(200, 36)
				bt.position = Vector2(480 - 315 + i * 215, y)
			elif page == "controls":
				bt.size = Vector2(240, 36)
				bt.position = Vector2(360, y)
			else:
				bt.position = Vector2(360, y + i * 42)
			bt.pressed.connect(opts[i][2])
			add_child(bt)
	func go(p: String) -> void:
		Sfx.play("click")
		page = p
		build()
	const MAN_ROWS := 12
	static func manual(b) -> Array:
		## S8: one line on every system the player has met so far. Systems not met stay hidden, so the
		## manual grows with the player. [name, what it does]
		var out: Array = [
			["CARDS AND ENERGY", "3 energy a turn; a card's cost is in its corner. R swaps a card for a new draw once a turn."],
			["MOVING", "Click ground to walk. BACKSPACE takes back a walk that changed nothing else."],
			["ADRENALINE AND OVERDRIVE", "Hits and kills fill adrenaline. At 100 a soldier is pumped and their Overdrive card turns up."],
			["ALERT", "Sit on one screen too long and alert climbs each enemy phase: more enemies, tougher ones."],
			["PUSH ZONE", "End a turn in it to scroll ahead early and cut the alert. It locks while enemies stand in it."],
			["BOUNTY BOARD", "Three optional goals each level, paid in scrip."],
			["WATER", "Anything that falls in drowns. Blasts can take the ground out from under you."],
			["DOG TAGS", "A downed soldier spends a dog tag and is back at the next camp. Out of tags, they're gone."],
			["DUOS", "Two pumped squadmates close together can play a shared duo card."],
		]
		if Run.soldiers.any(func(s): return int(s.lvl) >= 2):
			out.append(["LEVEL-UPS", "Pick a card, a stat or a perk. REROLL deals new options; BANISH drops one for the run."])
			out.append(["REROLL TOKENS", "One pool: spend them on a level-up or at the gunsmith."])
		if Run.mission >= 1 or Run.campaign():
			out.append(["HQ", "Between levels: buy at the Quartermaster, change cards at the Workshop, equip at the Armory."])
			out.append(["CARD BENCH", "Click a card in a Dossier deck for every upgrade: polish, mods, merge, evolve, burn."])
			out.append(["DETOURS", "Side areas after the camp. Pick one for extra pay."])
		if Run.stash.size() or Run.soldiers.any(func(s): return s.has("equip") and s.equip.values().any(func(it): return it != null)):
			out.append(["GEAR", "Weapon, armor and two kits. Rarer gear rolls more affixes. Hover a stat on the Dossier for its sources."])
		if Run.gear.size() or Run.cmd.size():
			out.append(["SQUAD KIT", "Squad gear and standing orders help everyone. Listed under the squad bar at HQ."])
		if int(Run.meta.get("salvage", 0)) > 0 or not Run.meta.get("hq", {}).is_empty():
			out.append(["SALVAGE", "Kept between runs. Pays for HQ upgrades, surgeries and Vharr tech."])
		if Run.hq("doc") >= 1:
			out.append(["DOC'S LAB", "Surgeries go on a class (a person in the campaign) and stay."])
		if Run.campaign():
			out.append(["THE WAR", "Hold sectors for income after every op. Ranks, bonds and personal orders grow your company."])
		if is_instance_valid(b) and b.mission.has("biome") and Data.BIOMES.has(b.mission.biome):
			var bm: Dictionary = Data.BIOMES[b.mission.biome]
			out.append([String(bm.name), String(bm.text)])
		if is_instance_valid(b) and Data.EVENTS.has(b.mission.get("event", "")):
			var ev: Dictionary = Data.EVENTS[b.mission.event]
			out.append([String(ev.name), String(ev.text)])
		# C4: every way to get stronger, where it happens and what it costs, on pages of its own
		while out.size() % MAN_ROWS != 0:
			out.append(["", ""])
		out.append_array(stronger_rows())
		return out
	static func stronger_rows() -> Array:
		var sp: Array = Data.SHOP_PRICE
		return [
			["GETTING STRONGER", "Every way to make the squad stronger, where it happens and what it costs (base prices)."],
			["LEVELING UP", "In the field, free. Pick a card, a stat or an ability. From level %d a level-up can trim a card; past %d cards a second ability or stat replaces the card." % [Data.TRIM_LEVEL, Data.DECK_SWAP]],
			["ABILITIES", "Level-up picks from each soldier's specialist paths: MINOR first, then MAJOR, then the CAPSTONE."],
			["NEW CARDS", "Quartermaster at HQ: %d / %d / %d scrip by rarity. Supply drops and crates give free picks." % [sp[0], sp[1], sp[2]]],
			["POLISH", "Workshop or a Dossier card: %d scrip. One card goes a rarity higher." % Services.POLISH],
			["GUNSMITH MODS", "Workshop or a Dossier card: %d scrip. Pierce, more pellets or a cheaper cost, %d per card." % [Data.MOD_PRICE, Data.MAX_MODS]],
			["MERGE", "Workshop or a Dossier card: free. Three copies of a card at one rarity become one copy a rarity higher. Gear merges the same way at the Armory."],
			["EVOLVE", "Workshop: free. An Epic card plus its matching kit becomes a new weapon card."],
			["BURN", "Workshop: %d scrip. Removes a card so the rest come up more often. Decks keep %d." % [Services.BURN, Services.MIN_DECK]],
			["GEAR", "Armory: a weapon, armor and two kits per soldier. Bosses, crates and detours drop it; rarer gear rolls more stats."],
			["BARRACKS", "Drill Sergeant: %d scrip buys a level for a soldier behind the squad's best. Cross-training: %d scrip for another class's card." % [Data.DRILL_PRICE, Data.XTRAIN_PRICE]],
			["SALVAGE", "Kept between runs. HQ upgrades cost %d / %d / %d; a Doc's Lab surgery costs %d and stays." % [Data.HQ_COST[0], Data.HQ_COST[1], Data.HQ_COST[2], Data.SURGERY_SALVAGE]],
		]
	func settings() -> void:
		## R5: the settings panel sits over the menu until BACK
		var sp: Control = preload("res://scripts/settings.gd").new()
		add_child(sp)
	func resume() -> void:
		Sfx.play("click")
		get_tree().paused = false
		calls(true)
		queue_free()
	func restart_camp() -> void:
		Sfx.play("click")
		get_tree().paused = false
		calls(true)
		main.start_training.call_deferred(0)
		queue_free()
	func shot_now() -> void:
		## The screenshot shows the game, not this panel: hide it for the frame, then come back.
		visible = false
		await get_tree().process_frame
		var sk = main.get("shot_key") if main != null else null
		if sk != null:
			await sk.snap()
		visible = true
	func leave_note() -> void:
		## H3: where the tester stopped
		var qb = battle()
		if qb != null:
			Diary.line(("QUIT boot camp at lesson %d" % (int(qb.mission.get("lesson_i", 0)) + 1)) if qb.in_lesson() else ("QUIT mid-mission: %s, round %d" % [Diary.where(qb), qb.round_n]))
		else:
			Diary.line("SAVE AND QUIT outside battle")
	func settle() -> void:
		## Outside battle: crates already opening on the debrief land in the stash, then save once more.
		var sc = main.get("screen") if main != null else null
		if sc != null and is_instance_valid(sc) and sc.get("crates") is Array:
			for c in sc.crates:
				if c.open_t >= 0 and not c.shown:
					c.shown = true
					Run.add_loot(c.item)
		save_now()
	func quit() -> void:
		get_tree().paused = false
		calls(true)
		leave_note()
		if battle() != null:
			if Run.campaign():
				# like closing the window mid-op: the war rolls back to the last HQ save
				Run.load_campaign(int(Run.camp.slot))
		else:
			settle()
		queue_free()
		main.show_title()
	func exit_game() -> void:
		leave_note()
		if battle() == null:
			settle()
		get_tree().quit()
	func _input(ev: InputEvent) -> void:
		# right-click backs out like Esc (the game is paused, so the main screen can't map it)
		var back: bool = ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT
		if back or (ev is InputEventKey and ev.pressed and not ev.echo):
			if back or ev.keycode == KEY_ESCAPE:
				if page == "menu":
					resume()
				else:
					go("menu")
			get_viewport().set_input_as_handled()
	func _process(_d: float) -> void:
		queue_redraw()
	func quit_line() -> String:
		## What quitting costs, said plainly.
		if lesson():
			return "Boot camp stops here. TRAINING on the title starts it again, and SKIP jumps past a lesson."
		if battle() != null:
			if Run.campaign():
				return "This op is lost. The war picks up from your last HQ save."
			if Run.run_head().size():
				return "Your run is saved at HQ. CONTINUE RUN on the title takes you back to HQ, just before this level."
			return "This run is lost. Salvage, HQ upgrades and unlocks you already earned are kept."
		if Run.campaign():
			return "The war is saved. Pick slot %d under CAMPAIGN on the title to carry on." % (int(Run.camp.slot) + 1)
		if live_run():
			return "Your run is saved. CONTINUE RUN on the title brings you back to HQ."
		return "Salvage, HQ upgrades and unlocks are always kept."
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 960, 540), Color(0.02, 0.02, 0.04, 0.8))
		var r := Rect2(150, 90, 660, 410) if page == "controls" else Rect2(280, 130, 400, 240)
		if page == "manual":
			r = Rect2(70, 40, 820, 460)
		if page == "menu":
			r = Rect2(280, 82, 400, 112 + n_menu * 42)
		elif page == "bug":
			r = Rect2(150, 110, 660, 340)
		if page in ["quit", "exit"]:
			r = Rect2(200, 170, 560, 190)
		draw_rect(r.grow(2), Color(0.05, 0.035, 0.03))
		draw_rect(r, Color("2a2e34"))
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2), Color("6c7480"))
		match page:
			"menu":
				Art.text(self, "PAUSED" if battle() != null else "MENU", Vector2(480, 124), 32, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 3)
				if note != "":
					var lines := CardView.wrap_text(note, 370, 16)
					for i in mini(lines.size(), 2):
						Art.text(self, lines[i], Vector2(480, 144 + i * 14 + (7 if lines.size() == 1 else 0)), 16, Color("62d26f") if note.begins_with("SAVED") else Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
			"bug":
				# H1: what to send and where it is
				Art.text(self, "REPORT A BUG", Vector2(480, 148), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 2)
				Art.text(self, "BUILD " + Diary.build().to_upper(), Vector2(480, 170), 8, Color("53d4e2"), HORIZONTAL_ALIGNMENT_CENTER)
				var rows := ["Press F12 any time to save a screenshot (SCREENSHOT NOW takes one of the game).",
					"Send us, from the folder below:",
					"    screenshots/  the pictures you took",
					"    logs/godot.log  what the game was doing (send it before you restart)",
					"    playtest_diary.txt  your missions, times and who went down",
					"Tell us the build, what you were doing, and what you expected to happen."]
				for i in rows.size():
					Art.text(self, rows[i], Vector2(180, 202 + i * 22), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 2, true)
				var fsz := 16 if Art.text_width(Diary.folder(), 16, true) < 630 else 8
				Art.text(self, Diary.folder(), Vector2(480, 352), fsz, Color("ffb23e"), HORIZONTAL_ALIGNMENT_CENTER, 2, fsz == 16)
			"manual":
				# S8: every system met so far, one line each
				var es := manual(battle())
				var pages := ceili(es.size() / float(MAN_ROWS))
				Art.text(self, "FIELD MANUAL" + ("  %d/%d" % [man_page + 1, pages] if pages > 1 else ""), Vector2(480, 70), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 2)
				Art.text(self, "Everything you've run into so far. More shows up as you meet it.", Vector2(480, 88), 16, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
				var shown: Array = es.slice(man_page * MAN_ROWS, (man_page + 1) * MAN_ROWS)
				var ry := 118.0
				for e in shown:
					Art.text(self, e[0], Vector2(90, ry), 8, Color("b48cff"))
					var lines: Array = CardView.wrap_text(e[1], 575, 16)
					for k in mini(2, lines.size()):
						Art.text(self, lines[k], Vector2(300, ry + k * 13), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
					ry += 9 + 13 * mini(2, lines.size())
			"controls":
				var rows: Array = CONTROLS if battle() != null else HQ_CONTROLS
				Art.text(self, "CONTROLS" if battle() != null else "HQ CONTROLS", Vector2(480, 120), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 2)
				# every row clear of the BACK button and inside the panel, the longest (R) included
				for i in rows.size():
					Art.text(self, rows[i][0], Vector2(420, 150 + i * 21), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_RIGHT)
					Art.text(self, rows[i][1], Vector2(440, 150 + i * 21), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
			"quit", "exit":
				var head := "SAVE AND QUIT TO TITLE?" if battle() == null and (Run.campaign() or live_run()) else "QUIT TO TITLE?"
				if page == "exit":
					head = "QUIT THE GAME?"
				Art.text(self, head, Vector2(480, 210), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 2)
				var lines := CardView.wrap_text(quit_line(), 520, 16)
				for i in lines.size():
					Art.text(self, lines[i], Vector2(480, 246 + i * 18), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)

class Coach extends Control:
	## N1/N5: new-player tips in the Quartermaster's box style. NEXT pages through the queue;
	## SKIP drops the rest; DON'T SHOW AGAIN turns every tip off for good.
	var hud
	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var x := 560.0
		for bb in [["NEXT", 0], ["SKIP", 1], ["DON'T SHOW AGAIN", 2]]:
			var bt := PixButton.new()
			bt.text = bb[0]
			bt.color = Color("ffd23a") if bb[1] == 0 else Color("9aa2ae")
			bt.size = Vector2(Art.text_width(bb[0], 8) + 30, 22)
			bt.position = Vector2(x, 118)
			x += bt.size.x + 8
			var k: int = bb[1]
			bt.pressed.connect(func(): press(k))
			add_child(bt)
	func press(k: int) -> void:
		Sfx.play("click")
		if k == 2:
			Run.meta["tips_off"] = true
			Run.save_meta()
		if k == 0 and hud.coach_queue.size() > 1:
			hud.coach_queue.pop_front()
			return
		if k > 0:
			hud.b.coach_left.clear()  # P1: SKIP drops the pages still to come as well
		hud.coach_queue.clear()
		queue_free()
	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			accept_event()
			if ev.button_index == MOUSE_BUTTON_LEFT:
				press(0)
	func _input(ev: InputEvent) -> void:
		# keys page the tips too, and never reach the battle underneath
		if ev is InputEventKey and ev.pressed and not ev.echo:
			if ev.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
				press(0)
			elif ev.keycode == KEY_ESCAPE:
				press(1)
			get_viewport().set_input_as_handled()
	func _process(_d: float) -> void:
		if hud.coach_queue.is_empty():
			queue_free()
		queue_redraw()
	func _draw() -> void:
		if hud.coach_queue.is_empty():
			return
		var pg: Array = hud.coach_queue[0]
		draw_rect(Rect2(0, 0, 960, 540), Color(0.02, 0.02, 0.04, 0.35))
		var r := Rect2(24, 34, 912, 112)
		draw_rect(r, Color(0.05, 0.035, 0.03, 0.96))
		draw_rect(r, Color("ffd23a"), false, 2.0)
		draw_rect(Rect2(36, 46, 60, 60), Color("2e3a24"))
		Art.text(self, pg[0], Vector2(66, 82), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 2)
		var more: int = hud.coach_queue.size() - 1
		Art.text(self, pg[1] + ("   %d MORE" % more if more > 0 else ""), Vector2(110, 56), 8, Color("ffd23a"))
		var y := 78.0
		for ln in CardView.wrap_text(pg[2], 800, 16):
			Art.text(self, ln, Vector2(110, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 2, true)
			y += 16

class ModalBG extends Control:
	var title := ""
	var sub := ""
	var who = null
	var kind := ""
	var banish := false
	var foot := ""          # the deck viewer's pile counts
	var views: Array = []   # the option cards, so a level-up can say what the hovered one changes
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
	static func title_level(t: String) -> int:
		## "ROOK  LEVEL 9  (1 OF 3)" > 9: the number after LEVEL, not the queue count at the end
		return t.get_slice("LEVEL ", 1).get_slice(" ", 0).to_int() if t.contains("LEVEL ") else 0
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		if kind == "gear":
			return  # the gear panel draws its own frame
		draw_rect(Rect2(0, 0, 960, 540), Color(0.02, 0.02, 0.04, 0.78))
		var r := Rect2(100, 120, 760, 310) if kind != "deck" else Rect2(60, 70, 840, 466)
		draw_rect(r.grow(2), Color(0.05, 0.035, 0.03))
		draw_rect(r, Color("3a3f48"))
		draw_rect(r.grow(-3), Color("2a2e34"))
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 2), Color("6c7480"))
		for p in [r.position + Vector2(6, 6), Vector2(r.end.x - 8, r.position.y + 6), Vector2(r.position.x + 6, r.end.y - 8), r.end - Vector2(8, 8)]:
			draw_rect(Rect2(p, Vector2(2, 2)), Color("9aa2ae"))
		# hazard strip header
		var hz: Texture2D = Art.tex.ui_hazard
		var x := r.position.x
		while x < r.end.x:
			draw_texture_rect_region(hz, Rect2(x, r.position.y - 16, minf(32, r.end.x - x), 8), Rect2(0, 0, minf(32, r.end.x - x), 8))
			x += 32
		Art.text(self, title, Vector2(480, r.position.y + 30), 16, Color("ffd23a") if kind == "level" else Color("ffb23e"), HORIZONTAL_ALIGNMENT_CENTER, 2)
		var y := r.position.y + 52
		for line in CardView.wrap_text(sub, r.size.x - 60, 16):
			Art.text(self, line, Vector2(480, y), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
			y += 14
		if who != null and who is Unit and kind != "deck":
			var t := Time.get_ticks_msec() / 160
			Art.draw_char(self, who.sheet, "cheer", t % 2, Vector2(170, 360), 1, false, 0, 1.0, 0, false, 2.5)
			# the title names the level being picked for (it can trail the soldier's level when several queue up)
			var lv: int = title_level(title) if kind == "level" else 0
			Art.text(self, "LV %d" % (lv if lv > 0 else who.s.lvl), Vector2(170, 384), 16, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
		if kind == "level" and who != null and who is Unit:
			draw_now(who)
		if kind == "level":
			# a plate under the two help lines: without it they run over the squad's tags below the box
			var hw := Art.text_width("REROLL (one token, also good at the gunsmith) deals three new options.  BANISH removes one option from this soldier's pool for the run.", 16, true)
			draw_rect(Rect2(480 - hw / 2 - 8, 435, hw + 16, 33), Color(0.05, 0.035, 0.03, 0.92))
			Art.text(self, "Abilities come from the soldier's specialist paths (gold label): MINOR, then MAJOR, then CAPSTONE.", Vector2(480, 448), 16, Color("c9bfa8"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
			Art.text(self, "REROLL (one token, also good at the gunsmith) deals three new options.  BANISH removes one option from this soldier's pool for the run.", Vector2(480, 463), 16, Color("c9bfa8"), HORIZONTAL_ALIGNMENT_CENTER, 2, true)
		elif who != null and kind == "deck":
			Art.draw_char(self, who.sheet, "idle", (Time.get_ticks_msec() / 200) % 4, Vector2(100, 200), 1, false, 0, 1.0, 0, true, 2.0)
			if foot != "":
				Art.text(self, foot, Vector2(510, 150), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER, 1)

	func draw_now(u: Unit) -> void:
		## A level-up's mini loadout, right of the options: what the soldier has now, and what the
		## hovered option changes (HP 32 > 36, DECK 11 > 12).
		var o := {}
		for v in views:
			if is_instance_valid(v) and v.hover:
				o = v.opt
		var x := 750.0
		var y := 196.0
		var dim := Color("c9bfa8")
		var up := Color("62d26f")
		Art.text(self, "%s NOW" % u.def.name, Vector2(x, y), 8, Color("9aa2ae"))
		y += 16
		var st: String = o.get("id", "") if o.get("kind", "") == "stat" else ""
		var tier: int = int(o.get("tier", 0))
		var rows: Array = [
			["HP %d" % u.max_hp, ("HP %d > %d" % [u.max_hp, u.max_hp + Run.STAT_TIERS.hp[tier]]) if st == "hp" else ""],
			["DODGE %d" % u.dodge, ("DODGE %d > %d" % [u.dodge, u.dodge + Run.STAT_TIERS.dodge[tier]]) if st == "dodge" else ""],
			["MOVE +%s" % Data.meters(u.s.bonus.get("move", 0)) if u.s.bonus.get("move", 0) else "MOVE base", ("MOVE +%s" % Data.meters(Run.STAT_TIERS.move[tier])) if st == "move" else ""],
			["DECK %d cards" % u.s.deck.size(), ("DECK %d > %d" % [u.s.deck.size(), u.s.deck.size() + 1]) if o.get("kind", "") == "card" else ""],
		]
		for r in rows:
			Art.text(self, r[1] if r[1] != "" else r[0], Vector2(x, y), 16, up if r[1] != "" else dim, HORIZONTAL_ALIGNMENT_LEFT, 1, true)
			y += 12
		if o.get("kind", "") == "perk":
			Art.text(self, "+ new ability", Vector2(x, y), 16, up, HORIZONTAL_ALIGNMENT_LEFT, 1, true)
			y += 12
		y += 6
		Art.text(self, "GEAR", Vector2(x, y), 8, Color("9aa2ae"))
		y += 14
		for slot in ["weapon", "armor", "kit1", "kit2"]:
			var it = u.s.equip.get(slot) if u.s.has("equip") else null
			var nm: String = Data.item_name(it) if it != null else "-"
			while nm.length() > 3 and Art.text_width(nm, 16, true) > 100:
				nm = nm.substr(0, nm.length() - 1)
			Art.text(self, nm, Vector2(x, y), 16, Data.tier_color(int(it.tier)).lightened(0.2) if it != null else Color("6c7480"), HORIZONTAL_ALIGNMENT_LEFT, 1, true)
			y += 12

class GuideLayer extends Control:
	## Boot camp: the frame and arrow on the card or button to click, drawn over the hand and buttons.
	var hud
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var b: Battle = hud.b
		if b != null and b.in_lesson():
			draw_guide(b)

	func draw_guide(b: Battle) -> void:
		## Boot camp: a pulsing frame and a bouncing arrow on the card or button the current step wants.
		var tg: Dictionary = b.boot_camp.guide_target()
		if not tg.has("r"):
			return
		var r: Rect2 = tg.r
		var p := 0.5 + 0.5 * sin(b.t / 5.0)
		var c := Color(1, 0.86, 0.25, 0.55 + 0.45 * p)
		var g := r.grow(3 + 2 * p)
		for k in 2:
			var gg := g.grow(k)
			draw_rect(gg, Color(0.05, 0.035, 0.03, 0.8) if k == 1 else c, false, 2.0)
		var ax := r.get_center().x
		var ay := r.position.y - 12 - 4 * p
		draw_colored_polygon(PackedVector2Array([Vector2(ax - 7, ay - 8), Vector2(ax + 7, ay - 8), Vector2(ax, ay)]), Color(0.05, 0.035, 0.03))
		draw_colored_polygon(PackedVector2Array([Vector2(ax - 5, ay - 7), Vector2(ax + 5, ay - 7), Vector2(ax, ay - 1)]), Color("ffd23a"))
		# the label sits beside the arrow, clear of the ENERGY panel left of the hand
		var lw := Art.text_width(tg.label, 8) + 10
		var lx := ax + 10 if ax + 10 + lw < 956 else ax - 10 - lw
		draw_rect(Rect2(lx, ay - 11, lw, 12), Color(0.05, 0.035, 0.03, 0.9))
		Art.text(self, tg.label, Vector2(lx + 5, ay - 2), 8, Color("ffd23a"))

class Overlay extends Control:
	## Top bar, boss bar, log, hint, the selected soldier's action panel and banners.
	var hud
	func _process(_d: float) -> void:
		queue_redraw()
	func draw_cine(c: Dictionary) -> void:
		## X1: the boss entrance. Black bars close in, the name slams down, the subtitle types out.
		var t: float = c.t
		var dur: float = c.dur
		var inn := clampf(t / 18.0, 0, 1)
		var out := clampf((dur - t) / 18.0, 0, 1)
		if c.get("skip", false):
			out = 0.0
		var k := minf(inn, out)
		var bar := 70.0 * k
		draw_rect(Rect2(0, 0, 960, bar), Color(0, 0, 0, 0.96))
		draw_rect(Rect2(0, 540 - bar, 960, bar), Color(0, 0, 0, 0.96))
		draw_rect(Rect2(0, bar + 112, 960, 64 * k), Color(0, 0, 0, 0.45 * k))
		var col: Color = c.c
		if t > 24:
			var nk := clampf((t - 24) / 8.0, 0, 1)
			var sz := 32
			var y := bar + 150.0
			var sc := 1.0 + (1.0 - nk) * 1.5
			var al := out * nk
			draw_rect(Rect2(0, y - 26, 960, 2), Color(col, 0.8 * al))
			Art.text(self, c.name, Vector2(480, y + (1.0 - nk) * -30), int(sz * sc) if sc < 1.6 else sz, col, HORIZONTAL_ALIGNMENT_CENTER, 3, false, al)
			var sub: String = c.sub
			var n := clampi(int((t - 40) / 1.5), 0, sub.length())
			if n > 0:
				Art.text(self, sub.substr(0, n), Vector2(480, y + 26), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, false, al)
			if t > 60:
				Art.text(self, "ANY KEY TO SKIP", Vector2(944, bar - 10), 8, Color(1, 1, 1, 0.35 * al), HORIZONTAL_ALIGNMENT_RIGHT)

	func draw_action_panel(b: Battle) -> void:
		## Big energy bolts and a movement gauge for the selected soldier, docked left of the hand.
		var u: Unit = b.sel
		if b.state != "player" or u == null or u.dead:
			return
		var ink := Color(0.05, 0.035, 0.03)
		var r := Rect2(maxf(160.0, hud.hand_x0 - 52), 440, 46, 98)
		draw_rect(r.grow(1), ink)
		draw_rect(r, Color(0.16, 0.18, 0.2, 0.94))
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color("6c7480"))
		Art.text(self, "ENERGY", Vector2(r.get_center().x, r.position.y + 10), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER)
		var cost: int = hud.preview_cost()
		var slots := clampi(maxi(3, u.energy), 3, 8)
		for i in slots:
			var bx := r.position.x + 4 + (i % 2) * 20
			var by := r.position.y + 14 + (i / 2) * 15
			var full := i < u.energy
			var spend := full and i >= u.energy - cost
			draw_rect(Rect2(bx, by, 18, 14), ink)
			if full:
				var a := 1.0
				if spend:
					a = 0.3 + 0.7 * float(b.t % 20 < 10)
				draw_rect(Rect2(bx + 1, by + 1, 16, 12), Color(0.4, 0.33, 0.08, a))
				draw_texture_rect(Art.tex.ic8_bolt, Rect2(bx + 3, by + 1, 12, 12), false, Color(1, 1, 1, a))
			else:
				draw_rect(Rect2(bx + 1, by + 1, 16, 12), Color("2b2f35"))
		# C1 momentum: three purple pips, the third card played this turn refunds an energy
		var mom := u.mom_n % Data.MOMENTUM
		for i in Data.MOMENTUM:
			var px := r.end.x + 3
			var py := r.position.y + 14 + i * 10
			draw_rect(Rect2(px, py, 7, 8), ink)
			draw_rect(Rect2(px + 1, py + 1, 5, 6), Color("b48cff") if i < mom else Color("2b2f35"))
		if mom == Data.MOMENTUM - 1 and b.t % 30 < 20:
			Art.text(self, "+1", Vector2(r.end.x + 7, r.position.y + 50), 8, Color("b48cff"), HORIZONTAL_ALIGNMENT_CENTER)
		var mv := maxf(0.0, u.move_left)
		var full_mv: float = maxf(1.0, b.full_move(u))
		var my := r.end.y - 26
		Art.text(self, "MOVE", Vector2(r.get_center().x, my), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER)
		draw_rect(Rect2(r.position.x + 3, my + 3, 40, 7), ink)
		draw_rect(Rect2(r.position.x + 4, my + 4, 38.0 * clampf(mv / full_mv, 0, 1), 5), Color("62d26f") if mv > 1 else Color("4a505a"))
		if mv > full_mv:
			draw_rect(Rect2(r.position.x + 4, my + 4, 38, 1), Color("b48cff"))
		Art.text(self, Data.meters(mv), Vector2(r.get_center().x, my + 21), 8, Color("62d26f") if mv > 1 else Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER)

	func draw_lesson(b: Battle) -> float:
		## The tutorial's lesson card: which lesson, the steps (done ones ticked, the current one lit),
		## a line on what's going on, and how the last try went. Returns the bottom edge.
		var L: Dictionary = b.lesson()
		var ink := Color(0.05, 0.035, 0.03)
		var x: float = hud.LESSON_X
		var y: float = hud.LESSON_Y
		var w: float = hud.LESSON_W
		var G: Array = L.get("guide", [])
		var rows: Array = []  # [text, state: 0 done, 1 now, 2 later, 3 note]
		for k in G.size():
			var st := 0 if k < b.guide_i else (1 if k == b.guide_i else 2)
			var wl: Array = CardView.wrap_text(G[k][0], w - 34, 16)
			for j in wl.size():
				rows.append([wl[j], st, j == 0])
		var note: Array = CardView.wrap_text(str(L.get("note", "")), w - 20, 16) if L.get("note", "") != "" else []
		var why: String = b.lesson_why
		var h := 48.0 + rows.size() * 14 + (note.size() * 13 + 8 if note.size() else 0) + (16.0 if why != "" and why != "retry" else 0.0)
		draw_rect(Rect2(x - 1, y - 1, w + 2, h + 2), ink)
		draw_rect(Rect2(x, y, w, h), Color(0.1, 0.11, 0.13, 0.92))
		draw_rect(Rect2(x, y, w, 2), Color("ffb23e"))
		var n: int = int(b.mission.get("lesson_i", 0))
		var head := "LESSON %d OF %d" % [n + 1, Data.LESSONS.size()]
		Art.text(self, head, Vector2(x + 8, y + 14), 8, Color("ffb23e"))
		Art.text(self, L.title, Vector2(x + 8, y + 28), 8, Color.WHITE)
		# one pip per lesson: done green, this one yellow
		var px0: float = x + 18 + Art.text_width(head, 8)
		for i in Data.LESSONS.size():
			var c := Color("62d26f") if i < n else (Color("ffd23a") if i == n else Color("3a3f46"))
			draw_rect(Rect2(px0 + i * 11, y + 8, 9, 6), ink)
			draw_rect(Rect2(px0 + 1 + i * 11, y + 9, 7, 4), c)
		var tries: int = int(b.mission.get("tries", 0))
		if tries > 0:
			Art.text(self, "TRY %d" % (tries + 1), Vector2(px0, y + 28), 8, Color("ff7a3d"))
		var ry := y + 46
		for r in rows:
			var col := Color("6f7782") if r[1] == 0 else (Color("ffd23a") if r[1] == 1 else Color("9aa2ae"))
			if r[1] == 1:
				draw_rect(Rect2(x + 4, ry - 11, w - 8, 14), Color(1, 0.82, 0.23, 0.10 + 0.06 * sin(b.t / 8.0)))
			if r[2]:
				if r[1] == 0:
					Art.text(self, "OK", Vector2(x + 8, ry), 8, Color("62d26f"))
				elif r[1] == 1:
					Art.text(self, ">", Vector2(x + 10 + (2 if b.t % 30 < 15 else 0), ry), 8, Color("ffd23a"))
			Art.text(self, r[0], Vector2(x + 26, ry), 16, col, HORIZONTAL_ALIGNMENT_LEFT, 2, true)
			ry += 14
		if note.size():
			ry += 4
			draw_rect(Rect2(x + 8, ry - 10, w - 16, 1), Color("3a3f46"))
			for l in note:
				Art.text(self, l, Vector2(x + 10, ry + 2), 16, Color("53d4e2"), HORIZONTAL_ALIGNMENT_LEFT, 2, true)
				ry += 13
			ry += 4
		if why != "" and why != "retry":
			Art.text(self, "LAST TRY: " + Data.LESSON_FAIL.get(why, "AGAIN!").trim_suffix(" AGAIN!") + "  Press T or RETRY any time.", Vector2(x + 10, ry + 2), 8, Color("ff7a3d"))
		return y + h

	func draw_boosts(b: Battle, y: float) -> float:
		## Top left: every power-up and status on the selected soldier (Predator, Berserker, Burning...),
		## with turns left and what it does. Returns the height used so the log moves under it.
		var u: Unit = b.sel
		if u == null or u.dead or u.team != "squad":
			return 0.0
		var rows: Array = []
		for k in u.st:
			if u.st[k] > 0 and Data.STATUS.has(k):
				var S: Dictionary = Data.STATUS[k]
				var left := "%d GRENADE%s" % [u.st[k], "" if u.st[k] == 1 else "S"] if k == "cluster" else ("%d TURN%s" % [u.st[k], "" if u.st[k] == 1 else "S"])
				rows.append([S.name, left, S.text, S.c])
		if rows.is_empty():
			return 0.0
		var ink := Color(0.05, 0.035, 0.03)
		var w := 0.0
		for r in rows:
			w = maxf(w, Art.text_width(r[0] + "  " + r[1], 8) + 8 + Art.text_width(r[2], 16, true))
		# too wide to sit beside the names without running into the PUSH ZONE words: each
		# description drops to its own line under its name instead
		var stack := w + 20 > 520.0
		var row_h := 28.0 if stack else 16.0
		if stack:
			w = 0.0
			for r in rows:
				w = maxf(w, maxf(Art.text_width(r[0] + "  " + r[1], 8), Art.text_width(r[2], 16, true) + 8))
		w = minf(w + 20, 520.0)
		var hgt := 18.0 + rows.size() * row_h
		draw_rect(Rect2(5, y - 1, w + 2, hgt + 2), ink)
		draw_rect(Rect2(6, y, w, hgt), Color(0.1, 0.11, 0.13, 0.92))
		draw_rect(Rect2(6, y, w, 2), Color("b48cff"))
		Art.text(self, "%s: POWER-UPS AND STATUS" % u.def.name, Vector2(12, y + 13), 8, Color("ffd23a"))
		for i in rows.size():
			var r: Array = rows[i]
			var ry := y + 28 + i * row_h
			var head: String = r[0] + "  " + r[1]
			var pulse: float = 0.75 + 0.25 * sin(b.t / 8.0)
			draw_rect(Rect2(12, ry - 9, 4, 10), Color(r[3], pulse))
			Art.text(self, head, Vector2(20, ry), 8, r[3])
			var dp := Vector2(28, ry + 13) if stack else Vector2(28 + Art.text_width(head, 8), ry + 1)
			Art.text(self, r[2], dp, 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
		return hgt + 8

	func foe_behind(b: Battle, r: Rect2) -> bool:
		## A live enemy stands behind this panel: the panel fades so it never hides a target.
		for e in b.units:
			if e.team == "enemy" and not e.dead and not e.gone and r.intersects(Rect2(e.x - b.cam_x - e.w / 2.0, e.y - e.h, e.w, e.h)):
				return true
		return false

	func squad_behind(b: Battle, r: Rect2) -> bool:
		## X10: one of the squad stands behind this panel
		for e in b.squad_alive():
			if r.intersects(Rect2(e.x - b.cam_x - e.w / 2.0, e.y - e.h, e.w, e.h)):
				return true
		return false

	func draw_synergies(b: Battle, y: float) -> float:
		## The squad's switched-on synergies, top right above the bounty board. Hover one for what it
		## does. Returns where the bounty board starts.
		var all_rows: Array = b.synergy_board()
		var rows: Array = all_rows.filter(func(r): return not r.get("quiet", false))
		if rows.is_empty() or b.state == "title":
			return y
		if Run.mission == 0 and not Run.campaign() and not b.inspect:
			return y  # X6: the first level of a run keeps the corner quiet (ALT still shows them)
		var w := 232.0
		var x := 954.0 - w
		var hgt := 22.0 + rows.size() * 14
		var m := get_local_mouse_position()
		var al := 0.2 if hud.targeting and Rect2(x, y, w, hgt).grow(16).has_point(m) else 1.0
		if foe_behind(b, Rect2(x, y, w, hgt)):
			al = minf(al, 0.35)
		draw_rect(Rect2(x - 1, y - 1, w + 2, hgt + 2), Color(0.05, 0.035, 0.03, 0.9 * al))
		draw_rect(Rect2(x, y, w, hgt), Color(0.1, 0.11, 0.13, 0.82 * al))
		draw_rect(Rect2(x, y, w, 2), Color(0.71, 0.55, 1, al))
		Art.text(self, "SYNERGIES", Vector2(x + 6, y + 13), 8, Color("b48cff"), HORIZONTAL_ALIGNMENT_LEFT, 1, false, al)
		Art.text(self, "HOVER", Vector2(x + w - 6, y + 13), 8, Color("6c7480"), HORIZONTAL_ALIGNMENT_RIGHT, 1, false, al)
		if not hud.targeting:
			# P5: a duo pair far from its Overdrive has no row; the header still lists every pair
			var all_text := ". ".join(all_rows.filter(func(r): return r.get("quiet", false)).map(func(r): return r.text))
			Tip.zone(self, Rect2(x, y, w, 18), "SYNERGIES", "Hover a row for what it does." + (" " + all_text if all_text != "" else ""), Color("b48cff"))
		var ry := y + 29
		for r in rows:
			var row := Rect2(x, ry - 11, w, 14)
			var on: bool = not hud.targeting and row.has_point(m)
			if on:
				draw_rect(row, Color(r.c, 0.18))
			Art.text(self, r.name, Vector2(x + 6, ry), 8, r.c if not on else Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1, false, al)
			Art.text(self, r.who, Vector2(x + w - 6, ry), 8, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_RIGHT, 1, false, al)
			if not hud.targeting:
				Tip.zone(self, row, r.name, r.text, r.c)
			ry += 14
		return y + hgt + 6

	func draw_bounties(b: Battle, y: float) -> float:
		## R5: the bounty board stays up in the top right all level. A bounty that can no longer be
		## earned is struck through, a finished one goes green. Hover it for the full conditions.
		## Returns the bottom edge so the kill feed sits under it.
		var rows: Array = b.bounty_board()
		if rows.is_empty() or b.state == "title":
			return y
		var ink := Color(0.05, 0.035, 0.03)
		var w := 232.0
		var x := 954.0 - w
		var m := get_local_mouse_position()
		var open: bool = Rect2(x, y, w, 16 + rows.size() * 14).has_point(m) and not hud.targeting
		var lines: Array = []
		for r in rows:
			lines.append(CardView.wrap_text(r.text, w - 16, 16) if open else [])
		var hgt := 22.0
		for l in lines:
			hgt += 14 + l.size() * 12
		var al := 1.0
		if hud.targeting and Rect2(x, y, w, hgt).grow(16).has_point(m):
			al = 0.2  # aiming at something behind the board: fade it out of the way
		elif not open and foe_behind(b, Rect2(x, y, w, hgt)):
			al = 0.35
		draw_rect(Rect2(x - 1, y - 1, w + 2, hgt + 2), Color(ink, 0.9 * al))
		draw_rect(Rect2(x, y, w, hgt), Color(0.1, 0.11, 0.13, 0.82 * al))
		draw_rect(Rect2(x, y, w, 2), Color(1, 0.82, 0.23, al))
		Art.text(self, "BOUNTY BOARD", Vector2(x + 6, y + 13), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_LEFT, 1, false, al)
		if not open:
			Art.text(self, "HOVER", Vector2(x + w - 6, y + 13), 8, Color("6c7480"), HORIZONTAL_ALIGNMENT_RIGHT, 1, false, al)
		var ry := y + 29
		for i in rows.size():
			var r: Dictionary = rows[i]
			var lost: bool = r.state == "lost"
			var done: bool = r.state == "done"
			var col := Color("6c7480") if lost else (Color("62d26f") if done else Color("e8dcc2"))
			var nm: String = r.name
			Art.text(self, nm, Vector2(x + 6, ry), 8, col, HORIZONTAL_ALIGNMENT_LEFT, 1, false, al)
			var tail: String = "+%d$" % r.pay
			if done:
				tail = "DONE " + tail
			elif r.prog != "" and not lost:
				tail = r.prog + " " + tail
			Art.text(self, tail, Vector2(x + w - 6, ry), 8, Color("6c7480") if lost else (Color("62d26f") if done else Color("ffd23a")), HORIZONTAL_ALIGNMENT_RIGHT, 1, false, al)
			var l: Array = lines[i]
			for k in l.size():
				Art.text(self, l[k], Vector2(x + 12, ry + 12 + k * 12), 16, col.darkened(0.1), HORIZONTAL_ALIGNMENT_LEFT, 1, true, al)
			if lost:
				# struck through: the name, the pay and the conditions under it
				var sx := Art.text_width(nm, 8)
				draw_rect(Rect2(x + 4, ry - 5, sx + 4, 2), Color(0.85, 0.24, 0.17, al))
				var tw := Art.text_width(tail, 8)
				draw_rect(Rect2(x + w - 8 - tw, ry - 5, tw + 4, 2), Color(0.85, 0.24, 0.17, al))
				for k in l.size():
					draw_rect(Rect2(x + 10, ry + 7 + k * 12, Art.text_width(l[k], 16, true) + 4, 1), Color(0.85, 0.24, 0.17, al))
			ry += 14 + l.size() * 12
		return y + hgt

	func _draw() -> void:
		Tip.clear(self)
		var b: Battle = hud.b
		if b == null:
			return
		var ink := Color(0.05, 0.035, 0.03)
		# riveted metal top plate
		draw_rect(Rect2(0, 0, 960, 34), ink)
		draw_rect(Rect2(0, 0, 960, 32), Color("2a2e34"))
		draw_rect(Rect2(0, 0, 960, 2), Color("6c7480"))
		draw_rect(Rect2(0, 30, 960, 2), Color("1a1d22"))
		for x in range(8, 960, 120):
			draw_rect(Rect2(x, 4, 2, 2), Color("9aa2ae"))
			draw_rect(Rect2(x, 26, 2, 2), Color("9aa2ae"))
		var hz: Texture2D = Art.tex.ui_hazard
		for x in range(0, 960, 32):
			draw_texture_rect_region(hz, Rect2(x, 32, 32, 4), Rect2(0, 2, 32, 4))
		Art.text(self, "SCORE", Vector2(14, 14), 8, Color("ffb23e"))
		Art.text(self, str(b.score).pad_zeros(7), Vector2(14, 28), 8, Color.WHITE)
		draw_texture_rect(Art.tex.ic8_coin, Rect2(90, 18, 10, 10), false)
		Art.text(self, "%d" % Run.scrip, Vector2(104, 28), 8, Color("ffd23a"))
		# a campaign op goes by its sector code (S1, M2...), the same one the war map shows
		var code: String = "FINALE" if b.mission.get("finale", false) else "M%d" % (b.mission_idx + 1)
		if Run.campaign() and b.mission.has("op"):
			code = "FORT" if Run.sector(b.mission.op).get("stronghold", false) else str(b.mission.op).to_upper()
		# alert siren bulbs
		var ax := 384.0
		# a long op name (FORT UNDER THE HIVE SHIP) wraps onto the score row instead of running into ALERT
		var tw := ax - 16 - Art.text_width("ALERT", 8) - 150
		var tl: Array = [""]
		for word in ("%s %s" % [code, b.mission.name]).split(" "):
			var t: String = word if tl[-1] == "" else tl[-1] + " " + word
			if Art.text_width(t, 8) > tw and tl[-1] != "":
				tl.append(word)
			else:
				tl[-1] = t
		for i in mini(tl.size(), 2):
			Art.text(self, tl[i], Vector2(150, 14 + i * 12), 8, Color("e8dcc2"))
		Art.text(self, "ALERT", Vector2(ax - 6, 22), 8, Color("ff4d3d") if b.alert >= 10 and b.t % 30 < 15 else Color("e8dcc2"), HORIZONTAL_ALIGNMENT_RIGHT)
		for i in 10:
			var on := i < b.alert
			var key := "ui_bulb_off"
			if on:
				key = "ui_bulb_g" if i < 3 else ("ui_bulb_y" if i < 6 else "ui_bulb_r")
			var flick := on and i == b.alert - 1 and b.stalled() and b.t % 20 < 10
			draw_texture_rect(Art.tex[key], Rect2(ax + i * 20, 6 if not flick else 5, 20, 24), false)
		var info_x := ax + 206
		if b.stalled() and b.state != "title":
			Art.text(self, "STALLED!", Vector2(info_x, 15), 8, Color("ff4d3d") if b.t % 40 < 20 else Color("ff7a3d"))
		if b.radio_t != null and b.state != "title":
			draw_texture_rect(Art.tex.ic8_radio, Rect2(info_x, 18, 10, 10), false)
			Art.text(self, "BACKUP %d" % b.radio_t, Vector2(info_x + 14, 28), 8, Color("ff4d3d") if b.radio_t <= 1 and b.t % 30 < 15 else Color("ffd23a"))
		# wind sock
		var wx := 700.0
		Art.text(self, "WIND", Vector2(wx, 14), 8, Color("e8dcc2"))
		draw_rect(Rect2(wx + 100, 6, 2, 24), Color("9aa2ae"))
		var n := absi(b.wind)
		var dirn := signf(b.wind) if b.wind != 0 else 1.0
		for k in 4:
			var on := k < int(ceil(n / 1.5))
			var flap := sin(b.t / 5.0 + k) * (1.5 if on else 0.5)
			var sx := wx + 101 + dirn * (k * 9) - (9 if dirn < 0 else 0)
			var col := (Color("ff4d3d") if k % 2 == 0 else Color.WHITE) if on else Color("4a505a")
			var hgt := 8.0 - k * 1.2 if on else 3.0
			draw_rect(Rect2(sx, 8 + (8 - hgt) / 2 + flap + (0 if on else 6), 9, hgt), col)
		Art.text(self, str(n) if n else "CALM", Vector2(wx + 150, 28), 8, Color("53d4e2") if n <= 4 else Color("ff7a3d"))
		Art.text(self, "RND", Vector2(912, 14), 8, Color("e8dcc2"))
		Art.text(self, str(b.round_n), Vector2(912, 28), 8, Color.WHITE)
		if b.in_lesson() and not b.lesson().get("live", false) and not b.lesson().get("bar", false):
			# boot camp: score, scrip, alert and wind don't mean anything yet, so the bar just says where you are
			draw_rect(Rect2(0, 2, 960, 28), Color("2a2e34"))
			Art.text(self, "BOOT CAMP", Vector2(14, 20), 8, Color("ffb23e"))
			Art.text(self, "LESSON %d: %s" % [int(b.mission.get("lesson_i", 0)) + 1, b.lesson().title], Vector2(110, 20), 8, Color("e8dcc2"))
			if b.lesson().has("turns"):
				Art.text(self, "TURN %d" % b.round_n, Vector2(940, 20), 8, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		var jl: String = b.camp_ops.job_left()
		# boss bar
		var boss = null
		for u in b.units:
			if b.is_boss(u) and (boss == null or (boss.dead and not u.dead)):
				boss = u
		if boss == null or not b.boss_active:
			for u in b.units:
				if u.type == "queen" and u.active and not u.dead:
					boss = u
		if boss != null and boss.type == "queen":
			var bw := 360.0
			var bx := 480 - bw / 2
			Art.text(self, "BURROW QUEEN" + ("  UNDERGROUND: BLASTS ONLY" if boss.weight == "buried" else "  SURFACED: HIT HER NOW"), Vector2(bx, 52), 8, Color("c47bff") if boss.weight == "buried" else Color("9df25c"))
			draw_rect(Rect2(bx - 2, 56, bw + 4, 12), ink)
			draw_rect(Rect2(bx, 58, bw, 8), Color("2a0d3a"))
			draw_rect(Rect2(bx, 58, bw * boss.hp / float(boss.max_hp), 8), Color("b06ae0"))
		elif boss != null and boss.type == "hiveship" and b.boss_active and not boss.dead:
			var bw := 360.0
			var bx := 480 - bw / 2
			var plated: bool = b.vharr_ai.ship_plated(boss)
			Art.text(self, "HIVE SHIP" + ("  PLATED: SHOOT THE PLATES DOWN, BLAST THE BELLY" if plated else "  HULL EXPOSED"), Vector2(bx, 52), 8, Color("c47bff") if plated else Color("9df25c"))
			draw_rect(Rect2(bx - 2, 56, bw + 4, 12), ink)
			draw_rect(Rect2(bx, 58, bw, 8), Color("2a0d3a"))
			draw_rect(Rect2(bx, 58, bw * boss.hp / float(boss.max_hp), 8), Color("b06ae0"))
		elif boss != null and boss.type != "boss" and b.boss_active and not boss.dead:
			var bw := 360.0
			var bx := 480 - bw / 2
			Art.text(self, b.bosses.boss_name(boss) + "  " + b.bosses.bar_note(boss), Vector2(bx, 52), 8, b.bosses.boss_color(boss))
			draw_rect(Rect2(bx - 2, 56, bw + 4, 12), ink)
			draw_rect(Rect2(bx, 58, bw, 8), Color("3a0d0d"))
			draw_rect(Rect2(bx, 58, bw * boss.hp / float(boss.max_hp), 8), b.bosses.boss_color(boss))
		elif boss != null and b.boss_active and not boss.dead:
			var bw := 360.0
			var bx := 480 - bw / 2
			var bname: String = b.bosses.boss_name(boss)
			if boss.dome > 0:
				Art.text(self, bname + "  DOMED: CRUSH OR MELEE IT", Vector2(bx, 52), 8, Color("9df25c"))
			else:
				Art.text(self, bname + ("  ARMORED: CRUSH IT TO CRACK" if boss.plate > 0 else "  ARMOR CRACKED"), Vector2(bx, 52), 8, Color("9fb4c9") if boss.plate > 0 else Color("ffb23e"))
			draw_rect(Rect2(bx - 2, 56, bw + 4, 12), ink)
			draw_rect(Rect2(bx, 58, bw, 8), Color("3a0d0d"))
			draw_rect(Rect2(bx, 58, bw * boss.hp / float(boss.max_hp), 8), Color("ff4d3d"))
			if boss.plate > 0:
				draw_rect(Rect2(bx, 58, bw * minf(1, boss.plate / float(b.mission.plate)), 2), Color("9fb4c9"))
		if boss != null and b.boss_active and not boss.dead and b.is_boss(boss):
			# X2: a notch at half health, where the boss changes; it lights once it has
			var nx := 480.0
			draw_rect(Rect2(nx - 1, 54, 3, 16), Color("ffd23a") if boss.fl.get("phase2", false) else Color("e8dcc2"))
		# log
		var ly := 52.0 if boss == null or (not b.boss_active and boss.type != "queen") else 84.0
		if jl != "":
			# the op's objective gets its own row, so the log never runs underneath it
			Art.text(self, jl, Vector2(480, ly), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
			ly += 16
		ly += draw_boosts(b, ly - 12)
		# X6: only the two newest lines, and each fades out after about eight seconds (ALT shows all four)
		var first := 0 if b.inspect else maxi(0, b.log_lines.size() - 2)
		for i in range(first, b.log_lines.size()):
			var age: int = b.t - int(b.log_at[i]) if i < b.log_at.size() else 0
			var a := (0.55 + 0.45 * float(i + 1) / b.log_lines.size()) * (1.0 if b.inspect else clampf((540 - age) / 60.0, 0, 1))
			if a <= 0.01:
				continue
			# wrapped short of the push zone label and the bounty board on the right
			var lts: float = preload("res://scripts/settings.gd").text_scale()  # M14: LARGE text
			var lsz := int(round(16 * lts))
			var wl: Array = CardView.wrap_text(b.log_lines[i], 540, lsz)
			for k in wl.size():
				Art.text(self, ("  " if k > 0 else "") + wl[k], Vector2(10, ly + (lsz - 16) * 0.5), lsz, Color(0.91, 0.86, 0.76, a), HORIZONTAL_ALIGNMENT_LEFT, 2, true)
				ly += 14 * lts
		draw_action_panel(b)
		# U1 kill feed, top right: KILLER [HOW] VICTIM, sliding in, with a flashing stamp for the good ones
		var fy := maxf(50.0, draw_bounties(b, draw_synergies(b, draw_lesson(b) + 8 if b.in_lesson() else 40.0)) + 12)
		for f in b.feed:
			var al: float = clampf((480 - f.t) / 40.0, 0, 1)
			var slide: float = maxf(0, 1 - f.t / 8.0) * 160
			var segs := [[f.killer, f.kc], [" [" + f.how + "] ", Color("e8dcc2")], [f.victim, f.vc]]
			var w := 0.0
			for sg in segs:
				w += Art.text_width(sg[0], 8)
			var sw: float = Art.text_width(f.stamp, 8) + 8 if f.stamp != "" else 0.0
			var x0 := 950 - w - sw + slide
			# a long line would run into the PUSH ZONE words: it drops under them
			var pr: Rect2 = b.view.push_rect
			if pr.size.x > 0 and Rect2(950 - w - sw - 6, fy - 10, w + sw + 12, 14).intersects(pr):
				fy = pr.end.y + 12
			draw_rect(Rect2(x0 - 6, fy - 10, w + sw + 12, 14), Color(0.05, 0.035, 0.03, 0.78 * al))
			draw_rect(Rect2(x0 - 6, fy - 10, 3, 14), Color(f.kc, al))
			var x := x0
			for sg in segs:
				Art.text(self, sg[0], Vector2(x, fy), 8, sg[1], HORIZONTAL_ALIGNMENT_LEFT, 2, false, al)
				x += Art.text_width(sg[0], 8)
			if f.stamp != "":
				var hot: bool = f.t < 60 and f.t % 8 < 4
				Art.text(self, f.stamp, Vector2(x + 8, fy), 8, Color("ff4d3d") if hot else Color("ffd23a"), HORIZONTAL_ALIGNMENT_LEFT, 2, false, al)
			fy += 16
		# C6 kill combo meter, top right under the feed
		if b.combo >= 2 and b.state == "player":
			var cx := 940.0
			var cy := maxf(100.0, fy + 14)
			var pulse := 1.0 + 0.1 * sin(b.t / 4.0)
			Art.text(self, "COMBO x%d" % b.combo, Vector2(cx, cy + pulse), 16, Color("ff7a3d") if b.combo < 5 else Color("b48cff"), HORIZONTAL_ALIGNMENT_RIGHT, 2)
			var nxt := "x3: SQUAD +10 ADRENALINE" if b.combo < 3 else ("x5: NEXT CRATE +1 RARITY" if b.combo < 5 else "CRATE BONUS READY")
			Art.text(self, nxt, Vector2(cx, cy + 16), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_RIGHT)
		# hint strip above the hand
		var h: String = hud.hint_text()
		if h != "" and not (b.vpop.size() and b.t - b.vpop.t0 < VehiclePop.DUR):  # P6: the vehicle toast uses this spot
			# a fifth tag (a guest, or the pincer joined up) stacks up past the strip's left end: wrap narrower
			var lines := CardView.wrap_text(h, 600 if b.camp_ops.bar_squad().size() == 5 else 640, 16)
			var hw := 0.0
			for l in lines:
				hw = maxf(hw, Art.text_width(l, 16, true))
			var top := 426.0 - lines.size() * 14
			var strip := Rect2(480 - hw / 2 - 8, top - 2, hw + 16, lines.size() * 14 + 4)
			var hx := 480.0
			if hud.jet_btn.visible:
				# the JET button sits at the strip's left end: slide the strip right so it isn't covered
				var jr := Rect2(hud.jet_btn.position, hud.jet_btn.size)
				if strip.intersects(jr):
					var dx := minf(jr.end.x + 4 - strip.position.x, 952 - strip.end.x)
					if dx > 0:
						strip.position.x += dx
						hx += dx
			# aiming at something behind the strip: fade it nearly away
			var al := 0.2 if hud.targeting and strip.grow(24).has_point(get_local_mouse_position()) else 1.0
			# a hovered card lifts into the strip's spot: get out of its way
			if hud.cards.any(func(cv): return cv.hover):
				al = 0.0
			elif al > 0.35 and (foe_behind(b, strip) or squad_behind(b, strip)):
				al = 0.35  # an enemy in a dip behind the strip stays visible (X10: and so does the squad)
			# K6: a solid plate with an edge, so the words read over grass, rain and the train's wheels
			draw_rect(strip, Color(0.05, 0.035, 0.03, 0.93 * al))
			draw_rect(strip, Color(0.91, 0.86, 0.76, 0.28 * al), false, 1.0)
			for i in lines.size():
				Art.text(self, lines[i], Vector2(hx, top + 11 + i * 14), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 0, true, al)
		if b.state == "enemy":
			var who: String = ("ENEMY: " + Data.ETYPES[b.acting.type].name.to_upper()) if b.acting != null else "ENEMY PHASE"
			Art.text(self, who, Vector2(480, 402), 8, Color("ff4d3d"), HORIZONTAL_ALIGNMENT_CENTER)
		if not b.cine.is_empty():
			draw_cine(b.cine)
		# banner: a stencil plate that slams in from the left
		if b.banners.size():
			var bn: Dictionary = b.banners[0]
			var k := minf(1, bn.t / 8.0)
			var out: float = (bn.dur - bn.t) / 12.0 if bn.t > bn.dur - 12 else 1.0
			var al := clampf(out, 0, 1)
			var hgt := 92.0 if bn.sub != "" else 70.0
			draw_rect(Rect2(0, 170, 960, hgt), Color(0, 0, 0, 0.55 * al))
			draw_rect(Rect2(0, 170, 960, 2), Color(bn.c, 0.8 * al))
			draw_rect(Rect2(0, 170 + hgt - 2, 960, 2), Color(bn.c, 0.8 * al))
			var sz := 32 if Art.text_width(bn.text, 32) < 900 else 16
			Art.text(self, bn.text, Vector2(480 + (1 - k) * -300, 226), sz, bn.c, HORIZONTAL_ALIGNMENT_CENTER, 3, false, al)
			if bn.sub != "":
				Art.text(self, bn.sub, Vector2(480, 252), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 2, false, al)

# ---------------------------------------------------------------- where you can drown
class WaterRail extends Control:
	## The water line (y 500) is hidden behind the hand, the roster and the buttons, so a pit that
	## drops a soldier into it looks like any other pit. Every column where the water (or the
	## lava) is open gets a wavy strip along the top of the HUD, with a DROWN tag on wide runs.
	var hud
	const Y := 466.0
	const LO := 214.0   # the hand spans LO..HI; the roster and the buttons sit outside it
	const HI := 828.0

	func _process(_d: float) -> void:
		queue_redraw()

	var cache_key := ""
	var cache: Array = []

	func open_col(b: Battle, wx: float, sy: float) -> bool:
		## true when nothing solid stands anywhere above the deadly surface in this column,
		## so a soldier who drops or is knocked in here ends up in it
		if wx < 0 or wx >= b.world_w:
			return false
		var y := 0.0 if not b.T.ceiling else 120.0
		while y < sy - 1:
			if b.T.solid(wx, y):
				return false
			y += Battle.CELL
		return true

	func runs(b: Battle) -> Array:
		## [x0, x1] screen spans where the deadly surface is open to the sky
		var lava: bool = b.rules.get("lava", 0.0) > 0
		var sy: float = b.biome_rules.lava_y() if lava else float(Battle.WATER_Y)
		var key := "%d/%d/%d" % [int(b.cam_x), b.T.rev, int(sy)]
		if key == cache_key:
			return cache
		var out: Array = []
		var start := -1.0
		var x := -fposmod(b.cam_x, Battle.CELL)
		while x <= Battle.W:
			var open := open_col(b, b.cam_x + x + 2, sy)
			if open and start < 0:
				start = maxf(0, x)
			elif not open and start >= 0:
				if out.size() and start - out[-1][1] <= 8:
					out[-1][1] = x  # one thin post between two open stretches: one run
				else:
					out.append([start, x])
				start = -1.0
			x += Battle.CELL
		if start >= 0:
			out.append([start, float(Battle.W)])
		cache_key = key
		cache = out
		return out

	func _draw() -> void:
		var b: Battle = hud.b
		if b == null or b.T == null or b.state == "over":
			return
		var lava: bool = b.rules.get("lava", 0.0) > 0
		# only while the line really sits behind the HUD (lava can climb up into view)
		if lava and b.biome_rules.lava_y() < Y - 20:
			return
		var al := 1.0
		if hud.cards.any(func(cv): return cv.hover):
			al = 0.35  # a lifted card is being read: stay out of its way
		var c0: Color = Color("ff5a1e") if lava else Color(b.th.water[1])
		var c1: Color = Color("ffd23a") if lava else c0.lightened(0.45)
		var word := "LAVA" if lava else ("WHEELS" if b.rules.get("train", false) else "DROWN")
		var tagged := false
		for r in runs(b):
			var x0: float = r[0]
			var x1: float = r[1]
			if x1 - x0 < 6:
				continue
			draw_rect(Rect2(x0 - 1, Y - 3, x1 - x0 + 2, 9), Color(0.03, 0.03, 0.05, 0.8 * al))
			var x := x0
			while x < x1:
				# fainter where it crosses the roster tags and the buttons
				var a2 := al * (0.55 if x < LO or x > HI else 1.0)
				var yy := Y + roundf(sin((x + b.cam_x) / 9.0 + b.t / 10.0) * 1.5)
				draw_rect(Rect2(x, yy - 1, minf(4, x1 - x), 3), Color(c0, a2))
				if int((x + b.cam_x) / 4) % 3 == 0:
					draw_rect(Rect2(x, yy - 1, minf(2, x1 - x), 1), Color(c1, a2))
				x += 4
			if minf(x1, HI) - maxf(x0, LO) >= 30:
				tagged = true
		if tagged:
			# Q4: one tag at the strip's left end, above the ENERGY box (and above JET when it shows),
			# so it never sits on the hand and hides a card's PUMPED tab
			var mx: float = maxf(160.0, hud.hand_x0 - 52) + 23.0
			var ty := 397.0 if hud.jet_btn.visible else 427.0
			var bob := 1.0 if b.t % 40 < 20 else 0.0
			var tw := Art.text_width(word, 8) + 8
			draw_rect(Rect2(mx - tw / 2, ty + bob, tw, 11), Color(0.03, 0.03, 0.05, 0.85 * al))
			Art.text(self, word, Vector2(mx, ty + 8 + bob), 8, Color(c1, al), HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- the boarding card
class VehiclePop extends Control:
	## Climbing into (or out of) a vehicle: a small toast just above the hand with what happened,
	## one line on what it means, and a chip for each card that joined or left the driver's hand.
	## P6: it used to be a big panel over the top of the field. Hover it for the full rules.
	var hud
	const DUR := 330
	const CHIP_H := 18.0

	func _process(_d: float) -> void:
		var b: Battle = hud.b
		var p: Dictionary = b.vpop if b != null else {}
		var live: bool = p.size() > 0 and b.t - p.t0 < DUR and b.state != "title"
		if live and p.mode == "in" and (p.u.dead or p.u.gone):
			live = false  # the driver went down: "X IS DRIVING" is no longer true
		if not live:
			if visible:
				Tip.clear(self)
			visible = false
			return
		visible = true
		# fade in and out, and step aside while a card is being aimed
		var age: int = b.t - p.t0
		var a := minf(1.0, age / 8.0) * clampf((DUR - age) / 30.0, 0, 1)
		modulate.a = a * (0.25 if hud.targeting else 1.0)
		if hud.overlay.foe_behind(b, box(p)):
			modulate.a = minf(modulate.a, 0.4)
		queue_redraw()

	func cards_of(p: Dictionary) -> Array:
		return p.added if p.mode == "in" else p.removed

	func short_line(p: Dictionary) -> String:
		var u: Unit = p.u
		match p.mode:
			"in":
				return "VEHICLE HP %d. Its cards come back every turn you drive." % (u.mech.max if u.mech != null else int(Data.VEHICLES[p.type].hp))
			"out":
				return "Back on foot at normal movement."
		return "Patch Job rebuilds the walker." if u.def.key == "gears" else "On foot again. Walk onto a parked vehicle to drive."

	func content(p: Dictionary) -> Array:
		## [title, lines] for the card's text.
		var V: Dictionary = Data.VEHICLES[p.type]
		var u: Unit = p.u
		var nm: String = u.def.name
		var gone := "VEHICLE CARDS REMOVED FROM %s'S HAND." % nm if p.removed.size() else ""
		var out: Array
		match p.mode:
			"in":
				var mx: int = u.mech.max if u.mech != null else int(V.hp)
				out = ["HIJACKED! %s IS DRIVING THE %s" % [nm, V.name], ["VEHICLE HP %d. %s" % [mx, Data.VEHICLE_RULES], "%s. %s" % [Data.vehicle_move(p.type), V.pitch], "CARDS ADDED TO %s'S HAND. THEY COME BACK EVERY TURN YOU DRIVE." % nm]]
			"out":
				out = ["%s IS OUT OF THE %s" % [nm, V.name], ["Back on foot: %s's own HP takes the hits again, at normal movement." % nm, gone]]
			_:
				out = ["%s WRECKED" % V.name, ["%s tumbles out unhurt, now on foot." % nm, "Patch Job rebuilds the walker. Vehicle cards won't play until then." if u.def.key == "gears" else "Walk onto another parked vehicle to drive again.", gone]]
		out[1] = out[1].filter(func(l): return l != "")
		return out

	func chips(p: Dictionary) -> Array:
		## [name, width] for each card chip
		return cards_of(p).map(func(k): return [Data.CARDS[k].name.to_upper(), Art.text_width(Data.CARDS[k].name.to_upper(), 8) + 14])

	func box(p: Dictionary) -> Rect2:
		var tl: Array = content(p)
		var w := maxf(Art.text_width(tl[0], 8) + 40, Art.text_width(short_line(p), 16, true) + 30)
		var cw := 0.0
		for c in chips(p):
			cw += c[1] + 6
		w = minf(maxf(w, cw + 24), 600)
		var h := 46.0 + (CHIP_H + 6 if cw > 0 else 0.0)
		return Rect2(480 - w / 2, 430 - h, w, h)  # over the hint strip's spot, which steps aside

	func _draw() -> void:
		var b: Battle = hud.b
		var p: Dictionary = b.vpop
		Tip.clear(self)
		if p.is_empty():
			return
		var r := box(p)
		var tl: Array = content(p)
		var ink := Color(0.05, 0.035, 0.03)
		var col := Color("ffb23e") if p.mode == "in" else Color("ff7a3d")
		draw_rect(r.grow(2), ink)
		draw_rect(r, Color(0.1, 0.11, 0.13, 0.95))
		draw_rect(Rect2(r.position.x, r.position.y, 3, r.size.y), col)
		var cx := r.get_center().x
		Art.text(self, tl[0], Vector2(cx, r.position.y + 16), 8, col, HORIZONTAL_ALIGNMENT_CENTER, 1)
		Art.text(self, short_line(p), Vector2(cx, r.position.y + 34), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
		var cs: Array = chips(p)
		var tot := 0.0
		for c in cs:
			tot += c[1] + 6
		var x := cx - (tot - 6) / 2.0
		var cy := r.position.y + 44
		for c in cs:
			var cr := Rect2(x, cy, c[1], CHIP_H)
			draw_rect(cr, Color(col, 0.18))
			draw_rect(cr, col, false, 1.0)
			Art.text(self, c[0], Vector2(cr.get_center().x, cy + 13), 8, Color.WHITE if p.mode == "in" else Color("9aa2ae"), HORIZONTAL_ALIGNMENT_CENTER, 1)
			if p.mode != "in":
				draw_line(Vector2(cr.position.x + 4, cy + CHIP_H / 2), Vector2(cr.end.x - 4, cy + CHIP_H / 2), Color("ff7a3d"), 1.0)
			x += c[1] + 6
		Tip.zone(self, r, tl[0], " ".join(tl[1]), col)
