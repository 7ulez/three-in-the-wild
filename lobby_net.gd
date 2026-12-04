class_name LobbyNet
extends Node
## Lobby vor dem Spiel (WebRTC): Host und Mitspieler verbinden sich schon im Hauptmenü.
## Dieser Knoten hängt am Wurzelknoten und überlebt den Wechsel ins Spiel samt Verbindung.
## Ablauf: Host erzeugt Code -> Mitspieler treten bei (Spielerliste) -> Host klickt "Spiel starten" ->
## alle laden die Welt -> Host meldet "Welt steht" -> Mitspieler melden sich im Spiel an.

signal changed                 # Spielerliste hat sich geändert
signal code_ready(code: String)
signal joined                  # Mitspieler: Verbindung zum Host steht, Lobby offen
signal started                 # Host hat das Spiel gestartet
signal lost(msg: String)       # Verbindung weg oder abgelehnt

const MAX_PLAYERS: int = 4

static var instance: LobbyNet = null

var p2p: P2P = null
var rtc: WebRTCMultiplayerPeer = null
var is_host: bool = false
var code: String = ""
var players: Array = []        # [{"id": int, "name": String, "char": String}]
var my_name: String = ""
var my_char: String = ""
var game_started: bool = false # Host: das Spiel läuft schon
var world_ready: bool = false  # Host: Welt steht
var host_ready: bool = false   # Mitspieler: Welt des Hosts steht
var in_game: bool = false      # nach dem Start: Menü-Reaktionen aus
var active: bool = false


## Einladungstext: auf eigenem Hosting ein Link (?join=CODE), auf itch.io Seite + Code (dort kann ein Link keinen Code mitgeben).
static func invite_text(p_code: String) -> String:
	if p_code == "":
		return ""
	if OS.has_feature("web"):
		var top: bool = bool(JavaScriptBridge.eval("window.top === window"))
		if top:
			var base := str(JavaScriptBridge.eval("window.location.origin + window.location.pathname"))
			return "Komm in mein Spiel (Three in the Wild): %s?join=%s" % [base, p_code]
		var page := str(JavaScriptBridge.eval("document.referrer || ''"))
		if page != "":
			return "Komm in mein Spiel (Three in the Wild): %s - Code: %s" % [page, p_code]
	return "Three in the Wild - Spiel-Code: %s" % p_code


## In die Zwischenablage kopieren. Im Browser (auch im itch-Iframe) klappt document.execCommand, navigator.clipboard ist dort oft gesperrt.
static func copy_text(text: String) -> bool:
	if OS.has_feature("web"):
		var js := "(function(t){ var ok = false; try { var ta = document.createElement('textarea'); ta.value = t; ta.setAttribute('readonly', ''); ta.style.position = 'fixed'; ta.style.top = '0'; ta.style.opacity = '0'; document.body.appendChild(ta); ta.focus(); ta.select(); ta.setSelectionRange(0, t.length); ok = document.execCommand('copy'); document.body.removeChild(ta); } catch (e) { ok = false; } try { var c = document.querySelector('canvas'); if (c) c.focus(); } catch (e) {} if (!ok && navigator.clipboard) { navigator.clipboard.writeText(t).catch(function(){}); } return ok; })(%s)" % JSON.stringify(text)
		return bool(JavaScriptBridge.eval(js, true))
	DisplayServer.clipboard_set(text)
	return true


static func ensure(tree: SceneTree) -> LobbyNet:
	if instance == null or not is_instance_valid(instance):
		instance = LobbyNet.new()
		instance.name = "LobbyNet"
		tree.root.add_child(instance)
	return instance


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.server_disconnected.connect(func() -> void:
		if active and not in_game:
			_drop("Der Host hat die Lobby verlassen."))
	multiplayer.connected_to_server.connect(func() -> void:
		if not active or is_host:
			return
		if p2p != null:
			p2p.close_signaling()
		rpc_id(1, "hello", my_name, my_char)
		joined.emit())


