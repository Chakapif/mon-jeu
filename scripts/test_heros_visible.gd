extends SceneTree
## =============================================================================
## test_heros_visible.gd — Le rôdeur à la place du chevalier (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_heros_visible.gd
## Le rôdeur suit tous les clips du chevalier et tient toutes les armes. La carte
## de jeu, et une carte qui hérite de l'essai, gardent le chevalier au nœud près.
## Les mêmes contrôles sur le héros réaliste : test_heros_gestes.gd.

const Cartes := preload("res://scripts/cartes.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const BUTIN := preload("res://scripts/butin_joueur.gd")
const KNIGHT := "res://assets/kaykit/adventurers/Characters/gltf/Knight.glb"
## Des segments du corps, comparés entre le chevalier et le rôdeur.
const SEGMENTS := [["upperarm.l", "lowerarm.l"], ["upperarm.r", "lowerarm.r"],
	["lowerarm.l", "hand.l"], ["lowerarm.r", "hand.r"],
	["upperleg.l", "lowerleg.l"], ["upperleg.r", "lowerleg.r"],
	["lowerleg.l", "foot.l"], ["lowerleg.r", "foot.r"], ["hips", "head"]]
const MEMBRES := ["upperarm", "lowerarm", "wrist", "hand", "index", "middle", "ring", "pinky", "thumb",
	"upperleg", "lowerleg", "foot", "toes", "cape_"]

## Le corps contrôlé : sa clé dans heros.json, et le nombre de morceaux qui se voient.
var _cle := "rodeur"
var _morceaux := 4
## Entre le bouclier rangé et le dos, au plus (m).
var _vide_au_dos := 0.1
var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _pilote: Skeleton3D
var _corps: Skeleton3D
var _journal: Node
var _erreurs := Erreurs.new()


## Les erreurs de Godot qui passent par heros_visible.gd.
class Erreurs extends Logger:
	var nb := 0
	var premiere := ""

	func _log_error(_fonction: String, _fichier: String, _ligne: int, code: String, raison: String,
			_editeur: bool, _sorte: int, piles: Array[ScriptBacktrace]) -> void:
		for pile in piles:
			for i in pile.get_frame_count():
				if pile.get_frame_file(i).ends_with("/heros_visible.gd"):
					nb += 1
					if premiere == "":
						premiere = raison if raison != "" else code
					return


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	OS.add_logger(_erreurs)
	_donnees = root.get_node("Joueur")
	_ouvrir_un_journal()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("heros_realiste", false)  # l'autre corps : test_heros_gestes.gd
	await _ouvrir("essai")
	_verifier(_est_note("corps visible : Rôdeur encapuchonné"), "journal : le corps montré est écrit")
	_tester_le_corps()
	_tester_ce_qui_ne_change_pas()
	await _tester_les_clips()
	await _tester_les_armes()
	await _tester_casque_et_cape()
	await _tester_le_bouclier_range()
	await _tester_la_hache_du_bucheron()
	await _tester_un_long_travail()
	await _tester_un_ajout_au_pilote()
	await _tester_le_vol()
	await _tester_la_mort()
	await _tester_f1()
	_verifier(_erreurs.nb == 0, "du début à la fin, aucune erreur de Godot dans heros_visible.gd (%d)" % _erreurs.nb)
	OS.remove_logger(_erreurs)  # la suite provoque exprès un avertissement
	await _tester_corps_introuvable()
	print("\n-- Carte de jeu --")
	await _ouvrir("jeu")
	await _tester_le_chevalier(false)
	print("\n-- Une carte qui hérite de la carte d'essai --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	_verifier(Catalogue.systeme_actif("pique") and not Catalogue.systeme_actif("heros_rodeur"),
		"elle a les réglages de la carte d'essai, pas son héros")
	_verifier(current_scene.get_node("Essais/PanneauF1").find_child("Systeme_heros_rodeur", true, false) == null,
		"F1 ne propose pas le rôdeur")
	await _tester_le_chevalier()
	CarteHeritiere.ranger()
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


# Le vrai module du journal, comme dans test_fichier_de_partie.gd.
func _ouvrir_un_journal() -> void:
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal


func _est_note(texte: String, module := "heros") -> bool:
	return FileAccess.get_file_as_string(_journal._chemin_fichier).contains("[%s] %s" % [module, texte])


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame
	await process_frame


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin:
			break
	await _retrouver()


func _retrouver() -> void:
	await _images(10)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_pilote = _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0]
	_corps = _pilote.get_node_or_null("CopieDesPoses/Corps")


