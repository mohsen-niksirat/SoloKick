extends Node

signal progress(message: String)
const CACHE := "user://avatars/"
const BASE := "http://127.0.0.1:42841"
var account: Dictionary = {}
var busy := false


static func cache_path(id: String) -> String:
	if id.length() != 32 or not id.is_valid_hex_number(false):
		return ""
	return CACHE + id + ".glb"


static func load_face(id: String) -> Node3D:
	var path := cache_path(id)
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) != OK:
		return null
	return document.generate_scene(state) as Node3D


func _encode(path: String) -> String:
	var image := Image.load_from_file(path)
	if image == null or image.is_empty() or mini(image.get_width(), image.get_height()) < 96:
		return ""
	var longest := maxi(image.get_width(), image.get_height())
	if longest > 1024:
		var ratio := 1024.0 / longest
		image.resize(maxi(1, roundi(image.get_width() * ratio)), maxi(1, roundi(image.get_height() * ratio)), Image.INTERPOLATE_BILINEAR)
	return Marshalls.raw_to_base64(image.save_jpg_to_buffer(0.92))


func _request(route: String, payload: Dictionary = {}, binary := false) -> Dictionary:
	var http := HTTPRequest.new()
	add_child(http)
	http.use_threads = true
	http.timeout = 45
	http.max_redirects = 0
	http.body_size_limit = 800000
	var headers := PackedStringArray(["Content-Type: application/json"])
	if account.has("token"):
		headers.append("Authorization: Bearer " + str(account.token))
	var method := HTTPClient.METHOD_GET if payload.is_empty() else HTTPClient.METHOD_POST
	var body := "" if payload.is_empty() else JSON.stringify(payload)
	var err := http.request(BASE + route, headers, method, body)
	var unavailable := {"reason": "Start the local face service on port 42841 and retry."}
	if err != OK:
		push_warning(error_string(err))
		http.queue_free()
		return unavailable
	var response: Array = await http.request_completed
	http.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		push_warning("Face connection failed (%d)" % response[0])
		return unavailable
	var bytes: PackedByteArray = response[3]
	if response[1] == 200 and binary:
		return {"data": bytes}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary:
		push_warning("Face response code %d" % response[1])
		return unavailable
	if response[1] != 200:
		if response[1] in [401, 403]:
			account.clear()
		var detail: Variant = parsed.get("detail")
		return {"reason": detail if detail is String else "Invalid photo or service response."}
	return parsed


func generate(front: String, side: String) -> Dictionary:
	if busy:
		return {"reason": "Scan already running."}
	busy = true
	var result := await _generate(front, side)
	busy = false
	return result


func _generate(front: String, side: String) -> Dictionary:
	if front == side or not FileAccess.file_exists(front) or not FileAccess.file_exists(side):
		return {"reason": "Choose two different photos."}
	progress.emit("Preparing photos…")
	await get_tree().process_frame
	var a := _encode(front)
	var b := _encode(side)
	if a.is_empty() or b.is_empty():
		return {"reason": "Use clear JPG, PNG or WebP images at least 96 px wide."}
	if account.is_empty():
		var username := "scan_" + Crypto.new().generate_random_bytes(10).hex_encode()
		var registration := await _request("/auth/register", {"username": username})
		if not registration.has("token"):
			return registration
		account = registration
	var submitted := await _request("/avatar/generate", {"user_id": account.user_id, "front_image_b64": a, "side_image_b64": b})
	if not submitted.has("job_id"):
		return submitted
	var query := str(submitted.job_id) + "?user_id=" + str(account.user_id)
	for i in 60:
		progress.emit("Fitting face" + ".".repeat(1 + i % 3))
		await get_tree().create_timer(0.75).timeout
		var result := await _request("/avatar/status/" + query)
		if result.has("reason"):
			return result
		if result.get("status") != "ready":
			continue
		progress.emit("Loading 3D face…")
		var download := await _request("/avatar/model/" + query, {}, true)
		if not download.has("data"):
			return download
		var bytes: PackedByteArray = download.data
		if bytes.size() < 20 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
			return {"reason": "Invalid face model."}
		var id := Crypto.new().generate_random_bytes(16).hex_encode()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
		var file := FileAccess.open(cache_path(id), FileAccess.WRITE)
		if file == null:
			return {"reason": "Cannot save face."}
		file.store_buffer(bytes)
		file.close()
		var face := load_face(id)
		if face == null:
			remove(id)
			return {"reason": "Cannot load face."}
		face.free()
		return {"ok": true, "face_id": id, "skin_tone": result.avatar_dna.skin_tone}
	return {"reason": "Scan timed out. Try again."}


static func remove(id: String) -> void:
	var path := cache_path(id)
	if not path.is_empty() and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
