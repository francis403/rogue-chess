extends GutTest

const Helper := preload("res://tests/unit/run/run_test_helper.gd")

var dir: String
var path: String


func before_each() -> void:
	dir = Helper.temp_dir("meta_store")
	path = dir + "meta.json"


func after_each() -> void:
	Helper.remove_dir(dir)


func _write(text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_missing_file_gives_defaults() -> void:
	var meta := MetaStore.new(path)
	assert_eq(meta.unlocked_piece_sets, ["standard"] as Array[String])
	assert_eq(meta.unlocked_artifacts, [] as Array[String])
	assert_false(meta.is_piece_set_unlocked("fire"))
	assert_eq(meta.unlocked_piece_pool_options, ["default", "medieval"] as Array[String])
	assert_true(meta.is_piece_pool_option_unlocked("default"))
	assert_false(meta.is_piece_pool_option_unlocked("pawn_horde"))


func test_corrupt_file_gives_defaults() -> void:
	_write("{not json at all")
	var meta := MetaStore.new(path)
	assert_eq(meta.unlocked_piece_sets, ["standard"] as Array[String])
	assert_eq(meta.unlocked_artifacts, [] as Array[String])


func test_unlock_piece_set_persists_and_reports_new() -> void:
	var meta := MetaStore.new(path)
	assert_true(meta.unlock_piece_set("fire"))
	assert_false(meta.unlock_piece_set("fire"), "second unlock is not new")
	assert_false(meta.unlock_piece_set("water"), "unknown set")
	var reloaded := MetaStore.new(path)
	assert_true(reloaded.is_piece_set_unlocked("fire"))
	assert_true(reloaded.is_piece_set_unlocked("standard"))


func test_old_save_without_piece_pool_options_loads_the_defaults() -> void:
	_write(JSON.stringify({"unlocked_piece_sets": ["standard", "fire"], "unlocked_artifacts": []}))
	var meta := MetaStore.new(path)
	assert_true(meta.is_piece_set_unlocked("fire"))
	assert_eq(meta.unlocked_piece_pool_options, ["default", "medieval"] as Array[String])
