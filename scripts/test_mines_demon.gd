extends SceneTree
## =============================================================================
## test_mines_demon.gd — Le démon des mines : sa venue, ses attaques, sa mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mines_demon.gd
## Sur la carte des mines, dixième manche, sans attendre les gobelins (/demon).

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Lieu := preload("res://scripts/mines/lieu.gd")
const HEROS_M := 2.27  # du sol à son crâne
const BARRES := 0.27   # part de l'écran, depuis le haut, sous la barre du tombeau et la sienne (barre_boss.gd)
const REGARD_DE_DEPART := -PI / 9.0  # player.tscn

var _echecs := 0
var _heros: CharacterBody3D
var _demon: Node3D
var _vagues: Node3D
var _perso: Personnage
var _rond := {}             # la dernière zone annoncée
var _pointe := Vector3.INF  # le bas de sa lame quand le coup est tombé


func _init() -> void:
	await process_frame
	change_scene_to_file(Cartes.CARTES["mines"]["scene"])
	await process_frame
	await _secondes(2.0)
	_heros = current_scene.get_node("Player")
	_demon = current_scene.get_node("Demon")
	_vagues = current_scene.get_node("Vagues")
	_perso = root.get_node("Joueur").personnage
	for gobelin in current_scene.get_node("Manches").get_children():
		if gobelin.is_in_group("ennemis"):
			gobelin.free()
	while not _vagues._navigation.est_prete():
		await _secondes(0.1)
	await _sa_venue()
	await _ses_attaques()
	await _il_marche()
	await _sa_colere()
	await _il_s_en_va()
	await _sa_mort()
	await _il_tue_le_heros()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print("  [%s] %s" % ["OK" if condition else "ECHEC", texte])
	_echecs += int(not condition)


func _secondes(duree: float) -> void:
	for i in roundi(duree * 60.0):
		await physics_frame


func _appeler() -> void:
	_heros.global_position = Lieu.place("salle") + Vector3(0, 0.1, 8)
	_demon._commande(PackedStringArray())


func _allumees() -> int:
	return _torches().filter(func(t: Node3D) -> bool: return t.visible).size()


func _torches() -> Array:
	return current_scene.get_node("Lieu").torches


func _sa_venue() -> void:
	print("\n-- Sa venue --")
	var debut := [false]
	_demon.commence.connect(func() -> void: debut[0] = true)
	_vagues.commande(PackedStringArray(["10"]))
	await _secondes(3.0)
	_verifier(_demon.etape == _demon.Etape.ATTEND and not debut[0], "tant qu'il reste des gobelins, il attend")
	_appeler()
	await _secondes(1.0)
	_verifier(debut[0] and _demon.etape == _demon.Etape.NOIR and _vagues.en_cours(), "plus un gobelin : le noir se fait, la manche ne finit pas")
	_verifier(_demon.suivis().size() == 1, "le suivi dit d'attendre")
	await _secondes(5.0)
	_verifier(_allumees() == 0, "les torches de la salle sont éteintes")
	await _secondes(6.0)
	var corps: Node3D = _demon.corps
	_verifier(corps != null and corps.est_sorti(), "il a surgi, en %s" % corps.poste)
	for i in 24:
		if corps.entree == Vector3.INF:
			break
		await _secondes(0.5)
	_verifier(corps.global_position.distance_to(Lieu.place("demon")) < 3.0, "il entre dans la salle sans attaquer en chemin")
	_verifier(corps.pv_max == _perso.degats_au_niveau(int(Assaut.reglages()["demon"]["vie"])) and corps.barre.visible and corps.barre.valeur() == corps.pv_max,
		"%d points de vie, sur sa grande barre" % corps.pv_max)
	_verifier(not corps.has_node("BarreVie"), "et pas de petite barre au-dessus de lui")
	var os: Skeleton3D = corps.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var taille := (os.global_transform * os.get_bone_global_rest(os.find_bone("Head_end"))).origin.y - corps.global_position.y
	_verifier(taille >= HEROS_M * 4.0 - 0.02, "%.2f m au crâne, quatre fois le héros" % taille)
	await _secondes(1.5)
	_verifier(is_equal_approx(_camera().recul_ajoute, _camera_reculee()), "la caméra recule de %.1f m pour le montrer" % _camera().recul_ajoute)
	_verifier(_hauteur_a_l_ecran(corps, 9.0) > BARRES, "à 9 m de lui, avec la vue de départ, son visage est sous les barres de vie")
	corps.coup_annonce.connect(func(zone: Dictionary) -> void: _rond = zone.duplicate())
	corps.coup_donne.connect(func() -> void: _pointe = _bas_de_la_lame(corps))


