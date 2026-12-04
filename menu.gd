extends Control
## Startmenü / Login: Name, Figur, Passwort - dann geht es auf den Server.
## Alles wird per Code gebaut (kein Editor nötig).

const ACCENT := Color("e29a4d")
const ACCENT_DARK := Color(0.82, 0.44, 0.1)
const PANEL_BG := Color(0.04, 0.055, 0.07, 0.84)
const FIELD_BG := Color(0.0, 0.0, 0.0, 0.38)
const TEXT_DIM := Color("5d6159")
const ERR := Color("d9533f")
const OKC := Color("4aa35a")

const ROLES := {"Marian": "Feuer", "Steffen": "Koch", "Julian": "Vape"}
const ORDER := ["Marian", "Steffen", "Julian"]
const PERKS := {
	"Marian": ["+20 % Hechte", "Feuer brennt länger", "Feuerstahl schwerer"],
	"Steffen": ["Kocht schneller", "Rührt besser", "Verträgt Jack-Cola"],
	"Julian": ["Hat eine Vape (Q)", "Joint: ihm wird kalt"],
}
const PERK_H := 72.0

var name_edit: LineEdit
var pw_edit: LineEdit
var show_btn: Button
var code_edit: LineEdit = null
var host_btn: Button = null
var server_box: VBoxContainer = null
var _prefill_code: String = ""
var join_btn: Button
var solo_btn: Button
var status: Label
var server_dot: Label
var cards: Array = []
var selected: int = 0
var _busy: bool = false
var _server_ready: bool = not OS.has_feature("web")
var _adv_edit: LineEdit = null
var _check: HTTPRequest = null
var _music: AudioStreamPlayer = null
var _music_btn: Button = null
var _music_on: bool = true
var _web_music: bool = false
const MUSIC_DB := -9.0


