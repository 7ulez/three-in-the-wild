class_name P2P
extends Node
## Mehrspieler ohne eigenen Server: WebRTC direkt zwischen den Browsern.
## Nur zum Verbindungsaufbau (Signaling) wird ein PeerJS-Broker gebraucht - standardmäßig der kostenlose
## öffentliche (0.peerjs.com). Danach läuft der Spielverkehr direkt von Browser zu Browser.
## Der Host bekommt einen Code (z. B. HECHT-4821); wer ihn kennt, kann beitreten (kein Passwort).

signal host_ready(code: String)
signal failed(msg: String)

const DEFAULT_SIGNAL: String = "wss://0.peerjs.com/peerjs?key=peerjs"
const WORDS: Array = ["HECHT", "FUCHS", "BIBER", "ELCH", "LUCHS", "WOLF", "OTTER", "DACHS", "REH", "FORELLE", "ZANDER", "KARPFEN",
	"ADLER", "UHU", "FALKE", "MARDER", "IGEL", "BAER", "ANGEL", "ZELT", "LAGER", "FEUER", "KANU", "WALD", "NEBEL", "MOOS"]
const HEARTBEAT_S: float = 5.0
const CONNECT_TIMEOUT_S: float = 30.0

var rtc: WebRTCMultiplayerPeer
var is_host: bool = false
var code: String = ""
var host_peer: String = ""            # Signaling-ID des Hosts (Client)
var _ws: WebSocketPeer = WebSocketPeer.new()
var _my_sig: String = ""
var _token: String = ""
var _open: bool = false
var _was_open: bool = false
var _retrying: bool = false
var _hb: float = 0.0
var _ws_started: bool = false
var _retry: int = 0
var _conns: Dictionary = {}           # Signaling-ID -> WebRTCPeerConnection
var _my_net_id: int = 0               # Client: meine Multiplayer-ID
var _t: float = 0.0
var _done: bool = false
var _signal_url: String = DEFAULT_SIGNAL


static func new_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%s-%d" % [WORDS[rng.randi() % WORDS.size()], rng.randi_range(1000, 9999)]


## Eingabe säubern: Leerzeichen/Link weg, Großschreibung, "hecht 4821" -> "HECHT-4821".
static func normalize(raw: String) -> String:
	var s := raw.strip_edges()
	if s.contains("join="):
		s = s.get_slice("join=", 1).get_slice("&", 0).get_slice("#", 0)
	s = s.uri_decode().to_upper().replace(" ", "-").replace("_", "-")
	return s


static func sig_id(c: String) -> String:
	return "tiw-" + c.to_lower()


static func ice() -> Dictionary:
	return {"iceServers": [
		{"urls": ["stun:stun.l.google.com:19302"]},
		{"urls": ["turn:eu-0.turn.peerjs.com:3478", "turn:us-0.turn.peerjs.com:3478"], "username": "peerjs", "credential": "peerjsp"},
	]}


func setup_host(p_rtc: WebRTCMultiplayerPeer, p_signal: String = "") -> void:
	rtc = p_rtc
	is_host = true
	if p_signal != "":
		_signal_url = p_signal
	code = new_code()
	_connect_ws(sig_id(code))


func setup_client(p_rtc: WebRTCMultiplayerPeer, p_net_id: int, p_code: String, p_signal: String = "") -> void:
	rtc = p_rtc
	is_host = false
	_my_net_id = p_net_id
	code = p_code
	host_peer = sig_id(p_code)
	if p_signal != "":
		_signal_url = p_signal
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_connect_ws("tiw-c-%08x%04x" % [rng.randi(), rng.randi() & 0xffff])


func _connect_ws(id: String) -> void:
	_my_sig = id
	if _token == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		_token = "%08x%08x" % [rng.randi(), rng.randi()]
	var url := "%s&id=%s&token=%s" % [_signal_url, id, _token]
	_ws = WebSocketPeer.new()
	_open = false
	if _ws.connect_to_url(url) != OK:
		_fail("Der Vermittlungsdienst ist nicht erreichbar.")
		return
	_ws_started = true


