extends SceneTree
## =============================================================================
## test_peau_vorndrak.gd — Les peaux de Vorndrak : l'actuelle par défaut, les autres à comparer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_peau_vorndrak.gd
## L'actuelle ne change rien. Les autres ne touchent qu'à la peau du corps : ni aux yeux, ni à la
## taille. Le montreur les pose une à une, et chaque habillage a sa ligne au journal.

const Peau := preload("res://scripts/peau_vorndrak.gd")
const Dragon := preload("res://scripts/dragon.gd")
const Montrer := preload("res://scripts/montrer.gd")

var _nb := 0
var _echecs := 0
var _journal := PackedStringArray()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Les peaux de Vorndrak ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if "[vorndrak] peau" in ligne:
			_journal.append(ligne))
	_donnees()
	_os()
	_habiller()
	await _montreur()
	await _dans_le_ciel()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _donnees() -> void:
	var fiche := Peau.fiche()
	_verifier(Peau.existe(Peau.choisie()), "celle du jeu est une des peaux (%s)" % Peau.choisie())
	_verifier(fiche["peaux"].size() == 4, "quatre peaux à comparer : %s" % [fiche["peaux"].keys()])
	var rouges := []
	for peau: String in fiche["peaux"]:
		var sienne: Dictionary = fiche["peaux"][peau]
		if peau == Peau.ACTUELLE:
			continue
		var manque: Array = (Peau.VALEURS + ["nom", "rouge"]).filter(func(c: String) -> bool: return not sienne.has(c))
		_verifier(manque.is_empty(), "%s : tout est réglé (manque %s)" % [peau, manque])
		var rouge := Color(sienne.get("rouge", "#000000"))
		_verifier(rouge.r > rouge.g * 2.5 and rouge.r < 0.5, "%s : un rouge sombre, pas vif (%s)" % [peau, rouge.to_html(false)])
		rouges.append(float(sienne.get("entre_plaques", 0.0)) + float(sienne.get("ventre", 0.0)) + float(sienne.get("bord_des_ailes", 0.0)))
	var croissant := true
	for i in range(1, rouges.size()):
		croissant = croissant and rouges[i] > rouges[i - 1]
	_verifier(croissant, "de plus en plus de rouge, d'une peau à l'autre : %s" % [rouges])


# Les ailes et leur bord se trouvent par le nom des os de sa peau.
func _os() -> void:
	var corps := _corps()
	var maille := _peau(corps)
	var noms := Peau.noms_des_os(maille)
	_verifier(noms.size() > 0 and noms.size() <= Peau.OS_MAX, "%d os nommés, au plus %d" % [noms.size(), Peau.OS_MAX])
	var aile := Peau.poids_des_os(noms, Peau.fiche()["os"]["aile"])
	var bord := Peau.poids_des_os(noms, Peau.fiche()["os"]["bord"])
	var ailes := range(noms.size()).filter(func(i: int) -> bool: return aile[i] > 0.0).map(func(i: int) -> String: return noms[i])
	_verifier(ailes.size() >= 20 and "Hand.L" in ailes and "Hand.R" in ailes and not "Main.L" in ailes and not "Head.001" in ailes,
		"les os des ailes, pas ceux des pattes ni de la tête : %s" % [ailes])
	var bords := range(noms.size()).filter(func(i: int) -> bool: return bord[i] > 0.0).map(func(i: int) -> String: return noms[i])
	_verifier(bords.size() >= 6 and bords.all(func(n: String) -> bool: return n.begins_with("Finger")), "le bord des ailes, au bout des doigts : %s" % [bords])
	var plus_grand := 0
	for numero in maille.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]:
		plus_grand = maxi(plus_grand, numero)
	_verifier(plus_grand < Peau.OS_MAX, "les numéros d'os de la maille tiennent dans le nuancier (%d)" % plus_grand)
	corps.free()