static func _ne_se_voit_pas(m: MeshInstance3D) -> bool:
	return m.layers == 0 and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _dessins(noeud: Node) -> Array:
	return noeud.find_children("*", "MeshInstance3D", true, false)


func _tester_le_corps() -> void:
	print("\n-- Le corps --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])
	_verifier(Catalogue.systeme_actif("heros_rodeur") and _corps != null, "la carte d'essai montre le rôdeur")
	var vus := _dessins(_corps)
	_verifier(vus.size() == _morceaux and vus.all(func(m) -> bool: return m.is_visible_in_tree() and m.layers == 1),
		"ses morceaux se voient (%d, attendu %d)" % [vus.size(), _morceaux])
	var caches := _dessins(_joueur.get_node("Knight")).filter(func(m) -> bool: return m.name.begins_with("Knight_"))
	_verifier(caches.size() == 9 and caches.all(_ne_se_voit_pas),
		"les 9 du chevalier ne se dessinent plus, ni leur ombre")
	_verifier(_joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)[0] == _pilote,
		"le premier squelette trouvé reste celui du chevalier")


static func _mesures(j: Node) -> Array:
	var c: CollisionShape3D = j.get_node("Collision")
	return [c.shape.radius, c.shape.height, c.position, j.get_node("CameraPivot").position,
		j.get_node("CameraPivot/PitchPivot/SpringArm3D").shape.radius, j.force_saut, j.gravite]


# Le corps change, pas le jeu.
func _tester_ce_qui_ne_change_pas() -> void:
	# Relue du disque : les formes d'une scène déjà chargée sont partagées.
	var neuf: Node = ResourceLoader.load("res://scenes/player.tscn", "",
		ResourceLoader.CACHE_MODE_IGNORE).instantiate()
	var formes := [_mesures(_joueur), _mesures(neuf)]
	_verifier(formes[0] == formes[1], "boîte de collision, caméra, saut : inchangés %s" % [formes[0]])
	_verifier(_joueur.vitesse == Catalogue.reglage("vitesse_joueur"), "vitesse inchangée (%.0f m/s)" % _joueur.vitesse)
	neuf.free()


# Le lecteur seul conduit la pose.
func _figer(fige: bool) -> void:
	var arbre: AnimationTree = _joueur.get_node("ArbreAnimation")
	arbre.set_process(not fige)
	if fige:
		arbre.active = false
	_joueur.set_physics_process(not fige)
	if not fige:
		_joueur.get_node("AnimationPlayer").stop()
		_joueur.reprendre_animation()


func _poser(clip: String, t: float) -> void:
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	lecteur.play(clip, 0.0)
	lecteur.seek(t, true)
	lecteur.pause()
	await process_frame
	await process_frame


func _sens(squelette: Skeleton3D, segment: Array) -> Vector3:
	return (squelette.get_bone_global_pose(squelette.find_bone(segment[1])).origin
		- squelette.get_bone_global_pose(squelette.find_bone(segment[0])).origin).normalized()


# Les moments du clip que le jeu montre. Le genou à terre du plongeon (plongeon.gd) est
# pris à « choc_moment » de sa durée et y reste : la suite du clip, couché, ne se voit jamais.
func _moments(clip: String) -> Array:
	var plongeon := Catalogue.reglages_plongeon()
	if not plongeon.is_empty() and clip == "plongeon/" + String(plongeon["choc_geste"]):
		var moment := float(plongeon["choc_moment"])
		return [moment, minf(moment + 0.05, 1.0)]
	return [0.0, 0.3, 0.6, 0.95]


