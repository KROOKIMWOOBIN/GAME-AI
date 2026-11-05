extends RefCounted
const Content = preload("res://game/core/content.gd")
const VERSION = 1
var path: String
var recovered = false
var error = ""
var last_saved_at: int = 0

func _init(save_path: String = "user://ember-oath.json"):
	path = save_path

func valid(payload) -> bool:
	if not payload is Dictionary or payload.get("version", 0) != VERSION: return false
	if not payload.get("meta") is Dictionary or not payload.get("run") is Dictionary: return false
	if not payload.get("phase", "") in ["town", "blessing", "map", "combat", "reward", "event", "rest", "shop", "result", "deck_choice"]: return false
	if not typeof(payload.meta.get("embers")) in [TYPE_INT, TYPE_FLOAT]: return false
	if not payload.meta.get("unlocks") is Array or not payload.meta.get("settled") is Array: return false
	if not payload.has("serial") or not payload.has("mute"): return false
	if payload.phase != "town":
		for key in ["id","hp","max_hp","rng","map","deck","quest","act","depth","settled"]:
			if not payload.run.has(key): return false
		if not payload.run.rng is Dictionary or not payload.run.map is Array: return false
		if payload.phase == "combat":
			if not payload.run.get("combat") is Dictionary: return false
			for key in ["hero","hand","draw","discard","exhaust","enemies","energy","phase","policy_rng"]:
				if not payload.run.combat.has(key): return false
	return true

func read_one(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path): return {}
	var parser = JSON.new()
	if parser.parse(FileAccess.get_file_as_string(file_path)) != OK: return {}
	var envelope = parser.data
	if not envelope is Dictionary or not envelope.get("payload") is String: return {}
	if envelope.get("checksum", "") != envelope.payload.sha256_text(): return {}
	if parser.parse(envelope.payload) != OK: return {}
	var payload = Content.normalize(parser.data)
	return payload if valid(payload) else {}

func load_game() -> Dictionary:
	recovered = false
	error = ""
	last_saved_at = 0
	var current = read_one(path)
	if not current.is_empty():
		last_saved_at = FileAccess.get_modified_time(path)
		return current
	var backup = read_one(path + ".bak")
	if not backup.is_empty():
		recovered = true
		last_saved_at = FileAccess.get_modified_time(path + ".bak")
		return backup
	if FileAccess.file_exists(path):
		error = "저장 데이터를 읽을 수 없어 새 기록을 시작합니다. 원본은 .corrupt 파일로 보관했습니다."
		DirAccess.copy_absolute(path, path + ".corrupt")
	return {}

func save_game(payload: Dictionary) -> bool:
	var serialized = JSON.stringify(payload)
	var file = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		error = "저장할 수 없습니다: " + error_string(FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify({"payload":serialized, "checksum":serialized.sha256_text()}))
	file.flush()
	file.close()
	if read_one(path + ".tmp").is_empty():
		error = "저장 데이터 검증 실패"
		return false
	# Never replace a good backup with a corrupt primary.
	if not read_one(path).is_empty():
		var backup_result = ERR_FILE_CANT_WRITE if DirAccess.dir_exists_absolute(path + ".bak") else DirAccess.copy_absolute(path, path + ".bak")
		if backup_result != OK:
			error = "백업을 만들 수 없어 기존 저장을 유지했습니다: " + error_string(backup_result)
			return false
	var result = DirAccess.rename_absolute(path + ".tmp", path)
	if result != OK:
		error = "저장 교체 실패: " + error_string(result)
		return false
	error = ""
	recovered = false
	last_saved_at = FileAccess.get_modified_time(path)
	return true