func reset() -> void:
	active = false
	is_host = false
	code = ""
	players.clear()
	game_started = false
	world_ready = false
	host_ready = false
	in_game = false
	if p2p != null and is_instance_valid(p2p):
		p2p.queue_free()
	p2p = null
	rtc = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null


## Lobby verlassen / abbrechen (zurück zum Anmelden).
func leave() -> void:
	reset()


func _drop(msg: String) -> void:
	reset()
	lost.emit(msg)


func host(p_name: String, p_char: String) -> void:
	reset()
	active = true
	is_host = true
	my_name = p_name
	my_char = p_char
	rtc = WebRTCMultiplayerPeer.new()
	var err := rtc.create_server()
	if err != OK:
		_drop("WebRTC ist hier nicht verfügbar (Fehler %d). Bitte im Browser spielen." % err)
		return
	multiplayer.multiplayer_peer = rtc
	players = [{"id": 1, "name": p_name, "char": p_char}]
	p2p = P2P.new()
	p2p.name = "P2P"
	add_child(p2p)
	p2p.failed.connect(func(msg: String) -> void: _drop(msg))
	p2p.host_ready.connect(func(c: String) -> void:
		code = c
		print("P2P-Code: ", c)
		code_ready.emit(c)
		changed.emit())
	p2p.setup_host(rtc, Game.signal_url)
	changed.emit()


func join(p_code: String, p_name: String, p_char: String) -> void:
	reset()
	active = true
	is_host = false
	my_name = p_name
	my_char = p_char
	code = p_code
	rtc = WebRTCMultiplayerPeer.new()
	var my_id := randi_range(2, 0x3FFFFFFF)
	var err := rtc.create_client(my_id)
	if err != OK:
		_drop("WebRTC ist hier nicht verfügbar (Fehler %d). Bitte im Browser spielen." % err)
		return
	multiplayer.multiplayer_peer = rtc
	p2p = P2P.new()
	p2p.name = "P2P"
	add_child(p2p)
	p2p.failed.connect(func(msg: String) -> void: _drop(msg))
	p2p.setup_client(rtc, my_id, p_code, Game.signal_url)


## Host drückt "Spiel starten".
func request_start() -> void:
	if not is_host:
		return
	game_started = true
	rpc("start_game")
	started.emit()


## Host: die Spielwelt steht, Mitspieler dürfen sich jetzt anmelden.
func world_ready_now() -> void:
	world_ready = true
	if is_host and multiplayer.multiplayer_peer != null:
		rpc("host_world_ready")


func _on_peer_disconnected(id: int) -> void:
	if not is_host:
		return
	for i in range(players.size() - 1, -1, -1):
		if int(players[i]["id"]) == id:
			players.remove_at(i)
	_broadcast()


func _broadcast() -> void:
	changed.emit()
	if multiplayer.multiplayer_peer != null:
		rpc("state", players)


@rpc("any_peer", "reliable")
func hello(p_name: String, p_char: String) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if players.size() >= MAX_PLAYERS:
		rpc_id(id, "rejected", "Das Spiel ist voll (4 Spieler).")
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer != null and (multiplayer.multiplayer_peer as WebRTCMultiplayerPeer).has_peer(id):
				multiplayer.multiplayer_peer.disconnect_peer(id))
		return
	players.append({"id": id, "name": p_name.strip_edges().left(16), "char": p_char.left(16)})
	print("P2P: Lobby ", players.size(), " Spieler")
	_broadcast()
	if game_started:
		# Das Spiel läuft schon: gleich mit in die Welt
		rpc_id(id, "start_game")
		if world_ready:
			rpc_id(id, "host_world_ready")


@rpc("authority", "reliable")
func state(list: Array) -> void:
	if is_host:
		return
	players = list
	changed.emit()


@rpc("authority", "reliable")
func start_game() -> void:
	if is_host:
		return
	started.emit()


@rpc("authority", "reliable")
func host_world_ready() -> void:
	host_ready = true


@rpc("authority", "reliable")
func rejected(msg: String) -> void:
	_drop(msg)