# De 0 (tout en haut) à 1 (tout en bas) : où l'on voit ses yeux quand le héros est à [param loin] m,
# avec le regard et le zoom d'une partie neuve.
func _hauteur_a_l_ecran(corps: Node3D, loin: float) -> float:
	var bras := _camera().get_node("PitchPivot/SpringArm3D") as SpringArm3D
	var camera := bras.get_node("Camera3D") as Camera3D
	var os: Skeleton3D = corps.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	var yeux := (os.global_transform * os.get_bone_global_rest(os.find_bone("Tete"))).origin.y - corps.global_position.y
	var regard := REGARD_DE_DEPART + camera.rotation.x
	var recule := cos(REGARD_DE_DEPART) * bras.spring_length + loin
	var monte := yeux - _camera().position.y + sin(REGARD_DE_DEPART) * bras.spring_length
	return 0.5 - tan(atan2(monte, recule) - regard) / tan(deg_to_rad(camera.fov) / 2.0) / 2.0


func _camera() -> Node3D:
	return _heros.get_node("CameraPivot")


func _camera_au_repos() -> bool:
	return is_zero_approx(_camera().recul_ajoute) and is_zero_approx(_camera().get_node("PitchPivot/SpringArm3D/Camera3D").rotation.x)


func _camera_reculee() -> float:
	return float(Assaut.reglages()["demon"]["combat"]["camera"]["recul_m"])


func _bas_de_la_lame(corps: Node3D) -> Vector3:
	var lame: MeshInstance3D = corps.modele_racine.find_child("Lame", true, false)
	var os: Skeleton3D = lame.get_node(lame.skeleton)
	var tableaux := lame.mesh.surface_get_arrays(0)
	var lien: int = tableaux[Mesh.ARRAY_BONES][0]
	var place := os.global_transform * os.get_bone_global_pose(os.find_bone(lame.skin.get_bind_name(lien))) * lame.skin.get_bind_pose(lien)
	var bas := Vector3.INF
	for point: Vector3 in tableaux[Mesh.ARRAY_VERTEX]:
		if (place * point).y < bas.y:
			bas = place * point
	return bas


# Le démon au milieu de la salle, le héros à [param ou] de lui. Il prépare [param attaque],
# ou aucune si elle est vide.
func _essayer(attaque: String, ou: Vector3) -> float:
	var corps: Node3D = _demon.corps
	corps._changer_etat(corps.Etat.POURSUITE)
	corps.entree = Vector3.INF
	corps.onde = {}
	corps.braises.clear()
	corps._a_semer = 0
	corps.global_position = Lieu.place("salle")
	_heros.global_position = Lieu.place("salle") + ou + Vector3.UP * 0.05
	_heros.velocity = Vector3.ZERO
	corps.modele_racine.global_rotation.y = atan2(ou.x, ou.z) + corps.decalage_orientation
	_perso.restaurer_tout()
	corps._voulue = attaque
	corps._pause = 0.0 if attaque != "" else 9.0
	await _secondes(0.05)
	return float(_perso.obtenir_pv())


func _perdu(avant: float) -> float:
	return (avant - _perso.obtenir_pv()) / _perso.obtenir_pv_max()


