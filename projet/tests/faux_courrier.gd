extends Node
## Faux service de messages pour les essais : mêmes adresses et mêmes réponses que ntfy, dans le même programme.

var port := 8093                         # un par essai : ils peuvent tourner en même temps
var rows: Array = []                     # {id, time, event, topic, message}
var posts := 0
var down := false                        # ne répond plus que des refus
var _tcp := TCPServer.new()
var _calls: Array = []                   # [connexion, reçu]
var _closing: Array = []                 # [connexion, images avant de raccrocher]
var _next := 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("RG_RENDEZVOUS", "http://127.0.0.1:%d" % port)
	_tcp.listen(port, "127.0.0.1")


func _process(_delta: float) -> void:
	while _tcp.is_connection_available():
		_calls.append([_tcp.take_connection(), PackedByteArray()])
	for c: Array in _calls.duplicate():
		var peer: StreamPeerTCP = c[0]
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_calls.erase(c)
			continue
		if peer.get_available_bytes() > 0:
			var got: PackedByteArray = c[1]
			got.append_array(peer.get_data(peer.get_available_bytes())[1])
			c[1] = got
		var bytes: PackedByteArray = c[1]
		var cut := bytes.get_string_from_ascii().find("\r\n\r\n")
		if cut < 0:
			continue
		var head := bytes.slice(0, cut).get_string_from_ascii()
		var size := 0
		for line in head.split("\r\n"):
			if line.to_lower().begins_with("content-length:"):
				size = line.get_slice(":", 1).to_int()
		if bytes.size() < cut + 4 + size:
			continue
		var out := _answer(head.get_slice(" ", 0), head.get_slice(" ", 1), bytes.slice(cut + 4, cut + 4 + size).get_string_from_utf8())
		var body := out.to_utf8_buffer()
		peer.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % ["429 Too Many Requests" if down else "200 OK", body.size()]).to_utf8_buffer() + body)
		_calls.erase(c)
		_closing.append([peer, 30])
	for c: Array in _closing.duplicate():
		c[1] -= 1
		if c[1] <= 0:
			(c[0] as StreamPeerTCP).disconnect_from_host()
			_closing.erase(c)


func _answer(verb: String, path: String, body: String) -> String:
	if down:
		return "{}"
	if verb == "POST":
		posts += 1
		var row := {"id": "m%d" % _next, "time": int(Time.get_unix_time_from_system()), "event": "message", "topic": path.trim_prefix("/"), "message": body}
		_next += 1
		rows.append(row)
		return JSON.stringify(row) + "\n"
	var places := path.trim_prefix("/").get_slice("/", 0).split(",")
	var since := path.get_slice("since=", 1).to_int()
	var out := ""
	for r: Dictionary in rows:
		if r.topic in places and int(r.time) >= since:
			out += JSON.stringify(r) + "\n"
	return out
