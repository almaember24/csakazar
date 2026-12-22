class_name LanDiscovery
extends Node
## Finds ATLAS AR servers on the local network.
## 1) UDP broadcast (fast). 2) If nothing answers (iOS blocks broadcast,
## some routers filter it), an HTTP sweep of the local /24 subnet.

signal servers_changed(servers: Dictionary)
signal finished

const UDP_PORT := 8081
const HTTP_PORT := 8080
const PROBE := "ATLAS_DISCOVER_V1"
const PARALLEL := 32

var servers: Dictionary = {}  # ws url -> info
var scanning := false
var _udp: PacketPeerUDP
var _time := 0.0
var _queue: Array = []
var _active := 0
var _sweeping := false


func scan() -> void:
	if scanning:
		return
	scanning = true
	_sweeping = false
	_time = 0.0
	servers.clear()
	servers_changed.emit(servers)
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	_udp.bind(0)
	_send_probes()


func _prefixes() -> Array:
	var out: Array = []
	for ip in IP.get_local_addresses():
		var p := ip.split(".")
		if p.size() != 4:
			continue
		var private_ip := ip.begins_with("192.168.") or ip.begins_with("10.") \
			or (p[0] == "172" and int(p[1]) >= 16 and int(p[1]) <= 31)
		var prefix := "%s.%s.%s." % [p[0], p[1], p[2]]
		if private_ip and not out.has(prefix):
			out.append(prefix)
	return out


func _send_probes() -> void:
	var targets: Array = ["255.255.255.255"]
	for prefix in _prefixes():
		targets.append(prefix + "255")
	for t in targets:
		_udp.set_dest_address(t, UDP_PORT)
		_udp.put_packet(PROBE.to_utf8_buffer())


func _process(delta: float) -> void:
	if not scanning:
		return
	_time += delta
	while _udp != null and _udp.get_available_packet_count() > 0:
		var raw := _udp.get_packet().get_string_from_utf8()
		_add(_udp.get_packet_ip(), JSON.parse_string(raw))
	if not _sweeping and _time > 1.5:
		if servers.is_empty():
			_start_sweep()
		else:
			_finish()
	elif _sweeping:
		while _active < PARALLEL and not _queue.is_empty():
			_probe_http(_queue.pop_back())
		if _active == 0 and _queue.is_empty():
			_finish()


func _start_sweep() -> void:
	_sweeping = true
	_queue.clear()
	for prefix in _prefixes():
		for i in range(1, 255):
			_queue.append(prefix + str(i))


func _probe_http(ip: String) -> void:
	var req := HTTPRequest.new()
	req.timeout = 1.2
	add_child(req)
	_active += 1
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		_active -= 1
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			_add(ip, JSON.parse_string(body.get_string_from_utf8()))
		req.queue_free()
	)
	if req.request("http://%s:%d/api/lan" % [ip, HTTP_PORT]) != OK:
		_active -= 1
		req.queue_free()


func _add(ip: String, info: Variant) -> void:
	if typeof(info) != TYPE_DICTIONARY or info.get("service", "") != "atlas-ar-backend":
		return
	servers["ws://%s:%d/ws" % [ip, int(info.get("port", HTTP_PORT))]] = info
	servers_changed.emit(servers)


func _finish() -> void:
	scanning = false
	if _udp != null:
		_udp.close()
		_udp = null
	finished.emit()