# Tous les clips du lecteur, sans liste : ceux d'un autre chantier y passeront.
func _tester_les_clips() -> void:
	print("\n-- Les mouvements --")
	_figer(true)
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	var pire := 0.0
	var pire_clip := ""
	var glisse := 0.0
	var glisse_clip := ""
	var vus := {}
	for clip in lecteur.get_animation_list():
		if vus.has(clip.get_file()):
			continue
		vus[clip.get_file()] = true
		for part in _moments(clip):
			await _poser(clip, lecteur.get_animation(clip).length * part)
			for segment in SEGMENTS:
				var ecart := rad_to_deg(_sens(_pilote, segment).angle_to(_sens(_corps, segment)))
				if ecart > pire:
					pire = ecart
					pire_clip = "%s, à %d %%, %s-%s" % [clip, roundi(part * 100.0), segment[0], segment[1]]
			var pieds := absf(_plus_bas(_pilote) - _plus_bas(_corps) * _corps.scale.y)
			if pieds > glisse:
				glisse = pieds
				glisse_clip = clip
	# DIAGNOSTIC provisoire : le genou à terre, moment par moment.
	var plongeon := Catalogue.reglages_plongeon()
	var clip_choc := "plongeon/" + String(plongeon["choc_geste"])
	if lecteur.has_animation(clip_choc):
		for centieme in range(40, 100, 3):
			await _poser(clip_choc, lecteur.get_animation(clip_choc).length * centieme / 100.0)
			var ecarts := []
			for segment in SEGMENTS:
				ecarts.append("%s %.0f" % [segment[0], rad_to_deg(_sens(_pilote, segment).angle_to(_sens(_corps, segment)))])
			var dos := _sens(_pilote, ["hips", "head"])
			print("     choc %d %% (dos.y %.2f, longueur %.2f s) : %s" % [centieme, dos.y, lecteur.get_animation(clip_choc).length, ", ".join(ecarts)])
	_verifier(vus.size() > 20 and pire < 15.0,
		"%d clips : bras, jambes et dos suivent à %.1f° près (%s)" % [vus.size(), pire, pire_clip])
	_verifier(glisse < 0.2, "les pieds restent à la hauteur de ceux du chevalier, à %.2f m près (%s)" % [glisse, glisse_clip])
	_figer(false)


# Sans la cape : elle pend où elle veut (cape_heros.gd).
static func _plus_bas(squelette: Skeleton3D) -> float:
	var bas := INF
	for i in squelette.get_bone_count():
		if squelette.get_bone_name(i).begins_with("cape_"):
			continue
		bas = minf(bas, squelette.get_bone_global_pose(i).origin.y)
	return bas


func _attache(place: String) -> BoneAttachment3D:
	return _pilote.get_node_or_null("Equipement_" + place)


