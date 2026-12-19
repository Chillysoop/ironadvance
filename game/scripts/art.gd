extends Node
## Loads generated sprite sheets and fonts, and knows how to draw a character frame.

const PX := 2.0  # one art pixel = 2 world units

var meta := {}
var lit := {}  # G6: sheet -> CanvasTexture of the sheet plus its Sprite Fusion normal map
var tex := {}
var font: Font      # Press Start 2P, for numbers and stencil labels
var font_b: Font    # VT323, for body text

func _ready() -> void:
	var f := FileAccess.open("res://assets/sprites/meta.json", FileAccess.READ)
	meta = JSON.parse_string(f.get_as_text())
	for k in meta:
		tex[k] = load("res://assets/sprites/%s.png" % k)
		if meta[k].has("gun_pivot"):
			tex[k + "_gun"] = load("res://assets/sprites/%s_gun.png" % k)
			tex[k + "_gun_w"] = load("res://assets/sprites/%s_gun_w.png" % k)
	for n in ["pow", "boss", "boss_barrel", "barrel", "barrel_w", "fuel", "fuel_w", "charge", "charge_w", "sandbags", "crate", "crate_w", "explosion", "muzzle", "puff", "slash", "parachute"]:
		tex[n] = load("res://assets/sprites/%s.png" % n)
	for v in ["hive", "droppod", "vgate", "burrow"]:
		tex["vh_" + v] = load("res://assets/sprites/vh_%s.png" % v)
		tex["vh_" + v + "_w"] = load("res://assets/sprites/vh_%s_w.png" % v)
	for v in ["stormcrow", "railbreaker", "gravemother", "ironjaw", "serpent_head", "serpent_seg", "engine", "drillrig", "magmacrab", "turret_flame", "turret_mortar", "turret_carrier", "rocketship", "dropship", "bastion", "varga"]:
		tex["bs_" + v] = load("res://assets/sprites/bs_%s.png" % v)
		tex["bs_" + v + "_w"] = load("res://assets/sprites/bs_%s_w.png" % v)
	for v in ["walker", "bike", "tank"]:
		for suf in ["", "_sq", "_w"]:
			tex["veh_" + v + suf] = load("res://assets/sprites/veh_%s%s.png" % [v, suf])
	for n in ["panel", "hazard", "card", "tag", "bulb_off", "bulb_g", "bulb_y", "bulb_r"]:
		tex["ui_" + n] = load("res://assets/ui/%s.png" % n)
	for n in ["bolt", "heart", "flame", "coin", "skull", "shield", "radio", "star", "up", "card", "boot", "cross"]:
		tex["ic_" + n] = load("res://assets/ui/ic_%s.png" % n)
		tex["ic8_" + n] = load("res://assets/ui/ic8_%s.png" % n)
	for n in ["hop", "sprint", "jetpack", "girder"]:
		tex["ic_" + n] = load("res://assets/ui/ic_%s.png" % n)
	font = load("res://assets/fonts/PressStart2P.woff")
	font_b = load("res://assets/fonts/VT323.woff")
	for fo in [font, font_b]:
		fo.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		fo.hinting = TextServer.HINTING_NONE
		fo.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

