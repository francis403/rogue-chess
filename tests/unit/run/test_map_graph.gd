extends GutTest

var map: MapGraph


func before_each() -> void:
	map = MapGraph.new()


func _all_paths(node_id: String, path: Array[String], paths: Array) -> void:
	var extended := path.duplicate()
	extended.append(node_id)
	var next_ids := map.available_nodes(node_id)
	if next_ids.is_empty():
		paths.append(extended)
		return
	for next_id in next_ids:
		_all_paths(next_id, extended, paths)


func _every_path() -> Array:
	var paths := []
	for start_id in map.start_nodes():
		_all_paths(start_id, [] as Array[String], paths)
	return paths


func test_every_next_id_exists() -> void:
	for id in map.node_ids():
		for next_id in map.node(id)["next"]:
			assert_true(map.has_node(next_id), "%s -> %s exists" % [id, next_id])


func test_every_path_has_the_required_node_counts() -> void:
	var paths := _every_path()
	assert_gt(paths.size(), 1, "there are several branches")
	for path in paths:
		var counts := {"match": 0, "shop": 0, "coaching": 0, "boss": 0}
		for id in path:
			counts[map.node(id)["type"]] += 1
		assert_eq(counts, {"match": 4, "shop": 1, "coaching": 1, "boss": 1}, "path %s" % str(path))
		assert_eq(path[-1], "BOSS")
		assert_eq(path.size(), map.floors())


func test_match_nodes_have_known_opponents() -> void:
	var opponents := GameConfig.data("opponents")
	for id in map.node_ids():
		var info := map.node(id)
		if info["type"] in ["match", "boss"]:
			assert_true(opponents.has(info["opponent"]), "%s opponent" % id)
	assert_eq(map.node("BOSS")["opponent"], "boss")
