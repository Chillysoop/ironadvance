class_name CardView
extends Control
## A pixel field card. Shows a deck card, a stat boost, an ability, gear or a
## shop service. Emits `pressed` when clicked.

signal pressed

var opt: Dictionary = {}     # {kind: card|stat|perk|gear|service, ...}
var cost := -1
var selected := false
var disabled := false
var supercharged := false
var hand_mode := false       # cards in hand peek up from the bottom edge and rise on hover
var label_top := ""          # small caption above the card (e.g. "TO MOSS'S DECK")
var mini := false            # a small grid card (battle deck viewer): name only, hover-free, no rarity line under it
var price := -1
var sold := false            # shop only: greyed out with a SOLD stamp
var stamp := ""              # a stamp across the card like SOLD (e.g. REMOVED when you leave a vehicle)
var hotkey := ""
var hover := false
var ghost := false           # hand only: a card is armed, so the hand sinks out of the way of the aim
var lift := 0.0
var base_y := 0.0
var chain := ""              # signature chain this card would complete right now (hand only)
var badge := ""              # small purple pill on the top-right corner (e.g. fusion progress "2/3")
var corner := ""             # tiny origin tag at the bottom-left (SHOP, LVL, GUN)
var no_move := false         # hand only: Hop or Drill with no movement left, crossed out
var peek := 0.0              # hand only: how much of the card shows when the next card overlaps it (0 = all)
var cropped := ""            # the full text when the body didn't fit; hovering shows it (outside battle)
var fit_body := false        # O6 (shop): a body that would be cut steps down to a smaller font first
var tip: Control = null
var keys: Array = []          # keyword definitions for the bubbles beside this card while hovered
const KW_INK := Color("1d4f9a")   # keywords in the rules text

const PAPER := Color("e4d6b0")
const PAPER_D := Color("bba57c")
const INK := Color("1c1410")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(func(): hover = true; queue_redraw())
	mouse_exited.connect(func(): hover = false; queue_redraw())

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if disabled:
			Sfx.play("deny")
		else:
			pressed.emit()
		accept_event()

func _process(_d: float) -> void:
	# the cut-off text in full plus a bubble for each keyword, beside the hovered card (hand too)
	var want_tip: bool = hover and (cropped != "" or keys.size() > 0) and not ghost and not compact() and is_visible_in_tree() and Run.meta.get("settings", {}).get("keywords", true)
	if want_tip and tip != null and tip.sig != tip_sig():
		tip.queue_free()
		tip = null
	if want_tip and tip == null:
		tip = CardTip.new()
		tip.text = cropped
		tip.keys = keys
		tip.sig = tip_sig()
		add_child(tip)
	elif not want_tip and tip != null:
		tip.queue_free()
		tip = null
	if tip != null:
		tip.place(get_global_rect())
	if hand_mode:
		# cards you can't pay for sink and grey out so the playable ones stand up
		# a hovered card rises all the way even when you can't play it, so its text can be read
		# M11: a hovered or armed card rises until its whole face is above the bottom edge
		var clear := -(base_y + size.y - 538.0)
		var target := clear if hover or selected else (14.0 if disabled else 0.0)
		# M14: with LARGE text the hovered card also grows a quarter, from its bottom edge
		var ts: float = preload("res://scripts/settings.gd").text_scale() if hover and not ghost else 1.0
		pivot_offset = Vector2(size.x / 2.0, size.y)
		scale = scale.lerp(Vector2(ts, ts), 0.3) if absf(scale.x - ts) > 0.01 else Vector2(ts, ts)
		if ghost:
			target = 0.0 if selected else 30.0
		lift = lerpf(lift, target, 0.3)
		position.y = base_y + roundf(lift)
		# the hovered or armed card draws over its neighbours in a crowded hand
		z_index = 2 if hover or selected else 0
	queue_redraw()

func type_color() -> Color:
	match opt.get("kind", "card"):
		"card":
			var c := Data.card(opt)
			if c.get("od", false) or opt.get("od", false):
				return Color("ffb23e")
			return Data.TYPES[c.type].c
		"stat":
			return Color("9fb4c9")
		"perk":
			return Color("ffd23a")
		"gear":
			return Color("62d26f")
		"item":
			return {"weapon": Color("ff7a3d"), "armor": Color("9fb4c9"), "kit": Color("53d4e2"), "belt": Color("62d26f")}.get(Data.ITEMS[opt.item.id].slot, Color("b48cff"))
	return Color("b48cff")

