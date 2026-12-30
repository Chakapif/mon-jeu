extends SceneTree
## =============================================================================
## test_corps_phenix.gd — L'aigle brûlé : la carte d'essai seulement, et rien qu'une allure
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_corps_phenix.gd

const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SCENE := "res://scenes/boss_final/feu/plateforme.tscn"

var _echecs := 0
var _journal: Array = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	for carte: String in ["jeu", "jeanzantest", "essai"]:
		await _sur_la_carte(carte)
	await _gestes()
	await _dans_le_combat()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _creer(opacite := 1.0) -> Phenix:
	var oiseau := Phenix.new()
	(current_scene if current_scene != null else root as Node).add_child(oiseau)
	oiseau.position = Vector3(0.0, 300.0, 0.0)
	oiseau.preparer(9.0, Color("ffa83a"), Color("e02a08"), opacite)
	return oiseau


func _sur_la_carte(carte: String) -> void:
	print("\n-- Carte %s --" % carte)
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _images(5)
	var nouveau := carte == "essai"
	_verifier(current_scene.scene_file_path == chemin and Catalogue.systeme_actif("phenix_aigle") == nouveau,
		"aigle %s" % ("allumé" if nouveau else "éteint"))
	var oiseau := _creer()
	await _images(3)
	_verifier(oiseau.find_children("*", "Skeleton3D", true, false).is_empty() != nouveau,
		"le Phénix y est %s" % ("un aigle avec des os" if nouveau else "toujours fait de formes simples"))
	oiseau.geste("souffle", 1.0)
	oiseau.encaisser(0.1)
	oiseau.lacher(2.0)
	await _images(3)
	oiseau.quitter("tombe")
	await _images(2)
	_verifier(not is_instance_valid(oiseau), "il quitte le combat aussitôt")


func _lecteur(oiseau: Node) -> AnimationPlayer:
	return oiseau.find_children("*", "AnimationPlayer", true, false)[0]


func _gestes() -> void:
	print("\n-- Ses gestes --")
	var fiche: Dictionary = ReglagesBossFinal.lire("corps_phenix")
	var oiseau := _creer()
	await _images(2)
	var lecteur := _lecteur(oiseau)
	var os: Skeleton3D = oiseau.find_children("*", "Skeleton3D", true, false)[0]
	for nom: String in fiche["gestes"]:
		_verifier(lecteur.has_animation("gestes/" + nom), "geste « %s » prêt" % nom)
	for nom: String in fiche["os"]:
		var noms: Array = fiche["os"][nom] if fiche["os"][nom] is Array else [fiche["os"][nom]]
		_verifier(noms.all(func(n: String) -> bool: return os.find_bone(n) >= 0), "os « %s » trouvé" % nom)
	var large := _envergure(oiseau)
	_verifier(absf(large - 9.0) < 0.3, "envergure de 9 m, comme avant (%.1f m)" % large)
	var peau: MeshInstance3D = oiseau._aigle._peau
	_verifier(peau.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "le vrai porte une ombre")
	oiseau.a_un_reflet = false
	await _images(2)
	_verifier(peau.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not oiseau._reflet.visible, "un mirage n'a ni lueur ni ombre")
	oiseau.a_un_reflet = true
	seed(3)
	var attendu := randi()
	seed(3)
	oiseau.encaisser(0.1)
	_verifier(randi() == attendu, "un coup reçu ne change pas le hasard du combat")
	for essai: Array in [[Phenix.Pose.FLECHE, "pique"], [Phenix.Pose.SONNE, "sonne"], [Phenix.Pose.A_TERRE, "chute"]]:
		oiseau.pose = essai[0]
		await _images(4)
		_verifier(lecteur.current_animation == "gestes/" + essai[1], "pose %d : « %s »" % essai)
	await _images(90)
	_verifier(lecteur.current_animation == "gestes/a_terre", "puis il reste cloué au sol")
	var ici := oiseau.global_position
	oiseau.geste("souffle", 1.2)
	oiseau.encaisser(0.2)
	await _images(20)
	_verifier(oiseau.global_position == ici, "un geste ou un coup ne déplace jamais ce qu'on vise")
	oiseau.free()
	var fantome := _creer(0.45)
	await _images(2)
	_verifier(fantome.find_children("*", "Skeleton3D", true, false).size() == 1, "le fantôme est le même aigle")
	fantome.free()


# D'un bout d'aile à l'autre, ailes ouvertes comme dans le fichier du modèle.
func _envergure(oiseau: Phenix) -> float:
	var peau: MeshInstance3D = oiseau._aigle._peau
	return (peau.global_basis * Vector3(peau.get_aabb().size.x, 0.0, 0.0)).length()


func _dans_le_combat() -> void:
	print("\n-- Dans le combat --")
	var joueur: Node3D = current_scene.get_node("Player")
	var arene: Node3D = load(SCENE).instantiate()
	arene.position = Vector3(0.0, 600.0, 0.0)
	current_scene.add_child(arene)
	joueur.global_position = arene.arrivee().origin
	arene.demarrer([joueur], ["air", "eau"])
	await _images(10)
	_verifier(_journal.any(func(l: String) -> bool: return "corps du Phénix : l'aigle brûlé" in l), "le journal dit quel corps il a")
	var phenix: Phenix = arene.oiseaux[0].corps
	_verifier(_lecteur(phenix).current_animation == "gestes/renait", "il naît de ses braises")
	arene.attaques.tout_effacer()
	arene._suite = ["vague_rase"]
	arene._attaque_dans = 0.0
	await _images(3)
	_verifier(_lecteur(phenix).current_animation == "gestes/souffle"
		and _journal.any(func(l: String) -> bool: return "geste « souffle » pour vague_rase" in l), "il souffle la vague rase, et le journal le dit")
	var sorts: Node = root.get_node("Debug").module("sorts")
	_verifier(sorts == null or sorts._attaques.values().any(func(a: Dictionary) -> bool: return a["avec"] == "feu/vague_rase"),
		"l'attaque est au journal de combat, sous le nom de sa punition")
	arene._pieger()
	await _images(5)
	_verifier(phenix.pose == Phenix.Pose.A_TERRE and _lecteur(phenix).current_animation == "gestes/chute", "piégé, il tombe")
	arene._devenir_un_oeuf()
	await _images(5)
	var restes: Array[Node] = arene.lac.find_children("*", "Skeleton3D", true, false)
	_verifier(not is_instance_valid(phenix) and restes.size() == 1, "son corps se consume pendant que l'œuf paraît")
	await _images(240)
	_verifier(arene.lac.find_children("*", "Skeleton3D", true, false).is_empty(), "puis il ne reste rien de lui")
	arene.arreter()
	arene.free()
