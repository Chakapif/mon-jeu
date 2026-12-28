extends SceneTree
## =============================================================================
## test_apparence_luthien.gd — L'allure de Luthien, sans changer le Mage
## =============================================================================
##   godot --headless --path . -s res://scripts/test_apparence_luthien.gd

const LUTHIEN := "res://scenes/luthien.tscn"
const MAGE := "res://assets/kaykit/adventurers/Characters/gltf/Mage.glb"

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mage: Node = (load(MAGE) as PackedScene).instantiate()
	root.add_child(mage)
	var avant := _matiere(mage, "Mage_Body")
	var texture := avant.albedo_texture
	var couleur := avant.albedo_color
	var luthien: Node = (load(LUTHIEN) as PackedScene).instantiate()
	root.add_child(luthien)
	await process_frame

	_verifier(not luthien.find_child("Mage_Hat", true, false).visible, "elle n'a pas de chapeau")
	var teintes := ["Mage_Body", "Mage_Head", "Mage_Cape", "Mage_ArmLeft", "Mage_ArmRight", "Mage_LegLeft", "Mage_LegRight"].map(
		func(nom: String) -> BaseMaterial3D: return _matiere(luthien, nom))
	_verifier(teintes.all(func(m: BaseMaterial3D) -> bool: return m == teintes[0] and m != avant), "tout son corps a ses couleurs")
	_verifier(luthien.find_children("Oreille*", "BoneAttachment3D", true, false).size() == 1
		and luthien.find_child("Oreilles", true, false).get_child_count() == 2, "deux oreilles d'elfe")
	var cheveux := luthien.find_child("CheveuxLongs", true, false)
	_verifier(cheveux != null and cheveux.get_child_count() >= 3, "de longs cheveux")

	var image: Image = teintes[0].albedo_texture.get_image()
	_verifier(_case(image, 0, 0).get_luminance() > 0.8 and _case(image, 7, 2).get_luminance() > 0.8, "visage et mains très pâles")
	_verifier(_case(image, 0, 1).s < 0.12 and _case(image, 0, 1).get_luminance() > 0.4, "robe grise")
	for place in [[2, 1, "cape"], [5, 0, "ceinture"]]:
		var bleu := _case(image, place[0], place[1])
		_verifier(bleu.b > bleu.r * 1.4 and bleu.get_luminance() < 0.2, "%s bleu nuit" % place[2])

	var autre: Node = (load(MAGE) as PackedScene).instantiate()
	root.add_child(autre)
	_verifier(_matiere(autre, "Mage_Body") == avant and avant.albedo_texture == texture and avant.albedo_color == couleur
		and _matiere(mage, "Mage_Body") == avant and autre.find_child("Mage_Hat", true, false).visible,
		"le magicien du héros garde ses couleurs et son chapeau")
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _matiere(modele: Node, nom: String) -> BaseMaterial3D:
	return (modele.find_child(nom, true, false) as MeshInstance3D).get_active_material(0)


# Le milieu d'une case de la grille de couleurs, 8 sur 4.
func _case(image: Image, colonne: int, ligne: int) -> Color:
	return image.get_pixel(int((colonne + 0.5) * image.get_width() / 8.0), int((ligne + 0.5) * image.get_height() / 4.0))


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
