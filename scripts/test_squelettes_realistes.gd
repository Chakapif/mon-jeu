extends SceneTree
## =============================================================================
## test_squelettes_realistes.gd — Les nouveaux corps des squelettes et des draugrs
## =============================================================================
## Système « squelettes_realistes », carte d'essai seulement : le modèle change, les
## règles non. Leurs armes sont dans le modèle, la fumée des mages suit leurs gestes.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_squelettes_realistes.gd

const DOSSIER := "res://assets/creatures/squelettes/"
const Ennemi := preload("res://scripts/ennemi.gd")
const Butin := preload("res://scripts/butin.gd")
## Ce que la table des apparences a le droit de changer.
const APPARENCE := ["nom", "description", "modele", "animations", "armes_dans_le_modele", "fumee", "taille_m"]
## Nom de fichier -> taille attendue (m), à 15 cm près.
const TAILLES := {
	"squelette-epee": 2.1, "squelette-hache": 2.1, "squelette-bouclier": 2.1, "squelette-briseur": 2.1,
	"squelette-archer": 2.1, "mage-draugr": 2.25, "brute-draugr": 3.0, "chef-draugr": 2.5,
}
const TRIANGLES_MAX := 15000
## La version simple, « Loin » (outils/squelettes/loin.py), et la distance (m) où elle prend la place du corps.
const TRIANGLES_LOIN := 3400
const DISTANCE := 15.0
const ENSEMBLE := 0.3  # m avant la limite où les deux se voient : jamais un ennemi invisible entre les deux
const CorpsReuni := preload("res://scripts/corps_reuni.gd")
const ANCIENS := "res://assets/kaykit/skeletons/"
const DUREES := {"Running_C": 0.8, "Hit_B": 0.87}  # secondes
## Gestes que le jeu joue par leur nom chez n'importe quel ennemi ; les quatre derniers
## servent à la branche « combats plus vifs » (#464).
const GESTES := ["Idle", "Idle_B", "Idle_Combat", "Walking_A", "Walking_Backwards", "Running_A", "Running_B", "Running_C",
	"Hit_A", "Hit_B", "Death_A", "Death_B", "Death_C_Skeletons", "Cheer", "Taunt_Longer",
	"1H_Melee_Attack_Jump_Chop", "Dodge_Backward", "Running_Strafe_Left", "Running_Strafe_Right"]

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des squelettes réalistes ===")
	_tester_ailleurs()
	_tester_regles()
	for nom in TAILLES:
		_tester_modele(nom)
	for id in _ids():
		await _tester_ennemi(id)
	await _tester_fumee()
	await _tester_arc()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _ids() -> Array:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalogue.CHEMIN_APPARENCES))
	var presents := Catalogue.lister_pnjs().map(func(pnj: Dictionary) -> String: return pnj["id"])
	return table.keys().filter(func(id: String) -> bool: return id in presents)  # les autres attendent leur PR


func _tester_ailleurs() -> void:
	print("\n-- Carte de jeu et Jeanzantest : inchangées --")
	for reglages in ["", "essai+jeanzantest"]:
		Catalogue.choisir_reglages(reglages)
		_verifier(not Catalogue.systeme_actif("squelettes_realistes"), "« %s » : éteint" % reglages)
		_verifier(_ids().all(func(id: String) -> bool:
			return not Catalogue.obtenir_pnj(id)["modele"].begins_with(DOSSIER)), "« %s » : les anciens modèles" % reglages)


func _tester_regles() -> void:
	print("\n-- Carte d'essai : seules les apparences changent --")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
	Catalogue.forcer_systeme("squelettes_realistes", false)
	var avant := {}
	for id in _ids():
		avant[id] = Catalogue.obtenir_pnj(id).duplicate(true)
	Catalogue.revenir_aux_differences()
	for id in _ids():
		var apres := Catalogue.obtenir_pnj(id)
		var changes := apres.keys().filter(func(cle: String) -> bool: return apres[cle] != avant[id].get(cle))
		_verifier(changes.all(func(cle: String) -> bool: return cle in APPARENCE), "%s : ne change que %s" % [id, changes])
		_verifier(ResourceLoader.exists(apres["modele"]), "%s : %s existe" % [id, apres["modele"].get_file()])
		var des := [RandomNumberGenerator.new(), RandomNumberGenerator.new()]
		des[0].seed = 5
		des[1].seed = 5
		_verifier(range(40).all(func(_i: int) -> bool:
			return Butin.butin_de(avant[id], des[0]) == Butin.butin_de(apres, des[1])), "%s : le même butin" % id)
	# Postes, vagues, îles : tout ennemi vient de cette table. Le mannequin d'entraînement n'en est pas un.
	var restes := Catalogue.lister_pnjs().filter(func(pnj: Dictionary) -> bool:
		return pnj["id"] != "mannequin" and str(pnj["modele"]).begins_with(ANCIENS))
	_verifier(restes.is_empty(), "plus aucun ancien squelette %s" % [restes.map(func(pnj: Dictionary) -> String: return pnj["id"])])