# ---------------------------------------------------------------------------
# Hintergrund: Abendstimmung mit Bergen, Wald und Lagerfeuer
# ---------------------------------------------------------------------------
class Backdrop:
	extends Control
	var t: float = 0.0
	var stars: Array = []
	var layers: Array = []
	var trees: Array = []
	var embers: Array = []
	var fish: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		for i in 90:
			stars.append([rng.randf(), rng.randf() * 0.5, rng.randf() * TAU, rng.randf_range(0.8, 2.0)])
		var specs := [[0.46, 0.2, Color(0.30, 0.22, 0.40)], [0.55, 0.16, Color(0.17, 0.15, 0.28)], [0.66, 0.12, Color(0.08, 0.10, 0.16)]]
		for sp in specs:
			var pts: Array = []
			var n := 16
			for i in n + 1:
				pts.append(Vector2(float(i) / n, sp[0] - rng.randf() * sp[1] * (1.0 if i % 2 == 0 else 0.45)))
			layers.append({"pts": pts, "col": sp[2]})
		var x := -0.02
		while x < 1.04:
			trees.append([x, rng.randf_range(0.07, 0.16), rng.randf_range(0.8, 1.2)])
			x += rng.randf_range(0.018, 0.04)
		for i in 7:
			fish.append([rng.randf_range(0.27, 0.45), rng.randf_range(0.79, 0.95), rng.randf_range(0.022, 0.04), rng.randf_range(0.012, 0.03) * (1.0 if i % 2 == 0 else -1.0), rng.randf() * TAU, Color(0.05, 0.08, 0.11).lerp(Color(0.5, 0.28, 0.2), rng.randf() * 0.4)])
		for i in 26:
			embers.append([rng.randf(), rng.randf(), rng.randf_range(0.04, 0.12), rng.randf_range(-0.03, 0.03)])

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# Himmel
		var top := Color(0.05, 0.07, 0.17)
		var mid := Color(0.42, 0.22, 0.38)
		var low := Color(0.98, 0.58, 0.30)
		var strips := 48
		var hy := h * 0.72
		for i in strips:
			var f := float(i) / (strips - 1)
			var c := top.lerp(mid, clampf(f * 1.7, 0.0, 1.0)) if f < 0.59 else mid.lerp(low, (f - 0.59) / 0.41)
			draw_rect(Rect2(0, hy * float(i) / strips, w, hy / strips + 1.0), c)
		for s in stars:
			var a: float = 0.35 + 0.35 * sin(t * s[3] + float(s[2]))
			draw_circle(Vector2(s[0] * w, s[1] * h), 1.3, Color(1, 1, 1, a * (1.0 - float(s[1]) * 1.4)))
		# Sonne mit Schein
		var sun := Vector2(w * 0.3, h * 0.6)
		for i in 8:
			draw_circle(sun, h * (0.07 + 0.035 * i), Color(1.0, 0.7, 0.35, 0.05))
		draw_circle(sun, h * 0.065, Color(1.0, 0.86, 0.6))
		# Berge
		for l in layers:
			var poly := PackedVector2Array()
			for p in l["pts"]:
				poly.append(Vector2(p.x * w, p.y * h))
			poly.append(Vector2(w, h))
			poly.append(Vector2(0, h))
			draw_colored_polygon(poly, l["col"])
		# See mit Fischen (Lichtung zwischen Lagerfeuer und Login-Karte)
		_draw_lake(w, h)
		# Wald
		var tc := Color(0.025, 0.04, 0.05)
		for tr in trees:
			if tr[0] > LAKE_X0 and tr[0] < LAKE_X1:
				continue
			var bx: float = tr[0] * w
			var th: float = tr[1] * h * tr[2]
			var by := h * 1.01
			for k in 3:
				var ww := th * (0.36 - 0.07 * k)
				var y0 := by - th * (0.18 + 0.27 * k)
				draw_colored_polygon(PackedVector2Array([Vector2(bx - ww, y0), Vector2(bx + ww, y0), Vector2(bx, y0 - th * 0.42)]), tc)
		draw_rect(Rect2(0, h * 0.965, w * LAKE_X0, h * 0.04), tc)
		draw_rect(Rect2(w * LAKE_X1, h * 0.965, w * (1.0 - LAKE_X1), h * 0.04), tc)
		# Lagerfeuer
		var fp := Vector2(w * 0.17, h * 0.93)
		var fl := 1.0 + 0.12 * sin(t * 11.0) + 0.08 * sin(t * 17.3)
		for i in 6:
			draw_circle(fp, h * (0.03 + 0.03 * i) * fl, Color(1.0, 0.5, 0.15, 0.06))
		draw_colored_polygon(PackedVector2Array([fp + Vector2(-9, 0), fp + Vector2(9, 0), fp + Vector2(0, -26 * fl)]), Color(1.0, 0.55, 0.12))
		draw_colored_polygon(PackedVector2Array([fp + Vector2(-5, 0), fp + Vector2(5, 0), fp + Vector2(0, -15 * fl)]), Color(1.0, 0.88, 0.4))
		for e in embers:
			var ph: float = fmod(t * float(e[2]) + float(e[1]), 1.0)
			var ep := fp + Vector2(sin(ph * 6.0 + float(e[0]) * 9.0) * 22.0 + float(e[3]) * ph * 300.0, -ph * h * 0.38 - 20.0)
			draw_circle(ep, 1.8 * (1.0 - ph) + 0.4, Color(1.0, 0.7, 0.3, 0.9 * (1.0 - ph)))

	const LAKE_X0 := 0.26      # Lichtung im Wald (Wasser sichtbar)
	const LAKE_X1 := 0.66
	const FISH_X1 := 0.455     # rechts davon liegt die Login-Karte

	func _fish_shape(c: Vector2, len: float, dir: float, col: Color, wig: float) -> void:
		# Fisch von der Seite: Körper-Polygon + Schwanzflosse (dir = +1 nach rechts)
		var pts := PackedVector2Array()
		for i in 13:
			var a := TAU * float(i) / 13.0
			pts.append(c + Vector2(cos(a) * len * 0.5 * dir, sin(a) * len * 0.17))
		draw_colored_polygon(pts, col)
		var tx := c.x - dir * len * 0.46
		var tw := sin(wig) * len * 0.09
		draw_colored_polygon(PackedVector2Array([Vector2(tx, c.y), Vector2(tx - dir * len * 0.26, c.y - len * 0.2 + tw), Vector2(tx - dir * len * 0.2, c.y + tw), Vector2(tx - dir * len * 0.26, c.y + len * 0.2 + tw)]), col)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-dir * len * 0.05, -len * 0.15), c + Vector2(dir * len * 0.1, -len * 0.3), c + Vector2(dir * len * 0.2, -len * 0.14)]), col)

	func _draw_lake(w: float, h: float) -> void:
		var x0 := 0.0
		var x1 := w
		var top := h * 0.745
		var strips := 14
		for i in strips:
			var f := float(i) / (strips - 1)
			var c := Color(0.85, 0.5, 0.4).lerp(Color(0.07, 0.12, 0.2), clampf(f * 1.3, 0.0, 1.0))
			draw_rect(Rect2(x0, top + (h - top) * float(i) / strips, x1 - x0, (h - top) / strips + 1.0), c)
		# Glitzern der Sonne
		for i in 9:
			var gy := top + (h - top) * (0.06 + 0.09 * i)
			var gw := h * (0.05 - 0.003 * i) * (1.0 + 0.35 * sin(t * 1.3 + i))
			var gx := w * 0.3 + sin(t * 0.7 + i * 1.7) * 6.0
			draw_line(Vector2(gx - gw, gy), Vector2(gx + gw, gy), Color(1.0, 0.85, 0.55, 0.55 - 0.04 * i), 2.0)
		# Schwimmende Fische (dunkle Silhouetten unter der Oberfläche)
		for f in fish:
			var sp: float = f[3]
			var span := (FISH_X1 - LAKE_X0 - 0.05)
			var fx: float = LAKE_X0 + 0.03 + fposmod(float(f[0]) - LAKE_X0 + sp * t * 0.5, span)
			var dir := 1.0 if sp > 0.0 else -1.0
			var fy: float = float(f[1]) * h + sin(t * 0.9 + float(f[4])) * 4.0
			var col: Color = f[5]
			col.a = 0.8
			_fish_shape(Vector2(fx * w, fy), float(f[2]) * w * 1.6, dir, col, t * 7.0 + float(f[4]))
		# Springende Fische mit Ringen
		for k in 3:
			var period := 5.5 + k * 1.7
			var ph := fmod(t + k * 2.3, period) / period
			var jx := w * (0.31 + 0.065 * k)
			var surf := top + (h - top) * (0.2 + 0.06 * k)
			if ph < 0.16:
				var q := ph / 0.16
				var pos := Vector2(jx + (q - 0.5) * w * 0.05, surf - sin(q * PI) * h * (0.11 + 0.02 * k))
				var vel := Vector2(w * 0.05, -cos(q * PI) * h * 0.11 * PI)
				draw_set_transform(pos, vel.angle(), Vector2.ONE)
				_fish_shape(Vector2.ZERO, w * 0.05, 1.0, Color(0.9, 0.7, 0.5), t * 25.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var rq := clampf((ph - 0.14) / 0.2, 0.0, 1.0)
			if rq > 0.0 and rq < 1.0:
				var rc := Vector2(jx + w * 0.025, surf)
				for r in 2:
					var rr := (rq + r * 0.25) * w * 0.035
					draw_arc(rc, rr, 0.0, TAU, 28, Color(1, 0.9, 0.75, 0.6 * (1.0 - rq)), 1.5)


# ---------------------------------------------------------------------------
# Figurenkarte mit gezeichnetem Porträt
# ---------------------------------------------------------------------------
class CharCard:
	extends Control
	signal picked(idx: int)
	var idx: int = 0
	var char_name: String = ""
	var role: String = ""
	var selected: bool = false
	var hover: bool = false
	var t: float = 0.0
	var has3d: bool = false
	var _vpc: SubViewportContainer = null
	var _model_root: Node3D = null

	func _ready() -> void:
		# Porträt = das echte Blender-Modell (Leerlauf-Animation) in einem kleinen 3D-Fenster
		if not ResourceLoader.exists("res://assets/chars/%s.glb" % char_name.to_lower()):
			return
		has3d = true
		_vpc = SubViewportContainer.new()
		_vpc.stretch = true
		_vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_vpc)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_4X
		vp.size = Vector2i(320, 280)
		_vpc.add_child(vp)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.85, 0.82, 0.9)
		env.ambient_light_energy = 0.75
		var we := WorldEnvironment.new()
		we.environment = env
		vp.add_child(we)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-35, 200, 0)
		sun.light_color = Color(1.0, 0.92, 0.82)
		sun.light_energy = 1.1
		vp.add_child(sun)
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = Vector3(-15, 30, 0)
		rim.light_color = Color(1.0, 0.6, 0.35)
		rim.light_energy = 0.5
		vp.add_child(rim)
		_model_root = Node3D.new()
		_model_root.rotation.y = 0.35
		vp.add_child(_model_root)
		Player.build_body(_model_root, char_name)
		var cam := Camera3D.new()
		cam.fov = 26.0
		vp.add_child(cam)
		cam.look_at_from_position(Vector3(0.0, 1.42, -3.1), Vector3(0.0, 1.27, 0.0))

	func _init() -> void:
		custom_minimum_size = Vector2(176, 216 + 72)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: hover = true)
		mouse_exited.connect(func() -> void: hover = false)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			picked.emit(idx)

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var accent := Color(0.98, 0.62, 0.22)
		var r := Rect2(Vector2.ZERO, size)
		var lift := -4.0 if (selected or hover) else 0.0
		var sb := UI.sticker(Color("d9ecd6") if selected else UI.PAPER, 12, 4.0 if (selected or hover) else 2.0, Vector4(0, 0, 0, 0))
		sb.set_border_width_all(3 if selected else 2)
		draw_style_box(sb, Rect2(0, lift, r.size.x, r.size.y))
		# Porträtfläche
		var pr := Rect2(8, 8 + lift, r.size.x - 16, r.size.y - 74 - PERK_H)
		var d: Dictionary = Player.CHARS[char_name]
		if _vpc != null:
			_vpc.position = pr.position
			_vpc.size = pr.size
			if _model_root != null:
				_model_root.rotation.y = lerp_angle(_model_root.rotation.y, (0.35 + sin(t * 0.8) * 0.25) if selected else 0.35, 0.1)
		draw_portrait(pr, d, selected, t)
		# Name
		UI.fonts()
		var font: Font = UI.f_head
		var nc := UI.INK
		var by := r.size.y - PERK_H
		draw_string(font, Vector2(0, by - 38 + lift), char_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, nc)
		draw_string(font, Vector2(0, by - 16 + lift), role, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, UI.TEXT_LOW)
		# Perks
		draw_line(Vector2(18, by - 6 + lift), Vector2(r.size.x - 18, by - 6 + lift), Color(0, 0, 0, 0.15), 1.0)
		var perks: Array = PERKS.get(char_name, [])
		for i in perks.size():
			var py := by + 12.0 + 17.0 * i + lift
			draw_circle(Vector2(14, py - 4), 2.5, Color(0.85, 0.45, 0.1))
			draw_string(UI.f_label if UI.f_label != null else font, Vector2(22, py), perks[i], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, 13, UI.INK)

	func draw_portrait(pr: Rect2, d: Dictionary, active: bool, time: float) -> void:
		# Hintergrund des Porträts (Abendhimmel + Hügel), pro Figur leicht getönt
		var tint: Color = d["shirt"]
		var bgc := Color(0.2, 0.2, 0.32).lerp(tint, 0.25)
		for i in 10:
			var f := float(i) / 9.0
			draw_rect(Rect2(pr.position.x, pr.position.y + pr.size.y * f * 0.9, pr.size.x, pr.size.y * 0.1 + 1.0),
				bgc.lerp(Color(0.95, 0.55, 0.3), f * f * 0.8))
		draw_circle(Vector2(pr.get_center().x, pr.position.y + pr.size.y * 0.5), pr.size.x * 0.42, Color(1, 0.8, 0.5, 0.12 if active else 0.06))
		if has3d:
			return
		# Figur
		var u := minf(pr.size.x / 176.0, pr.size.y / 152.0)
		var cx := pr.get_center().x
		var bob := sin(time * 2.0 + float(char_name.length())) * 2.0 * u if active else 0.0
		var base := pr.end.y
		var ysh := base - 62.0 * u + bob      # Schulterlinie
		var yh := ysh - 50.0 * u              # Kopfmitte
		var skin: Color = Player.SKIN
		var shirt: Color = d["shirt"]
		var packc: Color = d["pack"]
		if packc.get_luminance() < 0.12:
			packc = Color(0.2, 0.2, 0.24)
		# Rucksack hinter den Schultern
		draw_rect(Rect2(cx - 62 * u, ysh - 4 * u, 124 * u, 60 * u), packc)
		draw_rect(Rect2(cx - 62 * u, ysh - 4 * u, 124 * u, 60 * u), Color(0, 0, 0, 0.25), false, 1.5)
		# Oberkörper
		var torso := PackedVector2Array([
			Vector2(cx - 74 * u, base + 2), Vector2(cx - 66 * u, ysh + 14 * u), Vector2(cx - 40 * u, ysh + 1 * u),
			Vector2(cx + 40 * u, ysh + 1 * u), Vector2(cx + 66 * u, ysh + 14 * u), Vector2(cx + 74 * u, base + 2)])
		draw_colored_polygon(torso, shirt)
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 74 * u, base + 2), Vector2(cx - 66 * u, ysh + 14 * u), Vector2(cx - 56 * u, ysh + 10 * u), Vector2(cx - 58 * u, base + 2)]), shirt.lightened(0.12))
		# Rucksackgurte
		draw_line(Vector2(cx - 30 * u, ysh + 2 * u), Vector2(cx - 36 * u, base), packc.lightened(0.15), 4.0 * u)
		draw_line(Vector2(cx + 30 * u, ysh + 2 * u), Vector2(cx + 36 * u, base), packc.lightened(0.15), 4.0 * u)
		# Hals
		draw_rect(Rect2(cx - 11 * u, yh + 22 * u, 22 * u, ysh - yh - 18 * u), skin.darkened(0.12))
		draw_colored_polygon(PackedVector2Array([Vector2(cx - 15 * u, ysh + 1 * u), Vector2(cx + 15 * u, ysh + 1 * u), Vector2(cx, ysh + 17 * u)]), skin.darkened(0.18))
		# Ohren + Kopf
		draw_circle(Vector2(cx - 36 * u, yh + 2 * u), 7 * u, skin.darkened(0.08))
		draw_circle(Vector2(cx + 36 * u, yh + 2 * u), 7 * u, skin.darkened(0.08))
		draw_circle(Vector2(cx, yh), 38 * u, skin)
		var hair: Color = d["hair"]
		# Haare / Kappe
		if d["cap"]:
			var cap := Color(0.06, 0.06, 0.08)
			var dome := PackedVector2Array()
			for i in 21:
				var a := PI + PI * float(i) / 20.0
				dome.append(Vector2(cx + cos(a) * 41 * u, yh - 15 * u + sin(a) * 38 * u))
			draw_colored_polygon(dome, cap)
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 41 * u, yh - 16 * u), Vector2(cx + 41 * u, yh - 16 * u), Vector2(cx + 39 * u, yh - 10 * u), Vector2(cx - 39 * u, yh - 10 * u)]), cap.lightened(0.1))
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 36 * u, yh - 10 * u), Vector2(cx + 36 * u, yh - 10 * u), Vector2(cx + 46 * u, yh - 5 * u), Vector2(cx - 46 * u, yh - 5 * u)]), cap.lightened(0.18))
			draw_circle(Vector2(cx - 37 * u, yh + 8 * u), 5 * u, hair)
			draw_circle(Vector2(cx + 37 * u, yh + 8 * u), 5 * u, hair)
		else:
			var hp := PackedVector2Array()
			for i in 23:
				var a := PI * 1.02 + PI * 0.96 * float(i) / 22.0
				hp.append(Vector2(cx + cos(a) * 40 * u, yh - 2 * u + sin(a) * 41 * u))
			hp.append(Vector2(cx + 34 * u, yh + 8 * u))
			hp.append(Vector2(cx + 20 * u, yh - 14 * u))
			hp.append(Vector2(cx - 22 * u, yh - 12 * u))
			hp.append(Vector2(cx - 34 * u, yh + 8 * u))
			draw_colored_polygon(hp, hair)
		# Bart
		if d["beard"]:
			var bp := PackedVector2Array()
			for i in 15:
				var a := deg_to_rad(18.0 + 144.0 * float(i) / 14.0)
				bp.append(Vector2(cx + cos(a) * 40 * u, yh + 2 * u + sin(a) * 40 * u))
			for i in 15:
				var a2 := deg_to_rad(162.0 - 144.0 * float(i) / 14.0)
				bp.append(Vector2(cx + cos(a2) * 24 * u, yh + 15 * u + sin(a2) * 11 * u))
			draw_colored_polygon(bp, hair.darkened(0.2))
			draw_rect(Rect2(cx - 11 * u, yh + 12 * u, 22 * u, 4 * u), hair.darkened(0.2))
		# Gesicht
		var ey := yh - 2 * u
		draw_circle(Vector2(cx - 14 * u, ey), 3.2 * u, Color(0.1, 0.08, 0.08))
		draw_circle(Vector2(cx + 14 * u, ey), 3.2 * u, Color(0.1, 0.08, 0.08))
		draw_arc(Vector2(cx, yh + 20 * u), 8 * u, deg_to_rad(20), deg_to_rad(160), 8, Color(0.45, 0.2, 0.2), 2.0 * u)
		if d["glasses"]:
			var gc := Color(0.08, 0.08, 0.1)
			draw_arc(Vector2(cx - 14 * u, ey), 10.5 * u, 0, TAU, 20, gc, 2.4 * u)
			draw_arc(Vector2(cx + 14 * u, ey), 10.5 * u, 0, TAU, 20, gc, 2.4 * u)
			draw_line(Vector2(cx - 3.5 * u, ey - 1 * u), Vector2(cx + 3.5 * u, ey - 1 * u), gc, 2.2 * u)
		if not d["cap"]:
			draw_arc(Vector2(cx - 14 * u, ey - 9 * u), 9 * u, deg_to_rad(200), deg_to_rad(330), 6, Color(0, 0, 0, 0.35), 2.0 * u)
			draw_arc(Vector2(cx + 14 * u, ey - 9 * u), 9 * u, deg_to_rad(210), deg_to_rad(340), 6, Color(0, 0, 0, 0.35), 2.0 * u)