func _process(delta: float) -> void:
	if _done or not _ws_started:
		return
	_t += delta
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while _ws.get_available_packet_count() > 0:
				_on_message(_ws.get_packet().get_string_from_utf8())
				if _done:
					return
			if _open:
				_hb -= delta
				if _hb <= 0.0:
					_hb = HEARTBEAT_S
					_send({"type": "HEARTBEAT"})
		WebSocketPeer.STATE_CLOSED:
			if is_host and _was_open:
				# Verbindung zum Broker verloren: neu anmelden (gleiche ID und Token), laufende Spiele bleiben bestehen
				if not _retrying:
					_retrying = true
					_ws_started = false
					get_tree().create_timer(3.0).timeout.connect(func() -> void:
						_retrying = false
						if not _done:
							_connect_ws(_my_sig))
			elif not _open:
				_fail("Der Vermittlungsdienst ist nicht erreichbar.")
			elif not is_host and not _rtc_connected():
				_fail("Verbindung zum Vermittlungsdienst verloren.")
	if not is_host and not _done and _open and _t > CONNECT_TIMEOUT_S and not _rtc_connected():
		_fail("Keine Verbindung zum Host möglich (Code richtig? Host noch online?).")


func _rtc_connected() -> bool:
	return rtc != null and rtc.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _send(d: Dictionary) -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(d))


func _fail(msg: String) -> void:
	if _done:
		return
	_done = true
	failed.emit(msg)


func _on_message(text: String) -> void:
	var m: Variant = JSON.parse_string(text)
	if not (m is Dictionary):
		return
	var type := str(m.get("type", ""))
	var src := str(m.get("src", ""))
	var payload: Variant = m.get("payload", {})
	match type:
		"OPEN":
			_open = true
			_was_open = true
			_hb = HEARTBEAT_S
			_t = 0.0
			if is_host:
				host_ready.emit(code)
			elif _conns.is_empty():
				_client_start()
		"ID-TAKEN":
			if is_host and _retry < 8:
				_retry += 1
				_token = ""
				code = new_code()
				_connect_ws(sig_id(code))
			else:
				_fail("Der Spiel-Code ist bereits vergeben.")
		"ERROR":
			_fail("Vermittlungsdienst: %s" % (str((payload as Dictionary).get("msg", "Fehler")) if payload is Dictionary else "Fehler"))
		"EXPIRE":
			if not is_host and not _rtc_connected():
				_fail("Diesen Code gibt es nicht (mehr). Läuft das Spiel noch?")
		"OFFER":
			if is_host and payload is Dictionary:
				_host_on_offer(src, payload)
		"ANSWER":
			if not is_host and payload is Dictionary and _conns.has(src):
				(_conns[src] as WebRTCPeerConnection).set_remote_description("answer", str(payload.get("sdp", "")))
		"CANDIDATE":
			if payload is Dictionary and _conns.has(src):
				var c: Dictionary = payload
				(_conns[src] as WebRTCPeerConnection).add_ice_candidate(str(c.get("sdpMid", "")), int(c.get("sdpMLineIndex", 0)), str(c.get("candidate", "")))
		"LEAVE":
			pass


func _new_conn(dst: String) -> WebRTCPeerConnection:
	var conn := WebRTCPeerConnection.new()
	conn.initialize(ice())
	conn.ice_candidate_created.connect(func(media: String, index: int, cname: String) -> void:
		_send({"type": "CANDIDATE", "dst": dst, "payload": {"candidate": cname, "sdpMid": media, "sdpMLineIndex": index}}))
	_conns[dst] = conn
	return conn


# ---------- Client ----------

func _client_start() -> void:
	var conn := _new_conn(host_peer)
	conn.session_description_created.connect(func(type: String, sdp: String) -> void:
		conn.set_local_description(type, sdp)
		if type == "offer":
			_send({"type": "OFFER", "dst": host_peer, "payload": {"sdp": sdp, "type": "offer", "net_id": _my_net_id}}))
	rtc.add_peer(conn, 1)
	conn.create_offer()


# ---------- Host ----------

func _host_on_offer(src: String, payload: Dictionary) -> void:
	var nid := int(payload.get("net_id", 0))
	if nid < 2 or nid > 0x3FFFFFFF or rtc.has_peer(nid):
		return
	if _conns.has(src):
		return
	var conn := _new_conn(src)
	conn.session_description_created.connect(func(type: String, sdp: String) -> void:
		conn.set_local_description(type, sdp)
		if type == "answer":
			_send({"type": "ANSWER", "dst": src, "payload": {"sdp": sdp, "type": "answer"}}))
	rtc.add_peer(conn, nid)
	conn.set_remote_description("offer", str(payload.get("sdp", "")))
	# Hängt ein Beitritt länger als 40 s, wird er wieder entfernt
	get_tree().create_timer(40.0).timeout.connect(func() -> void:
		if rtc != null and rtc.has_peer(nid) and conn.get_connection_state() != WebRTCPeerConnection.STATE_CONNECTED:
			rtc.remove_peer(nid)
		_conns.erase(src))


## Client: Verbindung steht, Broker wird nicht mehr gebraucht.
func close_signaling() -> void:
	_done = true
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.close()


func _exit_tree() -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.close()