func _habiller() -> void:
	for peau: String in Peau.fiche()["peaux"]:
		var corps := _corps()
		var maille := _peau(corps)
		var yeux := _matieres_des_yeux(corps)
		_journal.clear()
		var mise := Peau.habiller(corps, peau, "essai")
		var matiere := maille.get_surface_override_material(0)
		if peau == Peau.ACTUELLE:
			_verifier(matiere == null, "%s : la peau d'origine, rien de changé" % peau)
		else:
			_verifier(matiere is ShaderMaterial and (matiere as ShaderMaterial).shader.resource_path == Peau.NUANCIER
				and (matiere as ShaderMaterial).get_shader_parameter("couleur") != null,
				"%s : la même image, avec du rouge par endroits" % peau)
		_verifier(mise == peau and _matieres_des_yeux(corps) == yeux and not yeux.is_empty(), "%s : ses yeux ne changent pas" % peau)
		_verifier(corps.scale == Vector3.ONE, "%s : sa taille ne change pas" % peau)
		_verifier(_journal.size() == 1 and "[vorndrak] peau : " in _journal[0] and peau in _journal[0],
			"%s : au journal : %s" % [peau, _journal])
		corps.free()
	_journal.clear()
	var corps := _corps()
	_verifier(Peau.habiller(corps, "violette") == Peau.ACTUELLE and _peau(corps).get_surface_override_material(0) == null
		and _journal.size() == 2 and "inconnue" in _journal[0], "une peau inconnue : l'actuelle, et le journal le dit")
	corps.free()


# Chez Aldric : une ligne par peau, chacune posée avec la sienne, à la taille du jeu.
func _montreur() -> void:
	Catalogue.choisir_reglages("essai")
	var monde := Node3D.new()
	root.add_child(monde)
	var reference := {}
	for peau: String in Peau.fiche()["peaux"]:
		var fiche := Montrer.trouver("vorndrak_" + peau)
		_verifier(fiche.get("peau", "") == peau and fiche["groupe"] == "Peaux de Vorndrak", "le montreur connaît la peau %s" % peau)
		if fiche.is_empty():
			continue
		_journal.clear()
		var fait := Montrer.fabriquer(monde, fiche)
		var corps: Node3D = fait.get("corps")
		_verifier(corps != null and corps.scene_file_path == Dragon.MODELES["vorndrak"]["scene"], "%s : le corps du jeu" % fiche["id"])
		if corps == null:
			continue
		var matiere := _peau(corps).get_surface_override_material(0)
		_verifier((matiere == null) == (peau == Peau.ACTUELLE), "%s : montré avec sa peau" % fiche["id"])
		_verifier(_journal.size() == 1 and "montré : " + fiche["id"] in _journal[0], "%s : la peau montrée est au journal %s" % [fiche["id"], _journal])
		if reference.is_empty():
			reference = {"taille": corps.scale}
		_verifier(corps.scale == reference["taille"], "%s : à la même taille que les autres" % fiche["id"])
		corps.free()
		await process_frame
	_journal.clear()
	var ordinaire := Montrer.fabriquer(monde, Montrer.trouver("vorndrak"))
	_verifier(_porte_la_choisie(ordinaire["corps"]) and _journal.size() == 1 and Peau.choisie() in _journal[0],
		"Vorndrak ordinaire : la peau du jeu, %s" % Peau.choisie())
	monde.free()
	Catalogue.choisir_reglages("")


# Le vrai, sur la carte d'essai : celle des données.
func _dans_le_ciel() -> void:
	Catalogue.choisir_reglages("essai")
	_journal.clear()
	var dragon: Node3D = Dragon.new()
	dragon._construire_dragon()
	_verifier(dragon.modele == "vorndrak" and _porte_la_choisie(dragon._penche) and Peau.choisie() in _journal[0],
		"dans le ciel : la peau choisie, %s" % Peau.choisie())
	_verifier(_journal.size() == 1 and "[vorndrak] peau : " in _journal[0], "dans le ciel : au journal %s" % [_journal])
	dragon._suiveur.free()
	dragon.free()
	Catalogue.choisir_reglages("")
	await process_frame


# Sans matière posée pour l'actuelle ; celle de la peau choisie sinon.
func _porte_la_choisie(corps: Node) -> bool:
	var matiere := _peau(corps).get_surface_override_material(0)
	if Peau.choisie() == Peau.ACTUELLE:
		return matiere == null
	return matiere != null and matiere.resource_name == "peau_" + Peau.choisie()


func _corps() -> Node3D:
	return (load(Dragon.MODELES["vorndrak"]["scene"]) as PackedScene).instantiate()


func _peau(corps: Node) -> MeshInstance3D:
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh != null and Peau._est_sa_peau(maille.mesh.surface_get_material(0)):
			return maille
	return null


func _matieres_des_yeux(corps: Node) -> Array:
	return corps.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return m.material_override != null).map(func(m: MeshInstance3D) -> Material: return m.material_override)