# ---------------------------------------------------------------- U3 soldier looks
# The class palettes the squad sheets were drawn with (tools/gen_art.py SQUAD_PAL): headgear h/H/j,
# shirt u/U/v, pants p/P/q. A soldier's look swaps them for one of the sets below, light to dark.
const SQUAD_PAL := {
	"moss": {"hat": ["9cb04c", "748a34", "4c5c20"], "shirt": ["8c9c5c", "6a7a40", "46522a"], "pants": ["7a7a4c", "5c5c34", "3c3c22"]},
	"hex": {"hat": ["f4f2ea", "cccac0", "8c8a84"], "shirt": ["4ca0a0", "2f7a7a", "1e5050"], "pants": ["3c6a6a", "2a4e4e", "1a3434"]},
	"vee": {"hat": ["ff5a40", "d63a2a", "8c2418"], "shirt": ["c89c5c", "a07a40", "6a5028"], "pants": ["6a5a3a", "4e4228", "322a18"]},
	"rook": {"hat": ["6c9cf0", "3c6ad0", "22408c"], "shirt": ["6a8c4c", "4c6a34", "30461e"], "pants": ["5a6a40", "42502c", "2a321a"]},
	"bolt": {"hat": ["ffc23a", "e09a1c", "8a5a10"], "shirt": ["4a5a78", "36425a", "222a3a"], "pants": ["5a5048", "423a34", "2a2420"]},
	"gears": {"hat": ["ff9a3a", "d6741c", "8a4410"], "shirt": ["6a6e76", "4e5258", "30333a"], "pants": ["4a4038", "36302a", "221e1a"]},
	"track": {"hat": ["8a5a34", "6a4224", "3e2614"], "shirt": ["b8a87c", "94845a", "625638"], "pants": ["4a5a3a", "36442a", "222c1a"]},
	"finch": {"hat": ["7fd0e8", "4aa0c0", "276880"], "shirt": ["d8c08a", "b09a62", "7a6a40"], "pants": ["6a6e76", "4e5258", "30333a"]},
	"kage": {"hat": ["3a3a3a", "262626", "121212"], "shirt": ["4a4650", "34303a", "201c24"], "pants": ["3a3a3a", "262626", "121212"]},
	"volta": {"hat": ["a07ad8", "7a54b4", "4a3078"], "shirt": ["e8e6dc", "c0beb4", "84827a"], "pants": ["4a4a5a", "34343e", "202028"]},
	"brass": {"hat": ["d84a3a", "a8322a", "6a1e18"], "shirt": ["8a8a5a", "6a6a40", "46462a"], "pants": ["5a5a3e", "42422c", "2a2a1a"]},
	"sable": {"hat": ["7ee0a0", "4cb478", "2a7a4c"], "shirt": ["6a3e90", "4e2a6e", "301a46"], "pants": ["3e3448", "2c2434", "1c1622"]},
}
const LOOK_HEADS := ["helmet", "boonie", "bandana", "beret", "hardhat", "shades"]
const LOOK_COLORS := [
	["9cb04c", "748a34", "4c5c20"],  # olive
	["d8c08a", "b09a62", "7a6a40"],  # desert tan
	["5a5e66", "3e4248", "24272c"],  # gunmetal
	["e05a48", "b03a2e", "6e2018"],  # red
	["5a7ac8", "3a56a0", "22346a"],  # navy
	["f0ece0", "c8c4b8", "8a8780"],  # white
	["ff9a3a", "d6741c", "8a4410"],  # orange
	["8a5ab4", "6a3e90", "40245a"],  # purple
	["3a3a3a", "262626", "121212"],  # black
	["4cb0a0", "2f8a7a", "1e5a50"],  # teal
]
const LOOK_NAMES := ["OLIVE", "TAN", "GUNMETAL", "RED", "NAVY", "WHITE", "ORANGE", "PURPLE", "BLACK", "TEAL"]

func base_head(cls: String) -> String:
	return {"moss": "boonie", "hex": "medic", "vee": "bandana", "rook": "shades", "bolt": "hardhat", "track": "cap", "gears": "goggles", "finch": "bandana", "kage": "bandana", "volta": "helmet", "brass": "beret", "sable": "shades"}.get(cls, "helmet")