# ---------------------------------------------------------------------------
# Aufbau
# ---------------------------------------------------------------------------
func _ready() -> void:
	if "--server" in OS.get_cmdline_user_args():
		_start_dedicated()
		return
	if OS.has_feature("web"):
		Game.touch = bool(JavaScriptBridge.eval("window.matchMedia('(pointer: coarse)').matches || window.location.search.includes('touch')"))
		Game.low = Game.touch
		if bool(JavaScriptBridge.eval("window.location.search.includes('low')")):
			Game.low = true
		if bool(JavaScriptBridge.eval("window.location.search.includes('high')")):
			Game.low = false
		_prefill_code = P2P.normalize(str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('join') || ''")))
		var sg := str(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('signal') || ''"))
		if sg.begins_with("ws"):
			Game.signal_url = sg
	if LobbyNet.instance != null and is_instance_valid(LobbyNet.instance):
		LobbyNet.instance.leave()      # alte Lobby-Verbindung aufräumen
	Game.apply_quality(get_window())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	theme = _make_theme()
	_setup_music()

	var bd := Backdrop.new()
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bd)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + s, 64)
	for s in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + s, 24)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	margin.add_child(row)

	# Linke Seite: Titel
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	var t1 := Label.new()
	t1.text = "THREE"
	t1.add_theme_font_size_override("font_size", 104)
	t1.add_theme_color_override("font_color", UI.PAPER)
	t1.add_theme_font_override("font", UI.f_head)
	_outline(t1)
	left.add_child(t1)
	var t2 := Label.new()
	t2.text = "IN THE WILD"
	t2.add_theme_font_size_override("font_size", 56)
	t2.add_theme_color_override("font_color", ACCENT)
	t2.add_theme_font_override("font", UI.f_head)
	_outline(t2)
	left.add_child(t2)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(120, 5)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(bar)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 200)
	left.add_child(spacer)

	# Rechte Seite: Login-Karte
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	var ps := UI.sticker(UI.PAPER, 20, 6.0, Vector4(30, 26, 30, 22))
	panel.add_theme_stylebox_override("panel", ps)
	right.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	var login_l := Label.new()
	login_l.text = "ANMELDEN"
	login_l.add_theme_font_size_override("font_size", 26)
	login_l.add_theme_font_override("font", UI.f_head)
	login_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(login_l)
	server_dot = Label.new()
	server_dot.add_theme_font_size_override("font_size", 15)
	head.add_child(server_dot)

	box.add_child(_caption("NAME"))
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Dein Spielername"
	name_edit.max_length = 16
	name_edit.text = Game.player_name if Game.player_name != "Spieler" else ""
	name_edit.custom_minimum_size = Vector2(0, 46)
	name_edit.text_submitted.connect(func(_t: String) -> void: pw_edit.grab_focus())
	box.add_child(name_edit)

	box.add_child(_caption("FIGUR"))
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 12)
	box.add_child(cr)
	selected = maxi(ORDER.find(Game.start_char), 0)
	for i in ORDER.size():
		var c := CharCard.new()
		c.idx = i
		c.char_name = ORDER[i]
		c.role = ROLES[ORDER[i]]
		c.selected = i == selected
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.picked.connect(_pick)
		cr.add_child(c)
		cards.append(c)

	# Browser: Spiel hosten (Code) oder per Code beitreten - ohne Server und ohne Passwort (WebRTC)
	if OS.has_feature("web"):
		host_btn = Button.new()
		host_btn.text = "SPIEL HOSTEN"
		host_btn.custom_minimum_size = Vector2(0, 52)
		host_btn.add_theme_font_size_override("font_size", 22)
		UI.primary_button(host_btn)
		host_btn.pressed.connect(_on_p2p_host)
		box.add_child(host_btn)
		box.add_child(_caption("ODER MIT CODE BEITRETEN"))
		var cr2 := HBoxContainer.new()
		cr2.add_theme_constant_override("separation", 8)
		box.add_child(cr2)
		code_edit = LineEdit.new()
		code_edit.placeholder_text = "Code vom Host, z. B. HECHT-4821"
		code_edit.custom_minimum_size = Vector2(0, 46)
		code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		code_edit.text = _prefill_code
		code_edit.text_submitted.connect(func(_t: String) -> void: _on_p2p_join())
		code_edit.text_changed.connect(func(_t: String) -> void: _set_status("", false))
		cr2.add_child(code_edit)
		var jb := Button.new()
		jb.text = "Beitreten"
		jb.custom_minimum_size = Vector2(120, 46)
		jb.pressed.connect(_on_p2p_join)
		cr2.add_child(jb)

	# Server mit Passwort (Docker/Unraid): im Browser nur sichtbar, wenn die Seite von so einem Server kommt
	server_box = VBoxContainer.new()
	server_box.add_theme_constant_override("separation", 9)
	server_box.visible = not OS.has_feature("web")
	box.add_child(server_box)
	if OS.has_feature("web"):
		server_box.add_child(_caption("ODER AUF DEM SERVER (PASSWORT)"))
	else:
		server_box.add_child(_caption("PASSWORT"))
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 8)
	server_box.add_child(pr)
	pw_edit = LineEdit.new()
	pw_edit.secret = true
	pw_edit.placeholder_text = "Passwort eingeben"
	pw_edit.custom_minimum_size = Vector2(0, 46)
	pw_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pw_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	pw_edit.text_changed.connect(func(_t: String) -> void: _set_status("", false))
	pr.add_child(pw_edit)
	show_btn = Button.new()
	show_btn.text = "Zeigen"
	show_btn.toggle_mode = true
	show_btn.custom_minimum_size = Vector2(96, 46)
	show_btn.toggled.connect(func(on: bool) -> void:
		pw_edit.secret = not on
		show_btn.text = "Verbergen" if on else "Zeigen")
	pr.add_child(show_btn)

	join_btn = Button.new()
	join_btn.text = "SPIEL BETRETEN"
	join_btn.custom_minimum_size = Vector2(0, 58)
	join_btn.add_theme_font_size_override("font_size", 22)
	UI.primary_button(join_btn)
	join_btn.pressed.connect(_on_join)
	server_box.add_child(join_btn)

	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.custom_minimum_size = Vector2(0, 18)
	status.add_theme_font_size_override("font_size", 16)
	box.add_child(status)

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(bottom)
	solo_btn = Button.new()
	solo_btn.text = "Allein spielen (ohne Server)"
	solo_btn.flat = true
	solo_btn.add_theme_color_override("font_color", TEXT_DIM)
	solo_btn.add_theme_color_override("font_hover_color", UI.INK)
	solo_btn.pressed.connect(_on_solo)
	bottom.add_child(solo_btn)
	var q_btn := Button.new()
	q_btn.flat = true
	q_btn.add_theme_color_override("font_color", TEXT_DIM)
	q_btn.add_theme_color_override("font_hover_color", UI.INK)
	q_btn.text = "Grafik: Niedrig" if Game.low else "Grafik: Hoch"
	q_btn.pressed.connect(func() -> void:
		Game.low = not Game.low
		Game.apply_quality(get_window())
		q_btn.text = "Grafik: Niedrig" if Game.low else "Grafik: Hoch")
	bottom.add_child(q_btn)

	# Nur in der PC-Version: Server-Adresse / Hosten (im Browser kommt die Adresse vom Server)
	if not OS.has_feature("web"):
		var adv := HBoxContainer.new()
		adv.add_theme_constant_override("separation", 8)
		adv.visible = false
		box.add_child(adv)
		var adv_btn := Button.new()
		adv_btn.text = "Erweitert"
		adv_btn.flat = true
		adv_btn.add_theme_color_override("font_color", TEXT_DIM)
		adv_btn.pressed.connect(func() -> void: adv.visible = not adv.visible)
		bottom.add_child(adv_btn)
		_adv_edit = LineEdit.new()
		_adv_edit.placeholder_text = "Server-Adresse"
		_adv_edit.text = Game.host_ip
		_adv_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		adv.add_child(_adv_edit)
		var hb := Button.new()
		hb.text = "Hosten"
		hb.pressed.connect(_on_host)
		adv.add_child(hb)

	if Game.login_error != "":
		_set_status(Game.login_error, true)
		Game.login_error = ""
	if OS.has_feature("web"):
		_probe_server()
	else:
		_update_dot()
	name_edit.grab_focus()