# L'arme est dans la paume, réduite, et pointe comme celle du chevalier.
func _tester_les_armes() -> void:
	print("\n-- Les armes --")
	var fiches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HerosVisible.chemin_fiches))
	var fiche: Dictionary = fiches[_cle]
	var prises: Dictionary = fiches["prises"]
	for objet: Dictionary in Catalogue.lister_objets():
		var place: String = objet.get("emplacement", "")
		if not place in ["arme", "bouclier"] or objet.get("modele", "") == "":
			continue
		if prises.get(String(objet["modele"]).get_file().get_basename(), {}).has("au_creux"):
			continue  # sans poignée ni sangle : le livre a son test, dans test_armes_heros.gd
		_donnees.inventaire.ajouter(objet["id"])
		_donnees.equiper(place, objet["id"])
		await _images(20)
		var attache := _attache(place)
		var cote := attache.bone_name.right(1)
		var prise := attache.global_position
		if place == "bouclier":
			prise -= attache.global_basis.z.normalized() * float(fiche["avance_bouclier"])
		var loin := prise.distance_to(_place("hand." + cote).lerp(_place("middle_01_" + cote), 0.8))
		_verifier(loin < 0.08, "%s : dans la paume (%.0f mm)" % [objet["id"], loin * 1000.0])
		_verifier(is_equal_approx(snappedf(attache.global_basis.get_scale().y, 0.001), fiche["echelle_objets"]),
			"%s : à sa taille" % objet["id"])
		var chevalier := _pilote.global_basis * _pilote.get_bone_global_pose(_pilote.find_bone(attache.bone_name)).basis
		var ecart := rad_to_deg(chevalier.get_rotation_quaternion().angle_to(attache.global_basis.orthonormalized().get_rotation_quaternion()))
		# Sauf celle qu'il porte à sa façon (« repos » ou « debout » d'une prise) : test_armes_heros.gd.
		var sa_prise: Dictionary = prises.get(String(objet["modele"]).get_file().get_basename().trim_suffix("_neant"), {})
		var a_sa_facon := sa_prise.has("repos") or sa_prise.has("debout")
		_verifier(a_sa_facon or ecart < 10.0, "%s : pointe comme celle du chevalier, à %.1f° près" % [objet["id"], ecart])
		var os := _corps.find_bone("middle_02_" + cote)
		_verifier(_corps.get_bone_pose_rotation(os).angle_to(_corps.get_bone_rest(os).basis.get_rotation_quaternion()) > 0.8,
			"%s : les doigts serrent" % objet["id"])
		if place == "bouclier":
			for bout in ["hand.", "lowerarm."]:  # au dos du bouclier, son +Z est la face
				var devant := (attache.global_transform.affine_inverse() * _place(bout + cote)).z
				_verifier(devant < -0.08, "%s : le bras reste derrière lui (%.2f)" % [objet["id"], devant])
		_donnees.desequiper(place)
	await _images(3)
	var libre := _corps.find_bone("middle_02_r")
	_verifier(_corps.get_bone_pose_rotation(libre).angle_to(_corps.get_bone_rest(libre).basis.get_rotation_quaternion()) < 0.8,
		"sans arme, la main se rouvre")


# La capuche fait partie de la tenue : rien d'autre ne se met sur sa tête.
func _tester_casque_et_cape() -> void:
	for piece in [["casque", "casque"], ["cape", "cape"]]:
		_donnees.inventaire.ajouter(piece[1])
		_donnees.equiper(piece[0], piece[1])
	await _images(3)
	var visibles := 0
	for nom in ["Knight_Helmet", "Knight_HelmetVisor", "Knight_Cape"]:
		visibles += _joueur.get_node("Knight").find_child(nom, true, false).layers
	_verifier(visibles == 0, "casque et cape du chevalier portés : ils ne flottent pas autour du rôdeur")
	for piece in ["casque", "cape"]:
		_donnees.desequiper(piece)


# Le tronc et la tête, vus du bouclier rangé, en mètres : z au-delà de 0, il est traversé.
# Les bras, eux, passent derrière lui dans une esquive : aucune place ne l'évite.
func _corps_vu_du_bouclier() -> Dictionary:
	var bouclier: Node3D = _attache("bouclier").get_child(0)
	var ici := bouclier.global_transform.orthonormalized().affine_inverse()
	var boite: AABB = (bouclier.find_children("*", "MeshInstance3D", true, false) + [bouclier]).filter(
		func(n: Node) -> bool: return n is MeshInstance3D)[0].get_aabb()
	var bord := boite.size * bouclier.global_basis.get_scale() * 0.4
	var dehors := -INF
	for piece: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		var os := []
		var du_tronc := []
		for i in piece.skin.get_bind_count():
			var nom := piece.skin.get_bind_name(i)
			var numero := _corps.find_bone(nom) if nom != &"" else piece.skin.get_bind_bone(i)
			du_tronc.append(not MEMBRES.any(func(m: String) -> bool: return _corps.get_bone_name(numero).begins_with(m)))
			os.append(ici * _corps.global_transform * _corps.get_bone_global_pose(numero) * piece.skin.get_bind_pose(i))
		for s in piece.mesh.get_surface_count():
			var donnees := piece.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = donnees[Mesh.ARRAY_VERTEX]
			var par_point: int = donnees[Mesh.ARRAY_BONES].size() / points.size()
			for i in range(0, points.size(), 4):
				var p := Vector3.ZERO
				var tronc := 0.0
				for j in par_point:
					if du_tronc[donnees[Mesh.ARRAY_BONES][i * par_point + j]]:
						tronc += donnees[Mesh.ARRAY_WEIGHTS][i * par_point + j]
					p += os[donnees[Mesh.ARRAY_BONES][i * par_point + j]] * points[i] * donnees[Mesh.ARRAY_WEIGHTS][i * par_point + j]
				if tronc > 0.5 and absf(p.x) < bord.x and absf(p.y) < bord.y:
					dehors = maxf(dehors, p.z)
	return {"dehors": dehors}


