class_name P2PLink
extends Node
## Host-központú WebRTC kapcsolat. Signaling-független: a kimenő jelzés az
## outgoing_signal, a bejövő a handle_signal(). A Worker-adapter még hiányzik.
signal outgoing_signal(peer_id: String, data: Dictionary)
signal peer_open(peer_id: String)
signal peer_lost(peer_id: String)
signal message(peer_id: String, data: Dictionary)

const MAX_PACKET := 8192
var ice := {"iceServers": [{"urls": ["stun:stun.cloudflare.com:3478"]}]}
var _peers := {} # id -> {pc, ch, open}

func add_peer(id: String, offerer: bool) -> Error:
	remove_peer(id)
	var pc := WebRTCPeerConnection.new()
	var err := pc.initialize(ice)
	if err != OK:
		return err
	pc.session_description_created.connect(func(type: String, sdp: String):
		pc.set_local_description(type, sdp)
		outgoing_signal.emit(id, {"kind": type, "sdp": sdp}))
	pc.ice_candidate_created.connect(func(mid: String, index: int, cand: String):
		outgoing_signal.emit(id, {"kind": "ice", "mid": mid, "index": index, "candidate": cand}))
	var ch := pc.create_data_channel("game", {"negotiated": true, "id": 1})
	if ch == null:
		return ERR_UNAVAILABLE
	_peers[id] = {"pc": pc, "ch": ch, "open": false}
	return pc.create_offer() if offerer else OK

func handle_signal(id: String, d: Dictionary) -> void:
	if not _peers.has(id):
		return
	var pc: WebRTCPeerConnection = _peers[id].pc
	match str(d.get("kind", "")):
		"offer", "answer":
			pc.set_remote_description(d.kind, str(d.get("sdp", "")))
		"ice":
			pc.add_ice_candidate(str(d.get("mid", "")), int(d.get("index", 0)), str(d.get("candidate", "")))

func send(id: String, data: Dictionary) -> bool:
	if not _peers.has(id) or not _peers[id].open:
		return false
	return _peers[id].ch.put_packet(JSON.stringify(data).to_utf8_buffer()) == OK

func remove_peer(id: String) -> void:
	if _peers.has(id):
		_peers[id].pc.close()
		_peers.erase(id)

func _process(_delta: float) -> void:
	for id in _peers.keys():
		if not _peers.has(id):
			continue
		var p: Dictionary = _peers[id]
		p.pc.poll()
		var state: int = p.ch.get_ready_state()
		if state == WebRTCDataChannel.STATE_OPEN and not p.open:
			p.open = true
			peer_open.emit(id)
		while p.ch.get_available_packet_count() > 0:
			var raw: PackedByteArray = p.ch.get_packet()
			if raw.size() > MAX_PACKET:
				continue
			var d = JSON.parse_string(raw.get_string_from_utf8())
			if d is Dictionary:
				message.emit(id, d)
		if p.pc.get_connection_state() in [WebRTCPeerConnection.STATE_FAILED, WebRTCPeerConnection.STATE_CLOSED] or state == WebRTCDataChannel.STATE_CLOSED:
			remove_peer(id)
			peer_lost.emit(id)
