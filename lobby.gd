class_name Lobby
extends CanvasLayer
## Lobby im Spiel (WebRTC-Mehrspieler): großer Spiel-Code, Knöpfe zum Kopieren, Liste der Mitspieler.
## Öffnet sich beim Hosten von selbst, danach mit der Taste K wieder auf- und zuklappen.

signal copy_invite
signal copy_code
signal start_pressed
signal leave_pressed

enum Mode { GAME, MENU_HOST, MENU_CLIENT }

var _code_label: Label
var _names: Label
var _feedback: Label
var _root: Control
var _host: bool = true
var _mode: int = Mode.GAME
var _start_btn: Button = null


func _init() -> void:
	layer = 30
	visible = false


func build(code: String, host: bool, mode: int = Mode.GAME) -> void:
	_host = host
	_mode = mode
	for c in get_children():
		c.queue_free()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = UI.theme()
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.02, 0.04, 0.55 if mode == Mode.GAME else 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.add_theme_stylebox_override("panel", UI.sticker(UI.PAPER, 20, 6.0, Vector4(30, 24, 30, 24)))
	cc.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var t := Label.new()
	t.text = "LOBBY"
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_font_override("font", UI.f_head)
	t.add_theme_color_override("font_color", UI.INK)
	box.add_child(t)
	box.add_child(_small("SPIEL-CODE - gib ihn deinen Freunden" if host else "SPIEL-CODE dieser Runde"))
	var cp := PanelContainer.new()
	cp.add_theme_stylebox_override("panel", UI.sticker(Color("e8c547"), 14, 3.0, Vector4(10, 8, 10, 8)))
	box.add_child(cp)
	_code_label = Label.new()
	_code_label.text = code if code != "" else "Code wird erzeugt …"
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_label.add_theme_font_size_override("font_size", 54 if code != "" else 30)
	_code_label.add_theme_font_override("font", UI.f_head)
	_code_label.add_theme_color_override("font_color", UI.INK)
	cp.add_child(_code_label)

	var b1 := Button.new()
	b1.text = "EINLADUNG KOPIEREN"
	b1.custom_minimum_size = Vector2(0, 52)
	b1.add_theme_font_size_override("font_size", 20)
	UI.primary_button(b1)
	b1.pressed.connect(func() -> void: copy_invite.emit())
	box.add_child(b1)
	var b2 := Button.new()
	b2.text = "Nur den Code kopieren"
	b2.custom_minimum_size = Vector2(0, 42)
	b2.pressed.connect(func() -> void: copy_code.emit())
	box.add_child(b2)
	_feedback = Label.new()
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.custom_minimum_size = Vector2(0, 20)
	_feedback.add_theme_font_size_override("font_size", 15)
	_feedback.add_theme_color_override("font_color", Color("4aa35a"))
	box.add_child(_feedback)

	box.add_child(_small("IM SPIEL"))
	_names = Label.new()
	_names.add_theme_font_size_override("font_size", 18)
	_names.add_theme_color_override("font_color", UI.INK)
	box.add_child(_names)

	if mode == Mode.GAME:
		var go := Button.new()
		go.text = "SPIEL FORTSETZEN"
		go.custom_minimum_size = Vector2(0, 46)
		go.add_theme_font_size_override("font_size", 18)
		go.pressed.connect(close)
		box.add_child(go)
		box.add_child(_small("Mitspieler können auch später beitreten. Taste K öffnet die Lobby wieder."))
	elif mode == Mode.MENU_HOST:
		_start_btn = Button.new()
		_start_btn.text = "SPIEL STARTEN"
		_start_btn.custom_minimum_size = Vector2(0, 58)
		_start_btn.add_theme_font_size_override("font_size", 22)
		UI.primary_button(_start_btn)
		_start_btn.disabled = code == ""
		_start_btn.pressed.connect(func() -> void: start_pressed.emit())
		box.add_child(_start_btn)
		box.add_child(_small("Starte, sobald alle da sind. Wer später kommt, steigt mit demselben Code mitten im Spiel ein."))
		var lv := Button.new()
		lv.text = "Lobby schließen"
		lv.flat = true
		lv.pressed.connect(func() -> void: leave_pressed.emit())
		box.add_child(lv)
	else:
		var w := Label.new()
		w.text = "Warte, bis der Host das Spiel startet …"
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.add_theme_font_size_override("font_size", 18)
		w.add_theme_color_override("font_color", UI.INK)
		box.add_child(w)
		var lv2 := Button.new()
		lv2.text = "Verlassen"
		lv2.custom_minimum_size = Vector2(0, 42)
		lv2.pressed.connect(func() -> void: leave_pressed.emit())
		box.add_child(lv2)


## Code nachtragen (kommt erst, wenn der Vermittlungsdienst geantwortet hat).
func set_code(code: String) -> void:
	if _code_label != null and code != "":
		_code_label.text = code
		_code_label.add_theme_font_size_override("font_size", 54)
	if _start_btn != null:
		_start_btn.disabled = code == ""


func _small(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color("5d6159"))
	return l


func set_players(names: Array) -> void:
	if _names != null:
		_names.text = "\n".join(names)


func show_feedback(text: String, good: bool) -> void:
	if _feedback == null:
		return
	_feedback.text = text
	_feedback.add_theme_color_override("font_color", Color("4aa35a") if good else Color("d9533f"))


func open() -> void:
	visible = true
	if not Game.touch:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	if not Game.touch and _mode == Mode.GAME:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle() -> void:
	if visible:
		close()
	else:
		open()
