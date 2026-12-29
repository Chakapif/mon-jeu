extends SceneTree
## Range le ruban de lave (ruban.json) dans un maillage du jeu.
func _initialize() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://ruban.json"))
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in d["p"].size():
		s.set_uv(Vector2(d["u"][i][0], d["u"][i][1]))
		s.set_normal(Vector3.UP)
		s.add_vertex(Vector3(d["p"][i][0], d["p"][i][1], d["p"][i][2]))
	for t: Array in d["t"]:
		for k in t:
			s.add_index(int(k))
	s.generate_tangents()
	print("RUBAN ", error_string(ResourceSaver.save(s.commit(), "res://assets/mondes_modeles/coulee_de_lave.res", ResourceSaver.FLAG_COMPRESS)))
	quit()