# Arc et arbalète : le bouclier est contre son dos. Quand il pare, l'arme prend sa
# place et lui passe au bras, dans l'image même de l'appui.
func _tester_le_bouclier_range() -> void:
	print("\n-- Le bouclier dans le dos --")
	var combat: Node = _joueur.get_node("CombatJoueur")
	combat.sans_recharge = true
	for arme: String in ["arc", "arbalete"]:
		for bouclier: String in ["ecu", "bouclier_rond", ""]:
			_donnees.inventaire.ajouter(arme)
			_donnees.equiper("arme", arme)
			_donnees.desequiper("bouclier")
			if bouclier != "":
				_donnees.inventaire.ajouter(bouclier)
				_donnees.equiper("bouclier", bouclier)
			await _images(20)
			var nom := "%s et %s" % [arme, bouclier if bouclier != "" else "aucun bouclier"]
			var main := _attache("arme").bone_name
			if bouclier != "":
				var range_la := _attache("bouclier").get_child(0) as Node3D
				_verifier(_attache("bouclier").bone_name == "chest" and range_la.transform
					== HerosVisible.bouclier_au_dos(_joueur, Transform3D.IDENTITY, range_la.scene_file_path), "%s : rangé, à la place de heros.json" % nom)
				await _comparer_au_dos(nom, arme)
			combat.lancer("blocage")
			var garde := _pilote.get_node_or_null("BouclierDeGarde") if bouclier == "" else _attache("bouclier")
			_verifier(combat.bouclier_leve() and garde != null and garde.bone_name == "handslot.l"
				and _attache("arme").bone_name == "chest", "%s : il pare, le bouclier est au bras et l'arme au dos, tout de suite" % nom)
			await _images(10)
			combat.interrompre()
			await process_frame
			await process_frame
			_verifier(_attache("arme").bone_name == main and (bouclier == "" or _attache("bouclier").bone_name == "chest"),
				"%s : la garde finie, tout revient" % nom)
			_verifier(combat.lancer("coup_rapide"), "%s : il tire aussitôt après" % nom)
			await _images(60)
	_verifier(_est_note("il pare : l'arme au dos, le bouclier au bras") and _est_note("parade finie : l'arme en main"),
		"journal : la parade range l'arme, puis la rend")
	_donnees.desequiper("bouclier")
	_donnees.desequiper("arme")
	combat.sans_recharge = false


func _comparer_au_dos(nom: String, arme: String) -> void:
	var clips := ["Idle", "Running_A", "Running_Strafe_Left", "Running_Strafe_Right", "Walking_Backwards", "Dodge_Forward",
		"Jump_Idle", Catalogue.obtenir_objet(arme)["tenue"]["visee"]]
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	AnimationsKayKit.charger(lecteur, _joueur.get_node("Knight"), "dos", clips, [])
	_figer(true)
	var pire := -INF
	var ou := ""
	for clip: String in clips:
		for part in [0.1, 0.35, 0.6, 0.85]:
			await _poser("dos/" + clip, lecteur.get_animation("dos/" + clip).length * part)
			var dehors: float = _corps_vu_du_bouclier()["dehors"]
			if dehors > pire:
				pire = dehors
				ou = clip
	print("        au plus près : %.3f m, pendant %s" % [pire, ou])
	_verifier(pire < 0.0 and pire > -_vide_au_dos, "%s : contre son dos, sans le traverser (%.2f m, %s)" % [nom, -pire, ou])
	_figer(false)
	lecteur.remove_animation_library("dos")
	await _images(20)