func _make_theme() -> Theme:
	return UI.theme()


func _field_style(border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = FIELD_BG
	s.set_corner_radius_all(10)
	s.border_color = border
	s.set_border_width_all(2)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(12)
	s.border_color = border
	s.set_border_width_all(2)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", TEXT_DIM)
	return l


func _outline(l: Label) -> void:
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.06, 0.85))
	l.add_theme_constant_override("shadow_offset_y", 4)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))


# ---------------------------------------------------------------------------
# Logik
# ---------------------------------------------------------------------------
func _pick(i: int) -> void:
	selected = i
	for c in cards:
		c.selected = c.idx == i


func _set_status(text: String, error: bool) -> void:
	status.text = text
	status.add_theme_color_override("font_color", ERR if error else TEXT_DIM)


func _update_dot() -> void:
	if not OS.has_feature("web"):
		server_dot.text = ""
		return
	if _server_ready:
		server_dot.text = "● Server online"
		server_dot.add_theme_color_override("font_color", OKC)
	else:
		server_dot.text = "● Verbinde …"
		server_dot.add_theme_color_override("font_color", TEXT_DIM)


## Im Browser: beim Server nachfragen, unter welcher Adresse das Spiel läuft.
func _probe_server() -> void:
	_update_dot()
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		var t: String = body.get_string_from_utf8().strip_edges()
		if code == 200:
			_server_ready = true
			if t.begins_with("ws"):
				Game.ws_url = t
			else:
				var hn: Variant = JavaScriptBridge.eval("window.location.hostname")
				Game.host_ip = str(hn)
			server_box.visible = true
			_update_dot()
		else:
			server_dot.text = "")
	var origin: Variant = JavaScriptBridge.eval("window.location.origin")
	req.request(str(origin) + "/wsurl")


