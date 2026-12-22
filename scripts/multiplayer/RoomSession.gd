class_name RoomSession
extends Node
## Szoba + signaling a Workerrel; a játékadat a P2PLink-en megy (self.link).
signal room_created(code: String)
signal failed(reason: String)
var base_url := "https://atlas-ar-network.apakutya111.workers.dev"
var link := P2PLink.new()
var _ws: WebSocketPeer
var _hello := {}
var _sent := false
var my_id := ""

func _ready() -> void:
	add_child(link)
	link.outgoing_signal.connect(func(id: String, d: Dictionary):
		_put({"type": "signal", "to": id, "signalType": d.kind, "payload": d}))

func create_room() -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(_r, status: int, _h, body: PackedByteArray):
		http.queue_free()
		var d = JSON.parse_string(body.get_string_from_utf8())
		if status != 201 or not d is Dictionary:
			failed.emit("create_failed_%d" % status)
			return
		room_created.emit(d.roomCode)
		_open(d.roomCode, {"type": "hello", "role": "host", "token": d.hostToken}))
	if http.request(base_url + "/rooms", [], HTTPClient.METHOD_POST) != OK:
		failed.emit("create_failed")

func join_room(code: String) -> void:
	_open(code.strip_edges().to_upper(), {"type": "hello", "role": "client"})

func _open(code: String, hello: Dictionary) -> void:
	_hello = hello
	_sent = false
	_ws = WebSocketPeer.new()
	if _ws.connect_to_url(base_url.replace("http", "ws") + "/rooms/" + code + "/ws") != OK:
		failed.emit("connect_failed")

func _put(d: Dictionary) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(d))

func _process(_delta: float) -> void:
	if not _ws:
		return
	_ws.poll()
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and not _sent:
		_sent = true
		_put(_hello)
	while _ws.get_available_packet_count() > 0:
		var d = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if not d is Dictionary:
			continue
		match str(d.get("type", "")):
			"joined":
				my_id = str(d.peerId)
				if d.role == "client":
					link.add_peer(d.hostPeerId, false)
			"peer-joined":
				link.add_peer(d.peerId, true)
			"peer-left":
				link.remove_peer(d.peerId)
			"signal":
				if d.payload is Dictionary:
					link.handle_signal(d.from, d.payload)
			"error":
				failed.emit(str(d.get("error", "")))
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_ws = null
		failed.emit("signaling_closed")

func leave() -> void:
	if _ws:
		_ws.close()
		_ws = null
	for id in link._peers.keys():
		link.remove_peer(id)
