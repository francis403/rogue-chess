extends GutTest


func test_config_loads() -> void:
	assert_eq(GameConfig.value("match", "target_score"), 10.0)
	assert_eq(GameConfig.piece_value("queen"), 8)
