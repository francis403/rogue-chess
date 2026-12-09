class_name MetaStore
extends RefCounted
## Unlocks that persist between runs (D38). Loads on creation; every unlock saves.
## A missing or corrupt file falls back to the defaults and never crashes.

const DEFAULT_PATH := "user://meta.json"

var path: String
var unlocked_piece_sets: Array[String] = []
var unlocked_artifacts: Array[String] = []
## D99: saved as "unlocked_piece_pool_options"; a save without it keeps the defaults.
var unlocked_piece_pool_options: Array[String] = []
## Compendium: ids the player has come across, per kind ("cards", "artifacts",
## "pieces"). Saved as "seen"; a save without it starts empty.
var seen: Dictionary = {}


func _init(file_path: String = DEFAULT_PATH) -> void:
	path = file_path
	load_from_disk()


func is_piece_set_unlocked(set_id: String) -> bool:
	return unlocked_piece_sets.has(set_id)


func is_artifact_unlocked(artifact_id: String) -> bool:
	return unlocked_artifacts.has(artifact_id)


func is_piece_pool_option_unlocked(piece_pool_option_id: String) -> bool:
	return unlocked_piece_pool_options.has(piece_pool_option_id)


func is_seen(kind: String, id: String) -> bool:
	return seen.has(kind) and (seen[kind] as Array).has(id)


## Records the known `ids` of `kind` not seen before; saves once if any were new.
## Returns true if anything was added. Unknown kinds and ids are ignored.
func mark_seen(kind: String, ids: Array) -> bool:
	if not seen.has(kind):
		return false
	var before: int = (seen[kind] as Array).size()
	_merge_known(seen[kind], ids, known_ids(kind))
	if (seen[kind] as Array).size() == before:
		return false
	save()
	return true


## Every id of `kind` in config order (the Compendium lists them all).
static func known_ids(kind: String) -> Array[String]:
	var ids: Array[String] = []
	match kind:
		"cards":
			ids.assign(GameConfig.data("cards").keys())
		"artifacts":
			ids.assign(GameConfig.data("artifacts")["artifacts"].keys())
		"pieces":
			ids.assign(GameConfig.data("pieces").keys())
	return ids


## Returns true if the set was newly unlocked.
func unlock_piece_set(set_id: String) -> bool:
	if not _known_piece_sets().has(set_id) or unlocked_piece_sets.has(set_id):
		return false
	unlocked_piece_sets.append(set_id)
	save()
	return true


## Returns true if the piece pool option was newly unlocked (D94).
func unlock_piece_pool_option(piece_pool_option_id: String) -> bool:
	if not _known_piece_pool_options().has(piece_pool_option_id) or unlocked_piece_pool_options.has(piece_pool_option_id):
		return false
	unlocked_piece_pool_options.append(piece_pool_option_id)
	save()
	return true


## Unlocks one random locked artifact from the pool and returns its id ("" if none left).
func unlock_random_artifact(rng: RandomNumberGenerator) -> String:
	var locked: Array[String] = []
	for artifact_id in _artifact_pool():
		if not unlocked_artifacts.has(artifact_id):
			locked.append(artifact_id)
	if locked.is_empty():
		return ""
	var picked := locked[rng.randi_range(0, locked.size() - 1)]
	unlocked_artifacts.append(picked)
	save()
	return picked


func reset_to_defaults() -> void:
	unlocked_piece_sets.clear()
	for set_id in GameConfig.data("piece_sets")["default_unlocked"]:
		unlocked_piece_sets.append(String(set_id))
	unlocked_artifacts.clear()
	unlocked_piece_pool_options.clear()
	for piece_pool_option_id in GameConfig.data("piece_pool_options")["default_unlocked"]:
		unlocked_piece_pool_options.append(String(piece_pool_option_id))
	seen.clear()
	for kind in ["cards", "artifacts", "pieces"]:
		var ids: Array[String] = []
		seen[kind] = ids


func load_from_disk() -> void:
	reset_to_defaults()
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return
	var saved: Dictionary = json.data
	_merge_known(unlocked_piece_sets, saved.get("unlocked_piece_sets", []), _known_piece_sets())
	_merge_known(unlocked_artifacts, saved.get("unlocked_artifacts", []), _artifact_pool())
	_merge_known(unlocked_piece_pool_options, saved.get("unlocked_piece_pool_options", []), _known_piece_pool_options())
	var saved_seen: Variant = saved.get("seen", {})
	if saved_seen is Dictionary:
		for kind: String in seen:
			_merge_known(seen[kind], saved_seen.get(kind, []), known_ids(kind))


func save() -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({
		"unlocked_piece_sets": unlocked_piece_sets,
		"unlocked_artifacts": unlocked_artifacts,
		"unlocked_piece_pool_options": unlocked_piece_pool_options,
		"seen": seen,
	}, "  "))
	file.close()
	return true


func _merge_known(target: Array[String], saved_ids: Variant, known_ids: Array[String]) -> void:
	if not saved_ids is Array:
		return
	for saved_id in saved_ids:
		if saved_id is String and known_ids.has(saved_id) and not target.has(saved_id):
			target.append(saved_id)


func _known_piece_sets() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(GameConfig.data("piece_sets")["sets"].keys())
	return ids


func _artifact_pool() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(GameConfig.data("artifacts")["unlock_pool"])
	return ids


func _known_piece_pool_options() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(GameConfig.data("piece_pool_options")["options"].keys())
	return ids
