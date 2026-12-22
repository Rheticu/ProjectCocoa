class_name StatusRegistry
extends RefCounted

const STATUSES_DIR := "res://data/statuses/"

static var _statuses: Dictionary = {}
static var _loaded: bool = false

static func has_status(id: String) -> bool:
	_ensure_loaded()
	return _statuses.has(id)

static func get_status(id: String) -> StatusDef:
	_ensure_loaded()
	return _statuses.get(id)

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for file_name in ResourceLoader.list_directory(STATUSES_DIR):
		if file_name.ends_with("/"):
			continue
		var res = load(STATUSES_DIR + file_name)
		if not (res is StatusDef):
			continue
		if res.id == "":
			push_error("StatusRegistry: %s no tiene id" % file_name)
			continue
		if _statuses.has(res.id):
			push_error("StatusRegistry: id repetido '%s' en %s" % [res.id, file_name])
			continue
		_statuses[res.id] = res