func tier() -> int:
	match opt.get("kind", "card"):
		"card":
			return Data.tier_of(opt)
		"stat", "gear", "item":
			return opt.get("tier", -1)
	return -1  # C5: abilities have no rarity; their banner says MINOR, MAJOR or CAPSTONE

func draw_rarity(w: float, h: float, t: int, dim: bool) -> void:
	## Rarity frame: colored border and gem, a shine sweep on Epic+, sparks on Legendary.
	var rc := Data.tier_color(t)
	if dim:
		rc = rc.darkened(0.5)
	if t >= 1:
		draw_rect(Rect2(-2, -2, w + 4, h + 2), rc, false, 2.0)
	draw_rect(Rect2(1, h - 6, w - 2, 3), rc)
	var g := Vector2(w - 9, 8)
	draw_colored_polygon(PackedVector2Array([g + Vector2(0, -5), g + Vector2(5, 0), g + Vector2(0, 5), g + Vector2(-5, 0)]), INK)
	draw_colored_polygon(PackedVector2Array([g + Vector2(0, -4), g + Vector2(4, 0), g + Vector2(0, 4), g + Vector2(-4, 0)]), rc)
	draw_rect(Rect2(g.x - 1, g.y - 2, 1, 1), Color(1, 1, 1, 0.8))
	if dim:
		return
	var ms := Time.get_ticks_msec()
	if t >= 3 and t != Data.OD_TIER:
		var k := fmod(ms / 1400.0, 1.6) - 0.3
		var x := k * (w + 40) - 20
		var pts := PackedVector2Array()
		for p in [Vector2(x, 2), Vector2(x + 10, 2), Vector2(x - 10, h - 4), Vector2(x - 20, h - 4)]:
			pts.append(Vector2(clampf(p.x, 1, w - 1), p.y))
		if pts[1].x - pts[0].x > 0.5 or pts[2].x - pts[3].x > 0.5:
			draw_colored_polygon(pts, Color(1, 1, 1, 0.22))
	if t == Data.TIER_MAX:
		for i in 5:
			var ph := fmod(ms / 700.0 + i * 0.37, 1.0)
			var a := sin(ph * PI)
			var px := Terrain.hash2(i, int(ms / 700.0 + i * 0.37)) * w
			var py := Terrain.hash2(i + 7, int(ms / 700.0 + i * 0.37)) * (h - 4)
			draw_rect(Rect2(px - 1, py, 3, 1), Color(1, 0.9, 0.5, a))
			draw_rect(Rect2(px, py - 1, 1, 3), Color(1, 0.9, 0.5, a))

