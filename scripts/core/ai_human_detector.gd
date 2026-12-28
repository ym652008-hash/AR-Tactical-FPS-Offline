extends Node
## Sequential player scan and live target detection.
##
## During the pre-match scan the player points the camera at each connected
## friend in roster order and captures them. The capture stores that player's
## colour and size fingerprint. In the match, a 160x90 thumbnail of the live
## frame is compared against those fingerprints every third frame and the
## matching blobs become the tactical bounding boxes (head 20% / body 80%).

signal scan_prompt_changed(text: String)
signal scan_progress_changed(current: int, total: int)
signal scan_finished
signal detections_updated(detections: Array)

const THUMB_W := 160
const THUMB_H := 90
const CAPTURE_EVERY := 3
const MIN_SATURATION := 0.38
const MIN_VALUE := 0.12
const HUE_MATCH := 0.11
const MIN_BLOB_RATIO := 0.0025

var scan_active: bool = false
var detection_enabled: bool = false
var detections: Array = []

var _queue: Array = []            # [{id, name}]
var _scan_index: int = 0
var _fingerprints: Dictionary = {}  # id -> {hue, sat, value, size}
var _smooth: Dictionary = {}        # id -> Rect2
var _frame_counter: int = 0
var _thumb: Image = null
var _last_fps_guard: float = 60.0
var detect_ms_total: float = 0.0
var detect_calls: int = 0


func begin_scan(roster: Array) -> void:
	_queue.clear()
	for entry in roster:
		var id := int(entry.get("id", -1))
		if id < 0 or id == NetworkManager.local_id():
			continue
		_queue.append({"id": id, "name": str(entry.get("name", "Player"))})
	_scan_index = 0
	scan_active = _queue.size() > 0
	if scan_active:
		_emit_prompt()
	else:
		scan_prompt_changed.emit("مفيش لاعبين للمسح")
		scan_finished.emit()


func _emit_prompt() -> void:
	if _scan_index >= _queue.size():
		scan_active = false
		scan_prompt_changed.emit("المسح اكتمل")
		scan_progress_changed.emit(_queue.size(), _queue.size())
		scan_finished.emit()
		return
	var entry: Dictionary = _queue[_scan_index]
	scan_prompt_changed.emit("امسح اللاعب %d: %s - وجّه الكاميرا واضغط تثبيت" % [_scan_index + 1, entry["name"]])
	scan_progress_changed.emit(_scan_index, _queue.size())


## Captures the current frame for the player the scan is asking for.
func capture_current_target() -> bool:
	if not scan_active or _scan_index >= _queue.size():
		return false
	var entry: Dictionary = _queue[_scan_index]
	var fp := _capture_fingerprint()
	if fp.is_empty():
		return false
	_fingerprints[int(entry["id"])] = fp
	_scan_index += 1
	_emit_prompt()
	return true


func register_fingerprint(player_id: int, color: Color) -> void:
	_fingerprints[player_id] = {
		"hue": color.h,
		"sat": color.s,
		"value": color.v,
		"size": 0.05,
	}


func fingerprint_count() -> int:
	return _fingerprints.size()


func clear_fingerprints() -> void:
	_fingerprints.clear()
	_smooth.clear()
	detections.clear()
	detections_updated.emit(detections)


func set_detection_enabled(enabled: bool) -> void:
	detection_enabled = enabled
	if not enabled:
		detections.clear()
		detections_updated.emit(detections)


func _process(delta: float) -> void:
	if not scan_active and not detection_enabled:
		return
	_last_fps_guard = Engine.get_frames_per_second()
	_frame_counter += 1
	var every := CAPTURE_EVERY
	if _last_fps_guard > 0.0 and _last_fps_guard < 45.0:
		every = CAPTURE_EVERY * 2
	if _frame_counter % every != 0:
		return
	_run_detection()


func _grab_thumbnail() -> Image:
	var vp := get_viewport()
	if vp == null:
		return null
	var tex := vp.get_texture()
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	img.resize(THUMB_W, THUMB_H, Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGB8)
	return img


