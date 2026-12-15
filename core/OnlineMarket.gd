extends Node
## The online club is independent of offline slots and locally awarded credits.
signal changed
const DEFAULT_URL := "http://127.0.0.1:8000"
const STATS := ["speed", "shot", "pass", "dribble", "stamina", "tackling"]
var account: Dictionary = {}
var wallet: Dictionary = {}
var board: Dictionary = {}
var endpoint := ""
var status := ""
var busy := false
var selected_player := ""
var selected_kit := ""
var price := 100
var upgrade_index := 0


func _account_path() -> String:
	return "user://market_" + endpoint.sha256_text().left(20) + ".json"


func _id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


func _request(route: String, payload: Dictionary = {}) -> Dictionary:
	var http := HTTPRequest.new()
	add_child(http)
	http.use_threads = true
	http.timeout = 15
	http.max_redirects = 0
	http.body_size_limit = 4000000
	var headers := PackedStringArray(["Content-Type: application/json"])
	if account.has("token"):
		headers.append("Authorization: Bearer " + str(account.token))
	var method := HTTPClient.METHOD_GET if payload.is_empty() else HTTPClient.METHOD_POST
	var body := "" if payload.is_empty() else JSON.stringify(payload)
	var err := http.request(endpoint + route, headers, method, body)
	if err != OK:
		http.queue_free()
		return {"error": error_string(err)}
	var reply: Array = await http.request_completed
	http.queue_free()
	if reply[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "Market unavailable. Refresh to check the latest balance."}
	var raw: PackedByteArray = reply[3]
	var data: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not data is Dictionary:
		return {"error": "Invalid market response."}
	if reply[1] != 200:
		var detail: Variant = data.get("detail")
		return {"error": detail if detail is String else "Invalid order. Check price and item."}
	return data


func _finish(message: String) -> void:
	status = message
	busy = false
	changed.emit()


func connect_club(url: String = DEFAULT_URL) -> void:
	if busy:
		return
	url = url.strip_edges().trim_suffix("/")
	if url != DEFAULT_URL and not url.begins_with("https://"):
		_finish("Use HTTPS or the local development server.")
		return
	busy = true
	status = "Opening club…"
	changed.emit()
	endpoint = url
	account.clear()
	if FileAccess.file_exists(_account_path()):
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(_account_path()))
		if not stored is Dictionary or not stored.has("token") or not stored.has("user_id"):
			_finish("Local club profile could not be read.")
			return
		account = stored
	else:
		var registered := await _request("/auth/register", {"username": "Club_" + _id().left(12)})
		if not registered.has("token") or not registered.has("user_id"):
			_finish(registered.get("error", "Registration failed."))
			return
		account = {"user_id": registered.user_id, "token": registered.token}
		var file := FileAccess.open(_account_path(), FileAccess.WRITE)
		if file == null:
			_finish("Cannot save this club on the device.")
			return
		file.store_string(JSON.stringify(account))
		file.close()
	await _sync("Connected")


func disconnect_club() -> void:
	if busy:
		return
	endpoint = ""
	EconomyGateway.server_url = ""
	account.clear()
	wallet.clear()
	board.clear()
	selected_player = ""
	selected_kit = ""
	_finish("")


func _sync(message: String) -> void:
	var latest := await _request("/wallet/" + str(account.user_id))
	if not latest.has("players") or not latest.has("kits"):
		_finish(latest.get("error", "Update the market service."))
		return
	wallet = latest
	var listings := await _request("/market?user_id=" + str(account.user_id))
	if not listings.has("players") or not listings.has("kits"):
		_finish(listings.get("error", "Cannot refresh listings."))
		return
	board = listings
	EconomyGateway.server_url = endpoint
	if player().is_empty():
		selected_player = ""
	_finish(message)


func player() -> Dictionary:
	for p in wallet.get("players", []):
		if p.id == selected_player and p.status == "OWNED":
			return p
	return {}


func kit() -> Dictionary:
	for item in wallet.get("kits", []):
		if item.id == selected_kit:
			return item.dna
	return {}


func order(action: String, id: String = "") -> void:
	if busy or not account.has("user_id"):
		return
	var uid: String = account.user_id
	var payload := {"buyer_user_id": uid, "listing_id": id, "idempotency_key": _id()}
	var route := ""
	var message := "Updated"
	match action:
		"refresh":
			pass
		"list":
			route = "/market/list"
			payload = {"user_id": uid, "player_id": id, "price_credits": price}
			message = "Player listed"
		"cancel":
			route = "/market/cancel"
			message = "Player returned to your squad"
		"upgrade":
			route = "/players/upgrade"
			payload = {"user_id": uid, "player_id": id, "attribute": STATS[upgrade_index], "idempotency_key": _id()}
			message = "Player upgraded"
		"publish":
			route = "/market/kits"
			payload = {"user_id": uid, "price_credits": price, "dna": ProfileManager.match_kit()}
			message = "Kit published"
		"buy_kit":
			route = "/market/kits/buy"
			message = "Kit added to your club"
		"buy":
			route = "/market/buy"
			message = "Player signed"
		_:
			return
	busy = true
	status = "Updating club…"
	changed.emit()
	if not route.is_empty():
		var response := await _request(route, payload)
		if response.has("error"):
			_finish(response.error)
			return
	await _sync(message)