func look_sheet(s: Dictionary) -> String:
	## The sheet key for a soldier record, built (and cached) the first time a look needs it.
	var cls: String = s.key
	var lk: Dictionary = s.get("look", {})
	var head: String = lk.get("head", "")
	var base := "sq_" + cls if head == "" or head == base_head(cls) else "sq_%s_%s" % [cls, head]
	if not meta.has(base):
		base = "sq_" + cls
	var parts := []
	for part in ["hat", "shirt", "pants"]:
		parts.append(int(lk.get(part, -1)))
	if parts.all(func(v): return v < 0):
		return base
	var key := "%s|%d|%d|%d" % [base, parts[0], parts[1], parts[2]]
	if tex.has(key):
		return key
	var swap := {}
	var pal: Dictionary = SQUAD_PAL.get(cls, SQUAD_PAL.moss)
	for i in 3:
		if parts[i] < 0:
			continue
		var src: Array = pal[["hat", "shirt", "pants"][i]]
		var dst: Array = LOOK_COLORS[parts[i] % LOOK_COLORS.size()]
		for k in 3:
			swap[Color(src[k]).to_rgba32()] = Color(dst[k])
	tex[key] = recolor(tex[base], swap)
	tex[key + "_gun"] = recolor(tex[base + "_gun"], swap)
	tex[key + "_gun_w"] = tex[base + "_gun_w"]
	meta[key] = meta[base]
	return key

func recolor(t: Texture2D, swap: Dictionary) -> Texture2D:
	var img := t.get_image()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0:
				var k := Color(c.r, c.g, c.b, 1.0).to_rgba32()
				if swap.has(k):
					img.set_pixel(x, y, swap[k])
	return ImageTexture.create_from_image(img)

func random_look() -> Dictionary:
	return {"head": LOOK_HEADS[randi() % LOOK_HEADS.size()], "hat": randi() % LOOK_COLORS.size(), "shirt": randi() % LOOK_COLORS.size(), "pants": randi() % LOOK_COLORS.size()}

func anim_info(sheet: String, anim: String) -> Dictionary:
	return meta[sheet].anims.get(anim, meta[sheet].anims.idle)

var big_heads := false  # D3 BIG HEADS: set by the world view while it draws a battle

func draw_char(ci: CanvasItem, sheet: String, anim: String, frame: int, pos: Vector2, face: int, white := false, rot := 0.0, alpha := 1.0, gun_angle := 0.0, show_gun := true, scale := 1.0, tint := Color.WHITE) -> void:
	## Draws a body frame anchored at the feet, plus the arm+gun layer rotated to gun_angle
	## (radians, measured in the facing direction: 0 = straight ahead, negative = up).
	var m: Dictionary = meta[sheet]
	var info: Dictionary = m.anims.get(anim, m.anims.idle)
	var n: int = info.n
	var fi: int = frame % n
	var fw: int = m.frame[0]
	var fh: int = m.frame[1]
	var row: int = info.row + (m.flash_row_offset if white else 0)
	var src := Rect2(fi * fw, row * fh, fw, fh)
	var ax: float = m.anchor[0]
	var ay: float = m.anchor[1]
	var s := PX * scale
	ci.draw_set_transform(pos, rot, Vector2(s * face, s))
	var mod := Color(tint.r, tint.g, tint.b, alpha)
	ci.draw_texture_rect_region(lit_tex(sheet), Rect2(-ax, -ay, fw, fh), src, mod)
	if big_heads and info.has("shoulder"):
		# the rows above the shoulders again, 1.8x, growing up and out from the neck
		var hy: float = info.shoulder[fi][1] - 2
		if hy > 2:
			var k := 1.8
			var neck: float = -ay + hy
			ci.draw_texture_rect_region(tex[sheet], Rect2(-ax * k, neck - hy * k, fw * k, hy * k), Rect2(src.position, Vector2(fw, hy)), mod)
	if show_gun and info.gun[fi] and m.has("gun_pivot"):
		var sh: Array = info.shoulder[fi]
		var gp: Array = m.gun_pivot
		var gt: Texture2D = tex[sheet + ("_gun_w" if white else "_gun")]
		var shoulder := Vector2(sh[0] - ax, sh[1] - ay)
		# draw in the unit's local (already mirrored) space, rotate around the shoulder
		var xf := Transform2D(rot, Vector2(s * face, s), 0.0, pos)
		xf = xf * Transform2D(gun_angle, shoulder)
		ci.draw_set_transform_matrix(xf)
		ci.draw_texture_rect(gt, Rect2(-gp[0], -gp[1], gt.get_width(), gt.get_height()), false, mod)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