func _tester_modele(nom: String) -> void:
	var modele: Node3D = load(DOSSIER + nom + ".glb").instantiate()
	var os: Array = modele.find_children("*", "Skeleton3D", true, false)
	var mailles: Array = modele.find_children("*", "MeshInstance3D", true, false)
	var triangles := 0
	var haut := 0.0
	var simples := {}
	for maille: MeshInstance3D in mailles:
		var compte := 0
		for surface in maille.mesh.get_surface_count():
			compte += maille.mesh.surface_get_array_index_len(surface) / 3
		if String(maille.name) in ["Loin", "Ombre"]:
			simples[String(maille.name)] = compte
			_verifier(maille.mesh.get_surface_count() == 1 and compte <= TRIANGLES_LOIN, "%s : %s, %d triangles, une matière" % [nom, maille.name, compte])
			continue
		triangles += compte
		if String(maille.name) in ["Head", "Helmet"]:
			haut = maille.get_aabb().end.y
	_verifier(os.size() == 1 and os[0].find_bone("head") >= 0 and os[0].find_bone("handslot.r") >= 0, "%s : un seul squelette KayKit" % nom)
	_verifier(triangles <= TRIANGLES_MAX, "%s : %d triangles" % [nom, triangles])
	_verifier(simples.size() == 2 and mailles.all(_bien_regle), "%s : le corps jusqu'à %d m, la version simple au-delà, une seule ombre" % [nom, DISTANCE])
	_verifier(absf(haut - TAILLES[nom]) < 0.2, "%s : %.2f m de haut (attendu %.2f)" % [nom, haut, TAILLES[nom]])
	_verifier(modele.find_child("*Eyes*", true, false) != null, "%s : des yeux à part" % nom)
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	# Les durées de KayKit : le coup doit tomber au moment écrit dans animations.json.
	for geste: String in DUREES:
		var duree: float = lecteur.get_animation(geste).length if lecteur.has_animation(geste) else 0.0
		_verifier(absf(duree - DUREES[geste]) < 0.04, "%s : %s dure %.2f s" % [nom, geste, duree])
	var manquants := GESTES.filter(func(geste: String) -> bool: return not lecteur.has_animation(geste))
	_verifier(manquants.is_empty(), "%s : tous les gestes communs %s" % [nom, manquants])
	modele.free()


# Chaque morceau se voit du bon côté de la limite, et l'ombre ne vient que des versions simples.
func _bien_regle(maille: MeshInstance3D) -> bool:
	var debut := maille.visibility_range_begin
	var fin := maille.visibility_range_end
	if maille.visibility_range_begin_margin != 0.0 or maille.visibility_range_end_margin != 0.0:
		return false  # apparu dans la marge, il resterait invisible
	match String(maille.name):
		"Loin":
			return is_equal_approx(debut, DISTANCE - ENSEMBLE) and fin == 0.0 and maille.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		"Ombre":
			return debut == 0.0 and fin == DISTANCE and maille.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var toujours_vu := "Eyes" in maille.name  # les yeux brillent de loin
	return debut == 0.0 and fin == (0.0 if toujours_vu else DISTANCE) and maille.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _poser(id: String) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	root.add_child(ennemi)
	ennemi.set_physics_process(false)
	return ennemi