# Au bout du coup, le fer touche l'écorce : ni devant, ni derrière le tronc.
func _tester_la_hache_du_bucheron() -> void:
	const Arbres := preload("res://scripts/arbres.gd")
	var bucheron: Node = _scene.get_node("Bucheron")
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_01")
	_donnees.inventaire.vider()  # toutes les armes y sont passées : plus de place pour le bois
	_donnees.inventaire.ajouter("hache_bucheron")
	var avant := _joueur.global_position
	_joueur.global_position = arbre.global_position + Vector3(Arbres.rayon_tronc(arbre) + 0.9, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	await _images(40)
	bucheron.couper(arbre)
	var pres := INF
	for i in 60:
		await physics_frame
		await process_frame
		if bucheron._hache == null:
			break
		var fer: Vector3 = (bucheron._hache.get_child(0) as Node3D).global_transform * Vector3(0.0, 0.65, 0.0)
		pres = minf(pres, Vector2(fer.x - arbre.global_position.x, fer.z - arbre.global_position.z).length() - Arbres.rayon_tronc(arbre))
	_verifier(pres > 0.0 and pres < 0.22, "hache de bûcheron : le fer s'arrête dans l'écorce (son milieu à %.2f m)" % pres)
	bucheron.interrompre()
	_joueur.global_position = avant
	_joueur.velocity = Vector3.ZERO
	await _images(40)


# À deux mains, ses bras sont repris à chaque image, à partir de la précédente : le
# moindre écart grandirait jusqu'à casser le bras. Il travaille donc très longtemps.
func _tester_un_long_travail() -> void:
	const Arbres := preload("res://scripts/arbres.gd")
	_donnees.inventaire.ajouter("pioche")
	var avant := _joueur.global_position
	for cas: Array in [["Mineur", _scene.get_node("Essais/Rochers").get_child(0)], ["Bucheron", _scene.get_node("DecorsForest/Tree_01")]]:
		var metier: Node = _scene.get_node(cas[0])
		var cible: StaticBody3D = cas[1]
		var loin := cible.global_position + Vector3(Arbres.rayon_tronc(cible) + 1.5, 0.8, 0.0)
		var face := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			loin, cible.global_position + Vector3.UP * 0.8, 5, [_joueur.get_rid()]))  # décor et arbres
		_verifier(face.get("collider") == cible, "%s : rien entre lui et %s" % [cas[0], cible.name])
		_joueur.global_position = face["position"] + Vector3(1.2, -0.5, 0.0)
		_joueur.velocity = Vector3.ZERO
		await _images(40)
		_verifier(metier.couper(cible), "%s : au travail, à deux mains" % cas[0])
		metier._coups_prevus = 1000
		var pire := 0.0
		for i in 1500:
			await process_frame
			for os in _corps.get_bone_count():
				var ecart := (_corps.get_bone_pose_scale(os) - _corps.get_bone_rest(os).basis.get_scale()).length()
				pire = maxf(pire, ecart if is_finite(ecart) else INF)
		_verifier(metier.coupe_en_cours() and pire < 0.00001, "%s : après 1500 images, ses os ont gardé leur taille (écart %f)" % [cas[0], pire])
		metier.interrompre()
	_verifier(_erreurs.nb == 0, "aucune erreur de Godot dans heros_visible.gd (%d) %s" % [_erreurs.nb, _erreurs.premiere])
	_joueur.global_position = avant
	_joueur.velocity = Vector3.ZERO
	await _images(40)


# Un script qui retouche la pose du chevalier plus tard : le rôdeur le suit.
func _tester_un_ajout_au_pilote() -> void:
	var ajout := SkeletonModifier3D.new()
	_pilote.add_child(ajout)
	await _images(2)
	_verifier(ajout.get_index() < _pilote.get_node("CopieDesPoses").get_index()
		and _pilote.get_node("CopieDesPoses").get_index() < _pilote.get_node("HerosVisible").get_index(),
		"une retouche ajoutée au chevalier passe avant la copie")
	ajout.free()