## The dominant saturated colour in the middle of the frame becomes the fingerprint.
func _capture_fingerprint() -> Dictionary:
	var img := _grab_thumbnail()
	if img == null:
		return {}
	var data := img.get_data()
	var hue_sum := 0.0
	var hue_weight := 0.0
	var sat_sum := 0.0
	var val_sum := 0.0
	var count := 0
	var x0 := int(THUMB_W * 0.28)
	var x1 := int(THUMB_W * 0.72)
	var y0 := int(THUMB_H * 0.22)
	var y1 := int(THUMB_H * 0.82)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var i := (y * THUMB_W + x) * 3
			var c := Color8(data[i], data[i + 1], data[i + 2])
			if c.s < MIN_SATURATION or c.v < MIN_VALUE:
				continue
			hue_sum += c.h
			hue_weight += c.s
			sat_sum += c.s
			val_sum += c.v
			count += 1
	if count < 12:
		return {}
	var px_ratio := float(count) / float(THUMB_W * THUMB_H)
	return {
		"hue": fposmod(hue_sum / maxf(float(count), 1.0), 1.0),
		"sat": sat_sum / float(count),
		"value": val_sum / float(count),
		"size": px_ratio,
		"weight": hue_weight,
	}


func _run_detection() -> void:
	if _fingerprints.is_empty():
		return
	var _t0 := Time.get_ticks_usec()
	var img := _grab_thumbnail()
	if img == null:
		return
	var data := img.get_data()
	var ids: Array = _fingerprints.keys()
	var min_x: Array = []
	var min_y: Array = []
	var max_x: Array = []
	var max_y: Array = []
	var hits: Array = []
	for i in ids.size():
		min_x.append(THUMB_W)
		min_y.append(THUMB_H)
		max_x.append(-1)
		max_y.append(-1)
		hits.append(0)

	for y in THUMB_H:
		for x in THUMB_W:
			var i := (y * THUMB_W + x) * 3
			var c := Color8(data[i], data[i + 1], data[i + 2])
			if c.s < MIN_SATURATION or c.v < MIN_VALUE:
				continue
			var best := -1
			var best_d := HUE_MATCH
			for k in ids.size():
				var fp: Dictionary = _fingerprints[ids[k]]
				var dh: float = absf(c.h - float(fp["hue"]))
				if dh > 0.5:
					dh = 1.0 - dh
				var dv: float = absf(c.v - float(fp["value"])) * 0.5
				var ds: float = absf(c.s - float(fp["sat"])) * 0.8
				var d: float = dh + dv + ds
				if d < best_d:
					best_d = d
					best = k
			if best >= 0:
				hits[best] = int(hits[best]) + 1
				min_x[best] = mini(int(min_x[best]), x)
				min_y[best] = mini(int(min_y[best]), y)
				max_x[best] = maxi(int(max_x[best]), x)
				max_y[best] = maxi(int(max_y[best]), y)

	var result: Array = []
	for k in ids.size():
		var hit_count := int(hits[k])
		var ratio := float(hit_count) / float(THUMB_W * THUMB_H)
		if hit_count < 10 or ratio < MIN_BLOB_RATIO:
			continue
		var registered := maxf(float(_fingerprints[ids[k]]["size"]), 0.004)
		if ratio > registered * 6.0:
			continue
		var rect := Rect2(
			float(min_x[k]) / THUMB_W,
			float(min_y[k]) / THUMB_H,
			float(int(max_x[k]) - int(min_x[k]) + 1) / THUMB_W,
			float(int(max_y[k]) - int(min_y[k]) + 1) / THUMB_H)
		if rect.size.x < 0.02 or rect.size.y < 0.02:
			continue
		var prev: Rect2 = _smooth.get(ids[k], rect)
		var smoothed := Rect2(prev.position.lerp(rect.position, 0.45), prev.size.lerp(rect.size, 0.72))
		_smooth[ids[k]] = smoothed
		var head := Rect2(smoothed.position, Vector2(smoothed.size.x, smoothed.size.y * 0.2))
		var body := Rect2(
			Vector2(smoothed.position.x, smoothed.position.y + smoothed.size.y * 0.2),
			Vector2(smoothed.size.x, smoothed.size.y * 0.8))
		result.append({
			"id": ids[k],
			"name": NetworkManager.player_name_of(int(ids[k])),
			"rect": smoothed,
			"head_rect": head,
			"body_rect": body,
			"confidence": clampf(ratio / maxf(float(_fingerprints[ids[k]]["size"]), 0.01), 0.0, 1.0),
		})
	detections = result
	detect_ms_total += float(Time.get_ticks_usec() - _t0) / 1000.0
	detect_calls += 1
	detections_updated.emit(detections)


## Turns a normalised detection rect into a screen rect for the HUD.
func rect_to_screen(rect: Rect2, viewport_size: Vector2) -> Rect2:
	return Rect2(rect.position * viewport_size, rect.size * viewport_size)