func _tester_ennemi(id: String) -> void:
	var ennemi := _poser(id)
	await process_frame
	var fiche: Dictionary = ennemi.donnees
	var variete: Dictionary = Ennemi.reglages_animation()["squelettes"]
	var clips: Array = fiche["animations"].values()
	if fiche["famille"] == "squelette":  # les gestes au hasard sont à eux (ennemi.gd, _variete)
		clips += variete["repos"] + variete["poursuite"] + variete["morts"] + variete["touches"]
	if fiche["attaque"].is_empty():
		clips.erase(fiche["animations"]["recul"])
	var manquants := clips.filter(func(clip: String) -> bool:
		return not ennemi.lecteur.has_animation("ennemi/" + clip) and not clip in variete["repos"])
	_verifier(manquants.is_empty(), "%s : tous ses gestes sont là %s" % [id, manquants])
	_verifier(ennemi.lecteur.has_animation("ennemi/" + ennemi.anim_repos) and ennemi.lecteur.is_playing(), "%s : il respire (%s)" % [id, ennemi.anim_repos])
	if fiche["famille"] == "squelette":  # les autres ne sont pas assez nombreux pour qu'ennemi.gd les réunisse
		var reunis: Array = ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false).filter(
			func(m: Node) -> bool: return String(m.name).begins_with(CorpsReuni.NOM))
		_verifier(reunis.size() == 1 and reunis[0].visibility_range_end == DISTANCE, "%s : son corps est dessiné en une fois, de près seulement" % id)
		var simple: MeshInstance3D = ennemi.modele_racine.find_child("Loin", true, false)
		var ecart: float = simple.get_aabb().get_center().distance_to(reunis[0].get_aabb().get_center()) if reunis.size() == 1 else INF
		_verifier(ecart < ENSEMBLE, "%s : les deux versions ont le même milieu, à %.2f m" % [id, ecart])
	var accroches: Array = ennemi.modele_racine.find_children("*", "BoneAttachment3D", true, false).filter(
		func(a: Node) -> bool: return a.name != "FumeeDuCasque")
	_verifier(accroches.is_empty(), "%s : pas d'arme en double" % id)
	var fumee: Node = ennemi.modele_racine.find_child("FumeeDuCasque", true, false)
	_verifier((fumee != null) == (fiche["fumee"] > 0.0), "%s : %s" % [id, "sa fumée" if fumee != null else "sans fumée"])
	ennemi.free()


func _tester_fumee() -> void:
	print("\n-- La fumée suit ses gestes --")
	var ennemi := _poser("squelette_mage_feu")
	await process_frame
	var fumee: BoneAttachment3D = ennemi.modele_racine.find_child("FumeeDuCasque", true, false)
	var filets := fumee.find_children("*", "CPUParticles3D", true, false)
	filets.append_array(fumee.get_children().filter(func(n: Node) -> bool: return n is CPUParticles3D and n not in filets))
	_verifier(filets.size() == 3 and filets.all(func(f: CPUParticles3D) -> bool: return f.emitting), "deux filets montent, un coule")
	var tete: Vector3 = ennemi.modele_racine.find_children("*", "Skeleton3D", true, false)[0].get_bone_global_pose(
		ennemi.modele_racine.find_children("*", "Skeleton3D", true, false)[0].find_bone("head")).origin
	_verifier(filets.all(func(f: CPUParticles3D) -> bool: return f.global_position.distance_to(ennemi.global_position + tete) < 0.6), "elle sort de la tête")
	var calme: float = fumee._fumee.get_shader_parameter("energie")
	ennemi._jouer(ennemi.anim_attaque, true)
	for i in 14:
		await process_frame
	_verifier(fumee._fumee.get_shader_parameter("energie") > calme * 1.2, "plus vive avant un sort")
	ennemi._jouer(ennemi.anim_mort, true)
	await process_frame
	_verifier(filets.all(func(f: CPUParticles3D) -> bool: return not f.emitting), "à sa mort, plus rien ne sort")
	ennemi._jouer(ennemi.anim_repos, true)
	await process_frame
	_verifier(filets.all(func(f: CPUParticles3D) -> bool: return f.emitting), "relevé, elle ressort")
	ennemi.free()


# La flèche est sur la corde, la corde recule avec la main, et la flèche part quand le
# jeu lance le projectile (« delai_impact »).
func _tester_arc() -> void:
	print("\n-- L'archer tire vraiment --")
	var ennemi := _poser("squelette_arbaletrier")
	await process_frame
	var os: Skeleton3D = ennemi.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var lecteur: AnimationPlayer = ennemi.lecteur
	lecteur.play("ennemi/" + ennemi.anim_repos)
	lecteur.seek(0.0, true)
	var bande := _corde(os)
	_verifier(os.get_bone_pose_scale(os.find_bone("fleche")).x > 0.9, "au repos, une flèche sur la corde")
	lecteur.play("ennemi/" + ennemi.anim_attaque)
	lecteur.seek(ennemi.donnees["delai_impact"] - 0.03, true)
	_verifier(_corde(os) > bande + 0.15, "la corde est tirée de %.2f m" % (_corde(os) - bande))
	lecteur.seek(ennemi.donnees["delai_impact"] + 0.1, true)
	_verifier(absf(_corde(os) - bande) < 0.05 and os.get_bone_pose_scale(os.find_bone("fleche")).x < 0.1, "puis lâchée, et la flèche n'y est plus")
	ennemi.free()


func _corde(os: Skeleton3D) -> float:
	return os.get_bone_global_pose(os.find_bone("corde")).origin.distance_to(os.get_bone_global_pose(os.find_bone("handslot.l")).origin)