func _tester_le_vol() -> void:
	print("\n-- Le vol, la mort --")
	var vol: Node = _joueur.get_node("VolPlane")
	vol.decoller()
	for i in 600:
		await physics_frame
		if vol.etat == vol.Etat.PLANE:
			break
	await _images(40)
	var tete := _place("head")
	var aile: MeshInstance3D = _dessins(vol._voile)[0]
	var haut := (aile.global_transform * aile.get_aabb().get_center()).y - tete.y
	_verifier(vol._voile.visible and haut > 0.2, "en vol : l'aile est au-dessus de sa tête (%.2f m)" % haut)
	_verifier((tete - _place("foot.l")).normalized().y < 0.95, "en vol : il est penché")
	vol.arreter()
	for i in 600:
		await physics_frame
		if _joueur.is_on_floor():
			break
	await _images(20)


func _hauteur(os: String) -> float:
	return _place(os).y - _joueur.global_position.y


func _place(os: String) -> Vector3:
	return _corps.global_transform * _corps.get_bone_global_pose(_corps.find_bone(os)).origin


func _tester_la_mort() -> void:
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_joueur.get_node("StatsVitales").invincible = false
	_joueur.get_node("StatsVitales").blesser(100000)
	var retour: Node = _joueur.get_node("RetourAuSpawn")
	var hauteurs := []
	for i in 300:  # le temps de tomber
		await _images(1)
		hauteurs = [_hauteur("head"), _hauteur("hips"), _hauteur("foot.l")]
		if hauteurs.max() < 0.45 or _donnees.personnage.est_vivant():
			break
	_verifier(not _donnees.personnage.est_vivant() and hauteurs.min() > -0.02 and hauteurs.max() < 0.45,
		"mort : couché sur le sol %s" % [hauteurs])
	for i in 600:
		await physics_frame
		if not retour.en_cours():  # l'image est revenue
			break
	await _images(30)
	var debout := _hauteur("head")
	_verifier(debout > 1.6, "revenu : debout (%.2f m)" % debout)


func _tester_f1() -> void:
	print("\n-- F1 --")
	# Le planeur s'accroche au chevalier : on le retire pour comparer celui-ci à son fichier.
	Catalogue.forcer_systeme("planeur", false)
	for allume in [false, true]:
		var ancienne := current_scene.get_instance_id()
		var onglets: Node = current_scene.get_node("Essais/PanneauF1")._onglets
		onglets.montrer(true)
		onglets.choisir("heros")
		var coche := onglets.find_child("Systeme_heros_rodeur", true, false) as CheckBox
		_verifier(coche.button_pressed != allume, "la case dit ce que l'on voit")
		coche.button_pressed = allume
		onglets.appliquer()
		for i in 1200:
			await physics_frame
			if current_scene != null and current_scene.get_instance_id() != ancienne and current_scene.is_node_ready():
				break
		await _retrouver()
		_verifier((_corps != null) == allume, "F1 montre le %s" % ("rôdeur" if allume else "chevalier"))
		_verifier(_est_note("Système « heros_rodeur » %s" % ("allumé" if allume else "éteint"), "reglage"),
			"journal : le choix est écrit")
		if not allume:
			await _tester_le_chevalier()


func _tester_corps_introuvable() -> void:
	var fiches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HerosVisible.chemin_fiches))
	fiches["rodeur"]["modele"] = "res://personne.glb"
	var vraies := HerosVisible.chemin_fiches
	HerosVisible.chemin_fiches = "user://heros_introuvable.json"
	var fichier := FileAccess.open(HerosVisible.chemin_fiches, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(fiches))
	fichier.close()
	var chevalier: Node3D = load(KNIGHT).instantiate()
	root.add_child(chevalier)
	_verifier(HerosVisible.habiller(chevalier) == null and _dessins(chevalier).all(func(m) -> bool: return m.layers == 1),
		"corps introuvable : le chevalier reste, visible")
	_verifier(_est_note("corps « res://personne.glb » introuvable : le chevalier reste"), "journal : le corps introuvable est écrit")
	chevalier.free()
	DirAccess.remove_absolute(HerosVisible.chemin_fiches)
	HerosVisible.chemin_fiches = vraies