func _draw() -> void:
	var w := size.x
	var h := size.y
	var col := type_color()
	# a priced card you can't buy greys out like an unplayable hand card
	var dim := disabled and (hand_mode or price >= 0 or sold)
	# frame
	draw_rect(Rect2(1, 2, w - 2, h - 2), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(0, 0, w, h - 2), INK)
	var paper := PAPER if not dim else Color("8a8070")
	if opt.get("kind", "card") == "perk":
		paper = Color("efe2b8") if not dim else paper
	draw_rect(Rect2(1, 1, w - 2, h - 4), paper)
	draw_rect(Rect2(1, h - 6, w - 2, 3), PAPER_D)
	for i in 14:
		var px := 4 + int(Terrain.hash2(i, 3) * (w - 8))
		var py := 20 + int(Terrain.hash2(i, 9) * (h - 30))
		draw_rect(Rect2(px, py, 1, 1), PAPER_D)
	# type band
	draw_rect(Rect2(1, 1, w - 2, 14), col.darkened(0.15) if not dim else col.darkened(0.5))
	draw_rect(Rect2(1, 1, w - 2, 2), col.lightened(0.3))
	draw_rect(Rect2(1, 15, w - 2, 1), INK)
	var title := ""
	var name_ := ""
	var stat := ""
	var body := ""
	var kind: String = opt.get("kind", "card")
	match kind:
		"card":
			var c := Data.card(opt)
			title = "OVERDRIVE" if c.get("od", false) else c.type
			name_ = c.name
			stat = Data.stat_line(c)
			body = c.text
			if c.get("mod_names", []).size():
				body = "[%s] %s" % [", ".join(c.mod_names), body]
		"stat":
			title = "STAT BOOST"; name_ = opt.name; body = opt.text
		"perk":
			title = opt.get("title", "ABILITY" if not opt.has("ptier") else Data.PERK_TIER[opt.ptier])
			name_ = opt.name; body = opt.text
		"gear":
			title = "SQUAD GEAR"; name_ = opt.name; body = opt.text
		"item":
			var it: Dictionary = opt.item
			var d: Dictionary = Data.ITEMS[it.id]
			title = Data.SLOT_NAMES[d.slot]
			name_ = d.name
			# plain stats first and "ON X:" triggers last, so a trigger never reads as owning the stats after it
			var sl: Array = Data.stat_lines(Data.item_stats(it))
			stat = "  ".join(sl.filter(func(l): return not l.begins_with("ON ")) + sl.filter(func(l): return l.begins_with("ON ")))
			body = d.text
			if d.has("set"):
				body += (" %s AFFIX: %s" if int(it.tier) >= Data.TIER_MAX else " At Legendary it gains the %s affix: %s") % [Data.SETS[d.set].name.to_upper(), Data.SETS[d.set].text.split(": ", true, 1)[1]]
			var evo := Data.evolve_hint(it.id)
			if evo != "":
				body += " " + evo
		"service":
			title = opt.get("title", "SERVICE"); name_ = opt.name; body = opt.text
	keys = card_keywords(kind, stat, body)
	if mini:
		# too small for the rules: hovering shows them whole, like a cut-off hand card
		cropped = name_ + "\n" + (stat + "\n" if stat != "" else "") + body
	if compact():
		draw_compact(kind, title, name_, dim)
		return
	# the title steps left of the rarity gem, and drops to the small font when even that won't fit
	var ttw := Art.text_width(title, 8)
	if ttw <= w - 28:
		Art.text(self, title, Vector2(minf(w / 2.0, w - 20 - ttw / 2.0), 12), 8, Color.WHITE if not dim else Color("cccccc"), HORIZONTAL_ALIGNMENT_CENTER, 1)
	else:
		Art.text(self, title, Vector2((w - 18) / 2.0, 12), 16, Color.WHITE if not dim else Color("cccccc"), HORIZONTAL_ALIGNMENT_CENTER, 1, true)
	# cost bubble
	if kind == "card":
		var cc := cost if cost >= 0 else int(Data.card(opt).cost)
		draw_circle(Vector2(10, 24), 9, INK)
		draw_circle(Vector2(10, 24), 7, Color("ffd23a") if not dim else Color("8a7a40"))
		Art.text(self, str(cc), Vector2(10, 29), 8, INK, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# vehicle cards wear a VEH tag under the cost: they only play from inside a vehicle
	if kind == "card" and Data.card(opt).get("mech", false):
		draw_rect(Rect2(2, 35, 30, 11), INK)
		draw_rect(Rect2(3, 36, 28, 9), Color("6a7a40") if not dim else Color("4a5030"))
		Art.text(self, "VEH", Vector2(17, 44), 8, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if hotkey != "":
		Art.text(self, hotkey, Vector2(w - 8, 28), 8, Color("6a5a40"), HORIZONTAL_ALIGNMENT_RIGHT, 0)
	# pictogram
	if not mini or h >= 76:
		draw_picto(kind, Vector2(w / 2.0, 44), dim)
	# name
	var y := 70.0
	if mini:
		# the small font, so a two-word name fits inside a grid card
		var nl: Array = []
		for word in name_.split(" "):
			if nl.size() and Art.text_width(nl[-1] + " " + word, 8) <= w - 6:
				nl[-1] += " " + word
			else:
				nl.append(word)
		# under the picture, or in its place on the smallest cards
		y = (63.0 if nl.size() > 1 else 68.0) if h >= 76 else 40.0
		for line in nl:
			Art.text(self, line, Vector2(w / 2.0, y), 8, INK if not dim else Color("4a4030"), HORIZONTAL_ALIGNMENT_CENTER, 0)
			y += 9
		stat = ""
		body = ""
	for line in (wrap_text(name_, w - 10, 16) if not mini else []):
		Art.text(self, line, Vector2(w / 2.0, y), 16, INK if not dim else Color("4a4030"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
		y += 13
	if stat != "":
		draw_rect(Rect2(6, y - 6, w - 12, 1), PAPER_D)
		for sl in (wrap_stat(stat, w - 8) if kind == "card" else wrap_text(stat, w - 8, 16)):
			Art.text(self, sl, Vector2(w / 2.0, y + 6), 16, Color("7a2a14") if not dim else Color("4a4030"), HORIZONTAL_ALIGNMENT_CENTER, 0, true)
			y += 12
		y += 4
	# a long body packs its lines tighter before anything is cut off
	var bl := wrap_text(body, w - 10, 16)
	var bottom := h - (22 if price >= 0 else 8)
	var cut := false
	var lh := 12.0
	var bfs := 16
	var min_lh := 10.0
	if fit_body:
		# O6: the whole rule in a slightly smaller font beats "..." on a card you're about to buy
		min_lh = 11.0
		if bl.size() > 1 and y + (bl.size() - 1) * min_lh > bottom:
			bfs = 14
			bl = wrap_text(body, w - 8, bfs)
			lh = 10.0
			min_lh = 10.0
		# still too long: stop at the last whole sentence that fits; hovering shows the rest
		var room := int(floorf((bottom - y) / min_lh)) + 1
		if bl.size() > room:
			var shown := ""
			for sentence in body.split(". "):
				var t := (shown + " " if shown != "" else "") + sentence.trim_suffix(".") + "."
				if wrap_text(t, w - 8, bfs).size() > room:
					break
				shown = t
			if shown != "":
				bl = wrap_text(shown, w - 8, bfs)
				cut = true
	if bl.size() > 1 and y + (bl.size() - 1) * lh > bottom:
		lh = maxf(min_lh, floorf((bottom - y) / (bl.size() - 1)))
	for i in bl.size():
		if y > bottom:
			cut = true
			break
		var line: String = bl[i]
		if i < bl.size() - 1 and y + lh > bottom:
			line = line.trim_suffix(".") + "..."
			# the dots can push a long last word ("Ricochets...") past the card's edges
			while Art.text_width(line, bfs, true) > w - 6 and line.length() > 4:
				line = line.substr(0, line.length() - 4) + "..."
			cut = true
		draw_rules_line(line, w / 2.0, y + 2, bfs, Color("3a3024") if not dim else Color("4a4030"), KW_INK if not dim else Color("3a4660"))
		y += lh
	if not mini:
		cropped = (name_ + "\n" + (stat + "\n" if stat != "" else "") + body) if cut else ""
	if supercharged and not dim:
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0)
		draw_rect(Rect2(0, 0, w, h - 2), Color(1, 0.48, 0.24, pulse), false, 2.0)
		# D5: the tag sits on a tab above the card, where the next card in a big hand can't hide it
		var py := -18.0 if chain != "" else -4.0
		draw_rect(Rect2(0, py - 10, 48, 12), Color(0.25, 0.1, 0.04, 0.9))
		Art.text(self, "PUMPED", Vector2(4, py), 8, Color("ff7a3d"), HORIZONTAL_ALIGNMENT_LEFT, 1)
	if selected:
		draw_rect(Rect2(-2, -2, w + 4, h + 2), Color("ffd23a"), false, 2.0)
	elif hover and not dim:
		draw_rect(Rect2(-1, -1, w + 2, h), Color(1, 1, 1, 0.8), false, 1.0)
	var t := tier()
	if t >= 0:
		draw_rarity(w, h, t, dim)
		if not hand_mode and not mini and t != Data.OD_TIER:
			Art.text(self, Data.tier_name(t), Vector2(w / 2.0, h + 10), 8, Data.tier_color(t), HORIZONTAL_ALIGNMENT_CENTER, 1)
	if hand_mode and not dim and cost == 0 and kind == "card" and not selected:
		var pulse := 0.35 + 0.25 * sin(Time.get_ticks_msec() / 220.0)
		draw_rect(Rect2(0, 0, w, h - 2), Color(0.38, 0.82, 0.44, pulse), false, 1.0)
	if chain != "" and not dim:
		var cp := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		draw_rect(Rect2(-2, -2, w + 4, h + 2), Color(0.88, 0.69, 1.0, cp), false, 2.0)
		# a long chain name would spill onto the next card: the full name shows on hover
		var tag := chain if hover or Art.text_width(chain, 8) <= w - 4 else "CHAIN!"
		var tw := maxf(w, Art.text_width(tag, 8) + 6)
		draw_rect(Rect2((w - tw) / 2.0, -14, tw, 12), Color(0.2, 0.1, 0.3, 0.9))
		Art.text(self, tag, Vector2(w / 2.0, -4), 8, Color("e0b0ff"), HORIZONTAL_ALIGNMENT_CENTER)
	if price >= 0:
		draw_rect(Rect2(w / 2.0 - 26, h - 16, 52, 16), INK)
		draw_texture_rect(Art.tex.ic8_coin, Rect2(w / 2.0 - 22, h - 12, 8, 8), false)
		Art.text(self, str(price), Vector2(w / 2.0 + 8, h - 4), 8, Color("ffd23a") if not disabled else Color("8a7a40"), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if corner != "":
		Art.text(self, corner, Vector2(1, -3), 8, Color("9aa2ae"), HORIZONTAL_ALIGNMENT_LEFT, 1)
	if badge != "":
		var bw := Art.text_width(badge, 8) + 8
		# sits on the top edge, above the type banner, so it never covers the type or the rarity gem
		draw_rect(Rect2(w - bw + 4, -12, bw, 13), INK)
		draw_rect(Rect2(w - bw + 5, -11, bw - 2, 11), Color("8b63d9"))
		Art.text(self, badge, Vector2(w + 4 - bw / 2.0, -1), 8, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 1)
	if label_top != "":
		Art.text(self, label_top, Vector2(w / 2.0, -6), 8, Color("ffd23a"), HORIZONTAL_ALIGNMENT_CENTER)
	if no_move:
		# a big red X and the reason, so nobody wonders why Hop or Drill won't play
		for k in [-1.0, 0.0, 1.0]:
			draw_line(Vector2(8 + k, 20), Vector2(w - 8 + k, h - 12), Color("c0392b"), 2.0)
			draw_line(Vector2(w - 8 + k, 20), Vector2(8 + k, h - 12), Color("c0392b"), 2.0)
		draw_rect(Rect2(4, 17, w - 8, 15), INK)
		Art.text(self, "NO MOVE LEFT", Vector2(w / 2.0, 28), 8, Color("ff7a5c"), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if sold or stamp != "":
		draw_rect(Rect2(1, 1, w - 2, h - 4), Color(0.08, 0.06, 0.05, 0.55))
		draw_rect(Rect2(8, h / 2.0 - 12, w - 16, 22), INK)
		draw_rect(Rect2(10, h / 2.0 - 10, w - 20, 18), Color("8a3a2a"))
		var st := "SOLD" if sold else stamp
		var fs := 16 if Art.text_width(st, 16) < w - 24 else 8
		Art.text(self, st, Vector2(w / 2.0, h / 2.0 + (4 if fs == 16 else 2)), fs, Color("e4d6b0"), HORIZONTAL_ALIGNMENT_CENTER, 1)
	elif disabled and price >= 0 and hover and Run.scrip < price:
		var sh := "SHORT BY %d" % (price - Run.scrip)
		var sw := Art.text_width(sh, 8) + 10
		draw_rect(Rect2(w / 2.0 - sw / 2.0, h - 30, sw, 13), INK)
		Art.text(self, sh, Vector2(w / 2.0, h - 20), 8, Color("ff7a5c"), HORIZONTAL_ALIGNMENT_CENTER, 0)

func tip_sig() -> String:
	return cropped + "|" + ",".join(keys.map(func(k): return k.name))

func card_keywords(kind: String, stat: String, body: String) -> Array:
	## The terms this card uses, for the hover bubbles: its slot or tag first, then the words in its text.
	var out: Array = []
	match kind:
		"item":
			var sk: Dictionary = Data.SLOT_KEYWORDS.get(Data.slot_group(Data.ITEMS[opt.item.id].slot), {})
			if not sk.is_empty():
				out.append(sk)
		"card":
			var c := Data.card(opt)
			for k in [["veh", c.get("mech", false)], ["overdrive", c.get("od", false) or opt.get("od", false)], ["sidearm", c.get("sidearm", false)],
					["overwatch", c.get("overwatch", false)], ["pierce", c.get("pierce", false)], ["stun", c.get("stun", false)], ["mark", c.get("mark", false)]]:
				if k[1]:
					out.append(Data.keyword(k[0]))
	if supercharged:
		out.append(Data.keyword("pumped"))
	for kw in Data.keywords_in(stat + " / " + body):
		if not out.any(func(o): return o.name == kw.name):
			out.append(kw)
	return out.slice(0, 6)

func draw_rules_line(line: String, cx: float, y: float, fs: int, col: Color, kcol: Color) -> void:
	## One centered line of rules text with its keywords tinted, drawn in pieces so nothing is drawn twice.
	var spans: Array = Data.keyword_spans(line)
	if spans.is_empty():
		Art.text(self, line, Vector2(cx, y), fs, col, HORIZONTAL_ALIGNMENT_CENTER, 0, true)
		return
	var x := roundf(cx - Art.text_width(line, fs, true) / 2.0)
	var at := 0
	for sp in spans:
		if sp[0] > at:
			var pre := line.substr(at, sp[0] - at)
			Art.text(self, pre, Vector2(x, y), fs, col, HORIZONTAL_ALIGNMENT_LEFT, 0, true)
			x += Art.text_width(pre, fs, true)
		var word := line.substr(sp[0], sp[1])
		Art.text(self, word, Vector2(x, y), fs, kcol, HORIZONTAL_ALIGNMENT_LEFT, 0, true)
		draw_rect(Rect2(roundf(x), y + 2, Art.text_width(word, fs, true), 1), Color(kcol, 0.35))
		x += Art.text_width(word, fs, true)
		at = sp[0] + sp[1]
	if at < line.length():
		Art.text(self, line.substr(at), Vector2(x, y), fs, col, HORIZONTAL_ALIGNMENT_LEFT, 0, true)

func compact() -> bool:
	## A crowded hand overlaps its cards; each one shows only its left strip until it's hovered.
	return hand_mode and peek > 0.0 and peek < size.x - 4 and not hover and not selected

func draw_compact(kind: String, title: String, name_: String, dim: bool) -> void:
	## The strip of an overlapped hand card: cost, type and the full name wrapped into the part
	## that shows, so every card in a big hand can be told apart at a glance.
	var pw := peek
	var tw := pw - 6
	var tt := title
	while tt.length() > 1 and Art.text_width(tt, 8) > tw:
		tt = tt.left(tt.length() - 1)
	if kind == "card" and Data.card(opt).get("mech", false):
		tt = "VEH"
	Art.text(self, tt, Vector2(4, 12), 8, Color.WHITE if not dim else Color("cccccc"), HORIZONTAL_ALIGNMENT_LEFT, 1)
	if kind == "card":
		var cc := cost if cost >= 0 else int(Data.card(opt).cost)
		draw_circle(Vector2(10, 24), 9, INK)
		draw_circle(Vector2(10, 24), 7, Color("ffd23a") if not dim else Color("8a7a40"))
		Art.text(self, str(cc), Vector2(10, 29), 8, INK, HORIZONTAL_ALIGNMENT_CENTER, 0)
	if hotkey != "":
		Art.text(self, hotkey, Vector2(pw - 4, 28), 8, Color("6a5a40"), HORIZONTAL_ALIGNMENT_RIGHT, 0)
	var y := 45.0
	for line in wrap_text(name_, tw, 16):
		var ln: String = line
		while ln.length() > 1 and Art.text_width(ln, 16, true) > tw:
			ln = ln.left(ln.length() - 1)
		Art.text(self, ln, Vector2(4, y), 16, INK if not dim else Color("4a4030"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
		y += 12
	if supercharged and not dim:
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0)
		draw_rect(Rect2(0, 0, size.x, size.y - 2), Color(1, 0.48, 0.24, pulse), false, 2.0)
		var pt := "PUMPED" if pw >= 50 else "PMP"
		draw_rect(Rect2(0, -14, minf(pw, 48), 12), Color(0.25, 0.1, 0.04, 0.9))
		Art.text(self, pt, Vector2(4, -4), 8, Color("ff7a3d"), HORIZONTAL_ALIGNMENT_LEFT, 1)
	var t := tier()
	if t >= 0:
		draw_rarity(size.x, size.y, t, dim)
	if not dim and cost == 0 and kind == "card":
		var pulse := 0.35 + 0.25 * sin(Time.get_ticks_msec() / 220.0)
		draw_rect(Rect2(0, 0, size.x, size.y - 2), Color(0.38, 0.82, 0.44, pulse), false, 1.0)
	if chain != "" and not dim:
		var cp := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
		draw_rect(Rect2(-2, -2, size.x + 4, size.y + 2), Color(0.88, 0.69, 1.0, cp), false, 2.0)
	if no_move:
		draw_line(Vector2(4, 18), Vector2(pw - 4, 66), Color("c0392b"), 2.0)
		draw_line(Vector2(pw - 4, 18), Vector2(4, 66), Color("c0392b"), 2.0)

func draw_picto(kind: String, c: Vector2, dim: bool) -> void:
	var mod := Color(1, 1, 1, 0.45 if dim else 1.0)
	var icon := ""
	if kind == "card":
		var cd := Data.card(opt)
		match cd.type:
			"AIM":
				var gun := "sq_moss_gun" if cd.get("pierce", false) else ("sq_hex_gun" if cd.key in ["pistol", "sa_pistol"] else "sq_rook_gun")
				if cd.key in ["hmg", "burst", "mounted"]:
					gun = "en_mg_gun"
				var tx: Texture2D = Art.tex[gun]
				draw_texture_rect(tx, Rect2(c.x - tx.get_width(), c.y - tx.get_height(), tx.get_width() * 2, tx.get_height() * 2), false, mod)
				return
			"ARC":
				draw_rect(Rect2(c.x - 7, c.y - 7, 14, 14), INK)
				draw_rect(Rect2(c.x - 6, c.y - 6, 12, 12), Color("4a6a2a") if not cd.get("smoke", false) else Color("9aa0a8"))
				draw_rect(Rect2(c.x - 2, c.y - 11, 4, 5), INK)
				draw_rect(Rect2(c.x - 4, c.y - 4, 3, 3), Color(1, 1, 1, 0.5))
				return
			"LINE":
				if cd.get("drill", false):
					draw_colored_polygon(PackedVector2Array([Vector2(c.x - 6, c.y - 8), Vector2(c.x + 14, c.y), Vector2(c.x - 6, c.y + 8)]), INK)
					draw_colored_polygon(PackedVector2Array([Vector2(c.x - 5, c.y - 6), Vector2(c.x + 11, c.y), Vector2(c.x - 5, c.y + 6)]), Color("a9b0b6").darkened(0.5 if dim else 0.0))
					for k in 3:
						draw_line(Vector2(c.x - 2 + k * 5, c.y - 5 + k * 1.6), Vector2(c.x + 1 + k * 5, c.y + 5 - k * 1.6), INK, 1.0)
					draw_rect(Rect2(c.x - 15, c.y - 5, 10, 10), INK)
					draw_rect(Rect2(c.x - 14, c.y - 4, 8, 8), Color("ffb23e").darkened(0.5 if dim else 0.0))
					return
				# D6: Hop, jump packs and Girder each get their own icon
				if cd.get("girder", false):
					icon = "ic_girder"
				elif cd.get("hop", false):
					icon = "ic_hop"
				elif cd.get("jump", false):
					icon = "ic_jetpack"
				elif cd.get("grapple", false) or cd.get("rush", false) or cd.get("roll", false):
					icon = "ic_boot" if not cd.get("grapple", false) else "ic_up"
				else:
					draw_rect(Rect2(c.x - 15, c.y - 4, 26, 8), INK)
					draw_rect(Rect2(c.x - 14, c.y - 3, 22, 6), Color("d8d0b8"))
					draw_rect(Rect2(c.x + 6, c.y - 3, 4, 6), Color("ff4d3d"))
					draw_rect(Rect2(c.x - 20, c.y - 2, 6, 4), Color("ffb23e"))
					return
			"MELEE":
				draw_texture_rect_region(Art.tex.slash, Rect2(c.x - 15, c.y - 15, 30, 30), Rect2(20, 0, 20, 20), Color(0.2, 0.15, 0.1, mod.a))
				return
			"ALLY":
				icon = "ic_cross"
			"SELF":
				icon = "ic_shield" if cd.has("armor") else ("ic_flame" if cd.has("adrenal") or cd.get("surge", false) else ("ic_star" if cd.has("rally") or cd.get("overwatch", false) else ("ic_sprint" if cd.has("move") else "ic_boot")))
	else:
		if kind == "item":
			var d: Dictionary = Data.ITEMS[opt.item.id]
			if d.slot == "weapon":
				var sub := CardView.new()
				sub.opt = {"kind": "card", "key": d.cards[0]}
				var tmp := opt
				opt = sub.opt
				draw_picto("card", c, dim)
				opt = tmp
				sub.free()
				return
			icon = {"armor": "ic_shield", "kit": "ic_star", "belt": Data.BELT_ICONS.get(d.get("use", ""), "ic_heart")}.get(d.slot, "ic_card")
		else:
			icon = {"stat": "ic_up", "perk": "ic_star", "gear": "ic_shield", "service": "ic_heart"}.get(kind, "ic_card")
		if opt.has("icon"):
			icon = opt.icon
		if opt.has("soldier"):
			# a barracks soldier: their own figure instead of an icon
			Art.draw_char(self, Art.look_sheet(opt.soldier), "idle", 0, Vector2(c.x, c.y + 14), 1, false, 0, mod.a, 0, false, 0.8)
			return
	if icon != "":
		# 16 px icons draw at 2x; the taller movement icons keep their shape inside the same 32 box
		var tx: Texture2D = Art.tex[icon]
		var k := 32.0 / maxf(tx.get_width(), tx.get_height())
		var sz := Vector2(tx.get_width(), tx.get_height()) * k
		draw_texture_rect(tx, Rect2(c - sz / 2.0, sz), false, mod)

static func wrap_stat(s: String, width: float) -> Array:
	## Like wrap_text, but a number stays on the line with its label ("BOUNCE 1", never "BOUNCE" / "1").
	var groups: Array = []
	for part in s.split("  ", false):
		# a double space already splits stats ("RADIUS 56  3 RNDS"): never pair across it,
		# and a stat that fits stays whole ("3 RNDS", never "3" / "RNDS")
		part = part.strip_edges()
		if Art.text_width(part, 16, true) <= width:
			groups.append(part)
			continue
		var first := true
		for tok in part.split(" ", false):
			var c := tok.substr(0, 1)
			var num := c.is_valid_int() or c in ["+", "-", "x", "%"] and tok.length() > 1
			if num and groups.size() and not first:
				groups[-1] += " " + tok
			else:
				groups.append(tok)
			first = false
	var out: Array = []
	var line := ""
	for g in groups:
		var t: String = g if line == "" else line + " " + g
		if Art.text_width(t, 16, true) > width and line != "":
			out.append(line)
			line = g
		else:
			line = t
	if line != "":
		out.append(line)
	return out

static func wrap_text(s: String, width: float, size: int) -> Array:
	var out: Array = []
	var line := ""
	for word in s.split(" "):
		var t := word if line == "" else line + " " + word
		if Art.text_width(t, size, true) > width and line != "":
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out

class CardTip extends Control:
	## Beside a hovered card: its whole text when the card had to cut it short, then one small bubble
	## per keyword it uses (Slay the Spire style), stacked top to bottom.
	var text := ""
	var keys: Array = []
	var sig := ""
	var boxes: Array = []   # {y, h, title, lines, c}
	const W := 210.0
	const GAP := 6.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_level = true
		z_index = 100
		var y := 0.0
		if text != "":
			var lines: Array = []
			for para in text.split("\n"):
				lines.append_array(CardView.wrap_text(para, W - 16, 16))
			var h := lines.size() * 13 + 14.0
			boxes.append({"y": y, "h": h, "title": "", "lines": lines, "c": Color("ffd23a")})
			y += h + GAP
		for kw in keys:
			var lines := CardView.wrap_text(kw.text, W - 14, 16)
			var h := 22.0 + lines.size() * 12
			boxes.append({"y": y, "h": h, "title": kw.name, "lines": lines, "c": Color("7fb2ff")})
			y += h + GAP
		size = Vector2(W, maxf(1.0, y - GAP))
		var ts: float = preload("res://scripts/settings.gd").text_scale()
		scale = Vector2(ts, ts)  # M14: LARGE text
	func place(card: Rect2) -> void:
		var w := W * scale.x
		var x := card.end.x + 6 if card.end.x + 6 + w <= 956 else card.position.x - 6 - w
		position = Vector2(clampf(x, 4, 956 - w), clampf(card.position.y, 4, maxf(4.0, 536 - size.y * scale.y)))
	func _draw() -> void:
		for b in boxes:
			var r := Rect2(0, b.y, W, b.h)
			draw_rect(r.grow(1), Color(0.05, 0.035, 0.03, 0.96))
			draw_rect(r, Color(0.1, 0.11, 0.13, 0.97))
			draw_rect(Rect2(0, b.y, W, 2), b.c)
			var ly: float = b.y + 16
			if b.title != "":
				Art.text(self, b.title, Vector2(7, b.y + 13), 8, b.c, HORIZONTAL_ALIGNMENT_LEFT, 1)
				ly = b.y + 27
				for i in b.lines.size():
					Art.text(self, b.lines[i], Vector2(7, ly + i * 12), 16, Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
			else:
				for i in b.lines.size():
					Art.text(self, b.lines[i], Vector2(8, ly + i * 13), 16, Color("ffd23a") if i == 0 else Color("e8dcc2"), HORIZONTAL_ALIGNMENT_LEFT, 0, true)