# Une fois l'attaque passée, sans laisser partir la suivante.
func _fin(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		_demon.corps._pause = maxf(_demon.corps._pause, 1.0)
		await physics_frame


func _ses_attaques() -> void:
	print("\n-- Ses attaques --")
	var parts: Dictionary = Assaut.reglages()["demon"]["combat"]["attaques"]
	_perso.immortel = false
	var avant: float = await _essayer("poings", Vector3(0, 0, 4))
	_verifier(_demon.corps.coup.get("nom") == "poings", "il lève son épée")
	await _fin(1.0)
	_verifier(is_zero_approx(_perdu(avant)), "l'annonce ne blesse pas")
	await _fin(0.6)
	_verifier(absf(_perdu(avant) - 0.35) < 0.02, "devant lui, son épée prend %d %%" % roundi(_perdu(avant) * 100.0))
	var ecart := Vector2(_pointe.x - _rond["centre"].x, _pointe.z - _rond["centre"].z).length()
	_verifier(_pointe.y < 1.5 and ecart < _rond["rayon"], "sa lame tombe dans le rond annoncé, à %.1f m du milieu pour %.1f m de rayon, et à %.1f m du sol" % [
		ecart, _rond["rayon"], _pointe.y])
	avant = await _essayer("poings", Vector3(0, 0, 4))
	_heros.global_position = Lieu.place("salle") + Vector3(0, 0.05, -4)
	await _fin(1.6)
	_verifier(is_zero_approx(_perdu(avant)), "derrière lui, rien")
	avant = await _essayer("coulee", Vector3(0, 0, 12))
	await _fin(1.8)
	_verifier(absf(_perdu(avant) - float(parts["coulee"]["part_de_vie"])) < 0.02, "dans la ligne, sa coulée prend %d %%" % roundi(_perdu(avant) * 100.0))
	avant = await _essayer("coulee", Vector3(0, 0, 12))
	_heros.global_position += Vector3(2.5, 0, 0)
	await _fin(1.8)
	_verifier(is_zero_approx(_perdu(avant)), "un pas de côté suffit")
	await _essayer("coulee", Vector3(16, 0, 12))
	var longueurs: Array = _demon.corps._bandes(Vector3.RIGHT, parts["coulee"]).map(func(b: Dictionary) -> float: return b["long"])
	_demon.corps._changer_etat(_demon.corps.Etat.POURSUITE)
	_verifier(longueurs.min() < 16.0 and longueurs.max() <= 34.0, "une colonne arrête son feu (%.1f m au lieu de 34)" % longueurs.min())
	avant = await _essayer("onde", Vector3(0, 0, 9))
	await _fin(2.6)
	_verifier(absf(_perdu(avant) - float(parts["onde"]["part_de_vie"])) < 0.02, "debout, le cercle prend %d %%, une seule fois" % roundi(_perdu(avant) * 100.0))
	avant = await _essayer("onde", Vector3(0, 0, 9))
	while _demon.corps.onde.is_empty() or _demon.corps.onde["rayon"] < 6.4:
		_demon.corps._pause = 1.0
		await physics_frame
	Input.action_press("sauter")
	await _secondes(0.05)
	Input.action_release("sauter")
	await _fin(1.5)
	_verifier(is_zero_approx(_perdu(avant)), "on saute par-dessus")


func _il_marche() -> void:
	print("\n-- Il marche --")
	var corps: Node3D = _demon.corps
	await _essayer("", Vector3(0, 0, 18))
	var de := corps.global_position
	await _secondes(2.0)
	_verifier(corps.global_position.distance_to(de) > 6.0, "vers le héros, %.1f m en deux secondes" % corps.global_position.distance_to(de))
	_heros.global_position = Lieu.place("depart") + Vector3.UP * 0.1
	var vie: float = root.get_node("Joueur").assaut.vie
	var fermee: bool = _vagues.get_node("Herse").baissee()
	for i in 40:
		corps._pause = 9.0
		await _secondes(0.5)
		if Assaut.dans_la_cour(corps.global_position):
			break
	await _secondes(1.0)
	_verifier(fermee and not _vagues.get_node("Herse").baissee(), "la herse baissée cède devant lui")
	_verifier(Assaut.dans_la_cour(corps.global_position) and root.get_node("Joueur").assaut.vie < vie, "jusque dans le tombeau, qu'il abîme (%s)" % corps.global_position)


func _sa_colere() -> void:
	print("\n-- Il s'embrase --")
	var corps: Node3D = _demon.corps
	await _essayer("", Vector3(0, 0, 12))
	var allure: float = corps.vitesse
	corps.subir_degats(ceili(corps.pv_max * 0.5))
	await _secondes(0.1)
	_verifier(corps.phase == 2 and corps.vitesse > allure and corps.coup.get("nom") == "onde", "à la moitié de sa vie, plus vite, et son cercle part")
	await _essayer("coulee", Vector3(0, 0, 12))
	_verifier(corps.coup["bandes"].size() == 15, "trois lignes de feu")
	var avant: float = await _essayer("braises", Vector3(0, 0, 12))
	await _fin(2.6)
	_verifier(_perdu(avant) > 0.2, "resté en place sous les braises : %d %% de moins" % roundi(_perdu(avant) * 100.0))
	await _essayer("", Vector3(0, 0, 12))


# La manche arrêtée ou relancée : plus de démon, les torches se rallument, rien ne reste retenu.
func _il_s_en_va() -> void:
	print("\n-- La manche s'arrête --")
	_vagues.commande(PackedStringArray(["stop"]))
	await _secondes(1.5)
	_verifier(_demon.corps == null and _demon.etape == _demon.Etape.ATTEND and _vagues._retenues.is_empty(), "il n'est plus là")
	_verifier(_camera_au_repos(), "la caméra a repris sa place")
	_verifier(_allumees() == _torches().size(), "les %d torches brûlent sur %d" % [_allumees(), _torches().size()])


func _sa_mort() -> void:
	print("\n-- Sa mort --")
	_perso.restaurer_tout()
	var joueur := root.get_node("Joueur")
	var fini := [0, false]
	_vagues.vague_finie.connect(func(numero: int) -> void: fini[0] = numero)
	_demon.vaincu.connect(func() -> void: fini[1] = true)
	_appeler()
	await _secondes(12.0)
	var corps: Node3D = _demon.corps
	var bourse: int = joueur.inventaire.pieces
	corps.subir_degats(corps.pv_max)
	await _secondes(0.5)
	_verifier(fini[1] and fini[0] == 10 and joueur.assaut.prochaine == 11, "la manche 10 est repoussée, la 11 attend")
	_verifier(is_instance_valid(corps) and not corps.butin.is_empty(), "un objet l'attend sur son corps : %s" % corps.butin)
	_verifier(joueur.inventaire.pieces >= bourse + 500, "et de l'or dans la bourse")
	await _secondes(5.0)
	_verifier(is_equal_approx(_camera().recul_ajoute, _camera_reculee()), "la caméra montre sa chute")
	await _secondes(2.5)
	_verifier(_camera_au_repos(), "puis elle revient près du héros")
	_verifier(_allumees() == _torches().size(), "les torches se rallument, %d sur %d" % [_allumees(), _torches().size()])
	_verifier(_demon.etape == _demon.Etape.ATTEND and is_instance_valid(corps), "son corps reste jusqu'à la fouille")


# Le héros meurt pendant le coup : le démon lâche son attaque au même instant.
func _il_tue_le_heros() -> void:
	print("\n-- Sa coulée tue le héros --")
	_appeler()
	while _demon.corps == null or not _demon.corps.est_sorti():
		await _secondes(0.1)
	_perso.immortel = false
	await _essayer("coulee", Vector3(0, 0, 12))
	_perso.definir_pv(1)
	await _secondes(1.6)
	_verifier(not _perso.est_vivant(), "il ne lui restait qu'un point de vie")
	_verifier(not _demon.corps.feux._flambees.is_empty(), "le feu court quand même sur le sol")
