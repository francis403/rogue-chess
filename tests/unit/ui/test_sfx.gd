extends GutTest
## Sfx autoload: streams, buses, voice limiting, volumes and automatic button sounds.

const TestTmp := preload("res://tests/hooks/test_tmp.gd")
## This process's own temp folder (parallel test runs never share files).
var TMP_DIR := TestTmp.root()
var TMP_SETTINGS := TMP_DIR + "sfx_settings.json"

var _old_settings_path: String


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	_old_settings_path = Settings.path
	Settings.use_path(TMP_SETTINGS)


func after_each() -> void:
	Settings.use_path(_old_settings_path)
	DirAccess.remove_absolute(TMP_SETTINGS)


func _audio() -> Dictionary:
	return GameConfig.data("ux")["audio"]


func test_every_configured_id_is_a_loaded_stream() -> void:
	for section: String in ["sounds", "music"]:
		for id: String in _audio()[section]:
			assert_true(Sfx.has_sound(id), "%s has a stream" % id)


func test_every_bus_volume_follows_settings() -> void:
	var levels := {"master_volume": 0.3, "music_volume": 0.6, "sfx_volume": 0.15, "ui_volume": 0.9}
	for key: String in levels:
		Settings.set_value(key, levels[key])
	assert_almost_eq(AudioServer.get_bus_volume_db(0), Sfx.volume_to_db(0.3), 0.001, "Master")
	for bus: String in Sfx.BUS_SETTINGS:
		var expected := Sfx.volume_to_db(levels[Sfx.BUS_SETTINGS[bus]])
		assert_almost_eq(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus)), expected, 0.001, bus)
	assert_gt(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("UI")), AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")), "louder slider, louder bus")


func test_release_all_drops_every_stream_so_quitting_leaks_nothing() -> void:
	Sfx.play_music("music_menu")
	Sfx._last_played.erase("capture")
	assert_true(Sfx.play("capture"))
	var holding := Sfx.get_children().filter(func(p: Node) -> bool: return p is AudioStreamPlayer and p.stream != null)
	assert_gt(holding.size(), 0, "players hold streams while sounding")
	Sfx.release_all()
	for player: Node in Sfx.get_children():
		if player is AudioStreamPlayer:
			assert_null((player as AudioStreamPlayer).stream, "%s let go of its stream" % player.name)
			assert_false((player as AudioStreamPlayer).playing)
	assert_eq(Sfx.current_music(), "", "music is stopped")
	assert_false(get_tree().auto_accept_quit, "closing the window goes through Sfx.quit() (audio freed first)")
	Sfx._last_played.erase("capture")
	assert_true(Sfx.play("capture"), "Sfx still works after a release")


var _heard: Array[String] = []


func _record(id: String) -> void:
	_heard.append(id)


func after_all() -> void:
	if Sfx.played.is_connected(_record):
		Sfx.played.disconnect(_record)