func _validate() -> bool:
	if name_edit.text.strip_edges() == "":
		_set_status("Bitte gib einen Namen ein.", true)
		name_edit.grab_focus()
		_shake(name_edit)
		return false
	if pw_edit.text == "":
		_set_status("Bitte gib das Passwort ein.", true)
		pw_edit.grab_focus()
		_shake(pw_edit)
		return false
	return true


func _shake(c: Control) -> void:
	var tw := create_tween()
	for i in 4:
		tw.tween_property(c, "position:x", c.position.x + (8 if i % 2 == 0 else -8), 0.04)
	tw.tween_property(c, "position:x", c.position.x, 0.04)


func _on_join() -> void:
	if _busy or not _validate():
		return
	if not OS.has_feature("web"):
		_start("join")
		return
	if not _server_ready:
		_set_status("Der Server ist nicht erreichbar. Bitte kurz warten und neu laden.", true)
		return
	# Passwort beim Server prüfen, bevor die Welt geladen wird.
	_busy = true
	join_btn.disabled = true
	_set_status("Passwort wird geprüft …", false)
	if _check == null:
		_check = HTTPRequest.new()
		add_child(_check)
		_check.request_completed.connect(_on_checked)
	var origin: Variant = JavaScriptBridge.eval("window.location.origin")
	var err := _check.request(str(origin) + "/check", PackedStringArray(["X-Game-Pw: " + pw_edit.text.uri_encode()]))
	if err != OK:
		_check_failed("Der Server ist nicht erreichbar.")