func lit_tex(sheet: String) -> Texture2D:
	## The sheet with its normal map (gen_art.py sf_normals) so 2D lights shade it; a recoloured look
	## sheet ("base|hat|shirt|pants") borrows its base's map. Sheets without one draw flat.
	if lit.has(sheet):
		return lit[sheet]
	var t: Texture2D = tex[sheet]
	var p := "res://assets/sprites/%s_n.png" % sheet.split("|")[0]
	if ResourceLoader.exists(p):
		var ct := CanvasTexture.new()
		ct.diffuse_texture = t
		ct.normal_texture = load(p)
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		t = ct
	lit[sheet] = t
	return t

func muzzle_offset(sheet: String, anim: String, frame: int, gun_angle: float) -> Vector2:
	## Muzzle position relative to the feet, in world units, for a unit facing right.
	var m: Dictionary = meta[sheet]
	if not m.has("gun_pivot"):
		return Vector2(14, -20)
	var info: Dictionary = m.anims.get(anim, m.anims.idle)
	var fi: int = frame % int(info.n)
	var sh: Array = info.shoulder[fi]
	var gt: Texture2D = tex[sheet + "_gun"]
	var gp: Array = m.gun_pivot
	var tip := Vector2(gt.get_width() - gp[0] - 1, 0).rotated(gun_angle)
	return (Vector2(sh[0] - m.anchor[0], sh[1] - m.anchor[1]) + tip) * PX

var _coin_re: RegEx = null

func coin_text(s: String) -> String:
	## C6: scrip prices are written "60$" in code; on screen the $ becomes the coin icon, in front.
	if not s.contains("$"):
		return s
	if _coin_re == null:
		_coin_re = RegEx.new()
		_coin_re.compile("(\\d+)\\$")
	var out := ""
	var at := 0
	for m in _coin_re.search_all(s):
		out += s.substr(at, m.get_start() - at) + "$" + m.get_string(1)
		at = m.get_end()
	return out + s.substr(at)

func coin_w(size: int) -> float:
	return (8.0 if size <= 8 else 12.0) + 2.0