# Système éteint : le chevalier, comparé nœud par nœud à son fichier.
func _tester_le_chevalier(range_son_bouclier := true) -> void:
	await _tester_son_bouclier(range_son_bouclier)
	_verifier(_corps == null and _pilote.get_node_or_null("HerosVisible") == null, "elle garde le chevalier")
	var neuf: Node = load(KNIGHT).instantiate()
	root.add_child(neuf)
	if Catalogue.systeme_actif("equipement_16"):  # seize emplacements : casque et cape se retirent
		for emplacement in Catalogue.lister_emplacements():
			for nom in emplacement.get("pieces_du_modele", []):
				neuf.find_child(nom, true, false).visible = _donnees.personnage.equipement.obtenir(emplacement["id"]) != ""
	if Catalogue.systeme_actif("deplacements_fins"):  # un nœud de plus, qui tourne le bassin
		var bassin := BassinCourse.new()
		bassin.name = "BassinCourse"
		neuf.find_children("*", "Skeleton3D", true, false)[0].add_child(bassin)
	var attendu := _decrire(neuf)
	var vu := _decrire(_joueur.get_node("Knight"))
	for ligne in vu + attendu:
		if not (ligne in vu and ligne in attendu):
			print("        écart : ", ligne)
	_verifier(vu == attendu, "ses %d nœuds sont ceux de Knight.glb, sans rien de plus" % attendu.size())
	neuf.free()


# Le chevalier, l'arc en main, comme avant : son bouclier est dans son dos, ou à son
# bras sur la carte de jeu. Quand il pare, ni l'un ni l'autre ne bouge.
func _tester_son_bouclier(au_dos: bool) -> void:
	for objet in ["arc", "ecu"]:
		_donnees.inventaire.ajouter(objet)
		_donnees.equiper(Catalogue.obtenir_objet(objet)["emplacement"], objet)
	await _images(5)
	var combat: Node = _joueur.get_node("CombatJoueur")
	var arme := _attache("arme")
	var bouclier := _attache("bouclier")
	_verifier(arme.bone_name == "handslot.l" and bouclier.bone_name == ("chest" if au_dos else "handslot.l")
		and (not au_dos or bouclier.get_child(0).transform == BUTIN.BOUCLIER_AU_DOS),
		"l'arc en main, le bouclier est %s, comme avant" % ("dans son dos" if au_dos else "à son bras"))
	combat.lancer("blocage")
	_verifier(combat.bouclier_leve() and _attache("arme") == arme and _attache("bouclier") == bouclier,
		"il pare : rien ne change de place")
	combat.interrompre()
	_donnees.desequiper("arme")
	_donnees.desequiper("bouclier")
	await _images(5)


static func _est_accroche(noeud: Node) -> bool:
	while noeud != null and not noeud is BoneAttachment3D:
		noeud = noeud.get_parent()
	return noeud != null


# Les armes accrochées ne comptent pas : elles étaient déjà là avant.
func _decrire(modele: Node) -> Array:
	var liste := []
	for noeud in modele.find_children("*", "", true, false):
		if _est_accroche(noeud):
			continue
		# Godot numérote lui-même les nœuds sans nom : « @...@2020 ».
		var nom: String = noeud.name if not "@" in noeud.name else ""
		var ligne := [str(modele.get_path_to(noeud.get_parent())), nom, noeud.get_class()]
		if noeud is MeshInstance3D:
			ligne.append_array([noeud.mesh, noeud.visible, noeud.layers, noeud.cast_shadow, noeud.transform])
		if noeud is Skeleton3D:
			ligne.append_array([noeud.transform, noeud.get_bone_count()])
		liste.append(ligne)
	return liste