func _on_checked(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var t: String = body.get_string_from_utf8().strip_edges()
	if code != 200:
		_check_failed("Der Server ist nicht erreichbar.")
	elif t == "ok":
		_set_status("Willkommen!", false)
		_start("join")
	elif t == "wait":
		_check_failed("Zu viele Fehlversuche - bitte eine halbe Minute warten.")
	elif t == "nopw":
		_check_failed("Der Server ist noch nicht eingerichtet (kein Passwort gesetzt).")
	else:
		_check_failed("Falsches Passwort.")
		pw_edit.grab_focus()
		pw_edit.select_all()
		_shake(pw_edit)


func _check_failed(msg: String) -> void:
	_busy = false
	join_btn.disabled = false
	_set_status(msg, true)


func _name_ok() -> bool:
	if name_edit.text.strip_edges() == "":
		_set_status("Bitte gib einen Namen ein.", true)
		name_edit.grab_focus()
		_shake(name_edit)
		return false
	return true


var _lobby: Lobby = null
var _ln: LobbyNet = null


func _bind_lobby_net() -> LobbyNet:
	if _ln == null:
		_ln = LobbyNet.ensure(get_tree())
		_ln.changed.connect(_lobby_changed)
		_ln.code_ready.connect(func(c: String) -> void:
			if _lobby != null:
				_lobby.set_code(c))
		_ln.joined.connect(func() -> void: _show_lobby(false))
		_ln.started.connect(_launch_from_lobby)
		_ln.lost.connect(_lobby_lost)
	return _ln


func _lobby_lines() -> Array:
	var out: Array = []
	for p in _ln.players:
		var tag := " (Host)" if int(p["id"]) == 1 else ""
		var me := " (du)" if (_ln.is_host and int(p["id"]) == 1) or (not _ln.is_host and str(p["name"]) == _ln.my_name and int(p["id"]) == multiplayer.get_unique_id()) else ""
		out.append("%s%s%s  -  %s" % [p["name"], tag, me, p["char"]])
	return out


func _lobby_changed() -> void:
	if _lobby != null:
		_lobby.set_players(_lobby_lines())


func _show_lobby(host: bool) -> void:
	if _lobby == null:
		_lobby = Lobby.new()
		_lobby.name = "Lobby"
		add_child(_lobby)
		_lobby.start_pressed.connect(func() -> void: _ln.request_start())
		_lobby.leave_pressed.connect(_lobby_leave)
		_lobby.copy_invite.connect(func() -> void: _lobby_copy(LobbyNet.invite_text(_ln.code), "Einladung kopiert - jetzt an deine Freunde schicken."))
		_lobby.copy_code.connect(func() -> void: _lobby_copy(_ln.code, "Code kopiert: %s" % _ln.code))
	_lobby.build(_ln.code, host, Lobby.Mode.MENU_HOST if host else Lobby.Mode.MENU_CLIENT)
	_lobby.set_players(_lobby_lines())
	_lobby.open()
	_set_status("", false)


func _lobby_copy(text: String, ok_msg: String) -> void:
	var ok := LobbyNet.copy_text(text)
	_lobby.show_feedback(ok_msg if ok else "Kopieren geht hier nicht - sag deinen Freunden diesen Code: %s" % _ln.code, ok)


func _lobby_leave() -> void:
	if _ln != null:
		_ln.leave()
	if _lobby != null:
		_lobby.close()
		_lobby.queue_free()
		_lobby = null
	_busy = false
	join_btn.disabled = false


func _lobby_lost(msg: String) -> void:
	if _ln != null and _ln.in_game:
		return
	if _lobby != null:
		_lobby.close()
		_lobby.queue_free()
		_lobby = null
	_busy = false
	_set_status(msg, true)


func _launch_from_lobby() -> void:
	if _ln == null:
		return
	_ln.in_game = true
	if _lobby != null:
		_lobby.visible = false
	_start("host" if _ln.is_host else "join", true, _ln.code)


func _on_p2p_host() -> void:
	if _busy or not _name_ok():
		return
	_bind_lobby_net().host(name_edit.text.strip_edges(), ORDER[selected])
	_show_lobby(true)


func _on_p2p_join() -> void:
	if _busy or not _name_ok():
		return
	var c := P2P.normalize(code_edit.text)
	if c.length() < 4:
		_set_status("Bitte gib den Code vom Host ein (z. B. HECHT-4821).", true)
		code_edit.grab_focus()
		_shake(code_edit)
		return
	_busy = true
	_set_status("Verbinde mit %s …" % c, false)
	_bind_lobby_net().join(c, name_edit.text.strip_edges(), ORDER[selected])


func _on_solo() -> void:
	if name_edit.text.strip_edges() == "":
		_set_status("Bitte gib einen Namen ein.", true)
		name_edit.grab_focus()
		_shake(name_edit)
		return
	_start("solo")


func _on_host() -> void:
	if not _validate():
		return
	_start("host")


## Titelmusik im Menue: Schleife mit sanftem Einblenden, Stumm-Knopf oben rechts (oder Taste M).
func _setup_music() -> void:
	if OS.has_feature("web"):
		# Im Browser laeuft die Musik ueber ein HTML-Audio-Element (stabil, startet bei der ersten Eingabe).
		_web_music = true
		JavaScriptBridge.eval("""
(function(){
  if (window.__mm) { window.__mm.restart(); return; }
  var a = new Audio('menu.mp3'); a.loop = true; a.volume = 0; a.preload = 'auto';
  var on = true, started = false, tgt = 0.4, tm = null;
  function fade(to, ms, cb) {
    clearInterval(tm); var from = a.volume, t0 = Date.now();
    tm = setInterval(function(){
      var k = Math.min(1, (Date.now() - t0) / ms);
      a.volume = from + (to - from) * k;
      if (k >= 1) { clearInterval(tm); if (cb) cb(); }
    }, 50);
  }
  function start() {
    if (started || !on) return;
    var p = a.play();
    if (p && p.then) p.then(function(){ started = true; fade(tgt, 3000); }).catch(function(){});
  }
  ['pointerdown','keydown','touchstart','click'].forEach(function(ev){ window.addEventListener(ev, start, true); });
  window.__mm = {
    restart: function(){ on = true; started = false; a.volume = 0; start(); },
    toggle: function(){ on = !on; if (on) { start(); } else { clearInterval(tm); a.pause(); started = false; } return on; },
    stop: function(){ on = false; fade(0, 600, function(){ a.pause(); started = false; }); }
  };
  start();
})();
""", true)
		_make_music_button()
		return
	var st = load("res://assets/music/menu.ogg")
	if st == null:
		return
	st.loop = true
	_music = AudioStreamPlayer.new()
	_music.stream = st
	_music.volume_db = -60.0
	add_child(_music)
	_music.play()
	create_tween().tween_property(_music, "volume_db", MUSIC_DB, 3.0)
	_make_music_button()


func _make_music_button() -> void:
	_music_btn = Button.new()
	_music_btn.focus_mode = Control.FOCUS_NONE
	_music_btn.flat = true
	_music_btn.tooltip_text = "Musik an/aus (M)"
	_music_btn.add_theme_font_size_override("font_size", 22)
	_music_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_music_btn.offset_left = -64
	_music_btn.offset_right = -16
	_music_btn.offset_top = 12
	_music_btn.offset_bottom = 52
	_music_btn.pressed.connect(_toggle_music)
	add_child(_music_btn)
	_update_music_btn()


func _toggle_music() -> void:
	if _web_music:
		_music_on = bool(JavaScriptBridge.eval("window.__mm ? window.__mm.toggle() : false", true))
		_update_music_btn()
		return
	if _music == null:
		return
	_music_on = not _music_on
	_music.stream_paused = not _music_on
	_update_music_btn()


func _update_music_btn() -> void:
	if _music_btn != null:
		_music_btn.text = "♪" if _music_on else "♪̸"
		_music_btn.modulate = Color(1, 1, 1, 0.9 if _music_on else 0.4)


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_M and not (name_edit != null and name_edit.has_focus()) and not (pw_edit != null and pw_edit.has_focus()) and not (code_edit != null and code_edit.has_focus()):
		_toggle_music()


func _start(mode: String, p2p: bool = false, code: String = "") -> void:
	_busy = true
	Game.reset()
	Game.net_mode = mode
	Game.p2p = p2p
	Game.join_code = code
	Game.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Spieler"
	Game.start_char = ORDER[selected]
	if _adv_edit != null and _adv_edit.text.strip_edges() != "":
		Game.host_ip = _adv_edit.text.strip_edges()
	Game.password = pw_edit.text
	if _web_music:
		JavaScriptBridge.eval("if (window.__mm) window.__mm.stop();", true)
		await get_tree().create_timer(0.65).timeout
	elif _music != null and _music_on:
		var tw := create_tween()
		tw.tween_property(_music, "volume_db", -60.0, 0.6)
		await tw.finished
	get_tree().change_scene_to_file("res://main.tscn")


## Start ohne Fenster: godot --headless -- --server  (Einstellungen per Umgebungsvariablen)
func _start_dedicated() -> void:
	Game.reset()
	Game.dedicated = true
	Game.net_mode = "host"
	Game.password = OS.get_environment("GAME_PASSWORD")
	Game.port = int(OS.get_environment("GAME_PORT")) if OS.get_environment("GAME_PORT") != "" else 24680
	if OS.get_environment("HTTP_PORT") != "":
		WebHost.http_port = int(OS.get_environment("HTTP_PORT"))
	WebHost.ws_url = OS.get_environment("WS_URL")
	print("Server startet: Spiel-Port %d, Web-Port %d, Passwort %s, WS_URL '%s'" % [Game.port, WebHost.http_port, "gesetzt" if Game.password != "" else "FEHLT", WebHost.ws_url])
	if Game.password == "":
		push_warning("GAME_PASSWORD ist nicht gesetzt - niemand kann beitreten, bis ein Passwort eingetragen ist!")
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")