func text(ci: CanvasItem, s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 2, body := false, alpha := 1.0) -> void:
	## Pixel text with a hard dark outline and drop shadow, Metal Slug HUD style.
	var fo: Font = font_b if body else font
	if s.contains("$"):
		# C6: draw each $ as the scrip coin
		s = coin_text(s)
		var parts := s.split("$")
		var tw := text_width(s, size, body)
		var cx := pos.x - (tw / 2.0 if align == HORIZONTAL_ALIGNMENT_CENTER else (tw if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0))
		var cs := coin_w(size) - 2.0
		for i in parts.size():
			if i > 0:
				ci.draw_texture_rect(tex.ic8_coin, Rect2(round(cx), round(pos.y - cs + (0.0 if size <= 8 else 1.0)), cs, cs), false, Color(1, 1, 1, alpha))
				cx += coin_w(size)
			if parts[i] != "":
				text(ci, parts[i], Vector2(cx, pos.y), size, col, HORIZONTAL_ALIGNMENT_LEFT, outline, body, alpha)
				cx += fo.get_string_size(parts[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		return
	var w := fo.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w / 2.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	var p := Vector2(round(x), round(pos.y))
	var dark := Color(0.05, 0.03, 0.02, alpha)
	if outline > 0:
		ci.draw_string_outline(fo, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline + 1, dark)
		ci.draw_string_outline(fo, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, dark)
	ci.draw_string(fo, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(col, col.a * alpha))

func text_width(s: String, size: int, body := false) -> float:
	if s.contains("$"):
		var n := s.count("$")
		return (font_b if body else font).get_string_size(s.replace("$", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + n * coin_w(size)
	return (font_b if body else font).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

func draw_tags(ci: CanvasItem, pos: Vector2, n: int, sc := 1.0, total := -1) -> void:
	## Dog tags left: bright for each tag still worn, dark for each one spent.
	for i in (Data.DOG_TAGS if total < 0 else total):
		var p := pos + Vector2(i * 7 * sc, 0)
		ci.draw_rect(Rect2(p, Vector2(6, 8) * sc), Color(0.05, 0.035, 0.03))
		ci.draw_rect(Rect2(p + Vector2(1, 1) * sc, Vector2(4, 6) * sc), Color("d8dde4") if i < n else Color("3b3f45"))
		ci.draw_rect(Rect2(p + Vector2(2, 2) * sc, Vector2(2, 1) * sc), Color(0.05, 0.035, 0.03) if i < n else Color("2a2e34"))

func draw_gate(ci: CanvasItem, c: Vector2, r: float, t: int, chev := 0, open := 0.0, alpha := 1.0, spin := 0.0, burst := 0.0) -> void:
	## The captured Jackal gate: a steel ring on a plinth, nine chevrons that lock one by one
	## while the glyph track spins, and a rippling blue horizon once it opens.
	var a := alpha
	var dark := Color(0.05, 0.035, 0.03, a)
	# plinth
	ci.draw_rect(Rect2(c.x - r * 0.7, c.y + r - 2, r * 1.4, 10), dark)
	ci.draw_rect(Rect2(c.x - r * 0.7 + 2, c.y + r, r * 1.4 - 4, 6), Color(0.35, 0.37, 0.4, a))
	ci.draw_rect(Rect2(c.x - r * 0.5, c.y + r + 6, r, 6), Color(0.27, 0.28, 0.31, a))
	# horizon
	if open > 0.0:
		var hr := (r - 7) * open
		ci.draw_circle(c, hr, Color(0.12, 0.38, 0.72, a * 0.95))
		for k in 4:
			var rr := hr * (0.2 + 0.24 * k + 0.05 * sin(t / 9.0 + k * 1.7))
			ci.draw_arc(c, rr, 0, TAU, 40, Color(0.56, 0.9, 1.0, a * (0.55 - k * 0.1)), 2.0)
		for k in 10:
			var ang := k * 2.4 + t / 30.0
			var d := hr * (0.3 + 0.6 * fposmod(k * 0.37 + t / 70.0, 1.0))
			ci.draw_rect(Rect2(c.x + cos(ang) * d, c.y + sin(ang) * d, 2, 2), Color(0.85, 0.98, 1.0, a * 0.8))
	if burst > 0.0:
		ci.draw_circle(c, (r - 7) * (1.0 + burst * 0.7), Color(0.6, 0.92, 1.0, a * burst * 0.55))
	# ring: dark rim, steel body, glyph track
	ci.draw_arc(c, r, 0, TAU, 56, dark, 14.0)
	ci.draw_arc(c, r, 0, TAU, 56, Color(0.42, 0.45, 0.5, a), 10.0)
	ci.draw_arc(c, r - 3, 0, TAU, 56, Color(0.3, 0.32, 0.36, a), 3.0)
	for k in 36:
		var ang := spin + k * TAU / 36.0
		var p := c + Vector2(cos(ang), sin(ang)) * (r - 1)
		ci.draw_rect(Rect2(p.x - 1, p.y - 1, 2, 2), Color(0.62, 0.66, 0.72, a))
	# chevrons, locked from the top clockwise
	for k in 9:
		var ang := -PI / 2 + k * TAU / 9.0
		var p := c + Vector2(cos(ang), sin(ang)) * (r + 4)
		var lit := k < chev
		ci.draw_rect(Rect2(p.x - 4, p.y - 4, 8, 8), dark)
		ci.draw_rect(Rect2(p.x - 3, p.y - 3, 6, 6), Color(1.0, 0.48, 0.24, a) if lit else Color(0.36, 0.24, 0.18, a))
		if lit:
			ci.draw_rect(Rect2(p.x - 1, p.y - 1, 2, 2), Color(1.0, 0.9, 0.6, a))
