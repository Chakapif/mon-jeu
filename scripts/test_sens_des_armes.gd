extends "res://scripts/test_armes_en_main.gd"
## Toutes les armes et tous les boucliers, du héros et des PNJ, dans le bon sens.
## Rien à ajouter ici pour une nouvelle lame : sa forme dit où est son tranchant.
## Un bouclier, un arc ou une arbalète d'un nouveau modèle s'écrit dans AVANTS.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sens_des_armes.gd

## Le côté du modèle qui doit faire face à l'ennemi.
const AVANTS := {
	"shield_round": Vector3.BACK, "shield_badge": Vector3.BACK, "shield_square": Vector3.BACK,
	"Skeleton_Shield_Small_A": Vector3.BACK, "Skeleton_Shield_Large_A": Vector3.BACK,
	"Skeleton_Shield_Large_B": Vector3.BACK,
	"crossbow_1handed": Vector3.BACK, "Skeleton_Crossbow": Vector3.BACK,
	"bow_withString": Vector3.RIGHT,
	"ecu": Vector3.BACK, "bouclier_rond": Vector3.BACK, "arbalete": Vector3.BACK, "arbalete_neant": Vector3.BACK,
	"arc": Vector3.RIGHT, "arc_neant": Vector3.RIGHT,
}
## Sous cette épaisseur (m), le bord d'une lame coupe ; au-dessus de l'autre,
## c'est un dos.
const COUPE := 0.02
const DOS := 0.03


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	await _ouvrir("res://scenes/essai.tscn")
	await _tester_les_armes_du_heros()
	await _tester_les_armes_des_pnj()
	_scene.free()
	# Sur la carte de jeu, seuls la hache de combat et le sabre sont redressés (#254).
	print("\n== Carte de jeu ==")
	await _ouvrir("res://scenes/main.tscn")
	await _tester_les_armes_du_heros(["hache", "epee"])
	await _tester_les_armes_des_pnj(["squelette_guerrier", "squelette_bretteur"])
	_scene.free()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# [param seulement] : les identifiants à regarder ; vide : tous.
func _tester_les_armes_du_heros(seulement := []) -> void:
	print("\n-- Le héros --")
	(_joueur.get_node("ArbreAnimation") as AnimationTree).active = false
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	for objet: Dictionary in Catalogue.lister_objets():
		var place: String = objet.get("emplacement", "")
		if not place in ["arme", "bouclier"] or objet.get("modele", "") == "":
			continue
		if place == "bouclier" and objet["type"] != "armure":
			continue  # le livre du magicien ne se lève pas
		var id: String = objet["id"]
		if not seulement.is_empty() and not id in seulement:
			continue
		var pareilles := true
		for rarete: Dictionary in Catalogue.lister_raretes():
			var fiche := Catalogue.obtenir_objet("%s:%s" % [id, rarete["id"]])
			for cle in ["modele", "rotation_degres", "tenue", "main"]:
				pareilles = pareilles and fiche.get(cle) == objet.get(cle)
		_verifier(pareilles, id + " : tenu pareil à toutes les raretés")
		_donnees.inventaire.ajouter(id)
		_donnees.equiper(place, id)
		await _images(2)
		var piece: Node3D = _squelette(_joueur).get_node("Equipement_" + place).get_child(0)
		var visee: String = objet["tenue"].get("visee", "")
		# Sans « animations_vivantes » (carte de jeu), combat_joueur.gd joue lui-même les
		# gestes : les deux coups des capacités, sans l'enchaînement.
		var vivant := Catalogue.systeme_actif("animations_vivantes")
		var clips := ["vie/1H_Melee_Attack_Chop", "vie/1H_Melee_Attack_Slice_Diagonal", "vie/2H_Melee_Attack_Chop"] \
			if vivant else ["combat/1H_Melee_Attack_Chop", "combat/2H_Melee_Attack_Chop"]
		if visee != "":
			clips = [("vie/" if vivant else "combat/") + visee]
		elif place == "bouclier":
			clips = ["vie/Blocking" if vivant else "combat/Blocking"]
		for clip: String in clips:
			_verifier_le_sens(id, piece, lecteur, clip)
		_donnees.desequiper(place)
		await _images(1)


func _tester_les_armes_des_pnj(seulement := []) -> void:
	print("\n-- Les PNJ --")
	# Les nouveaux corps ont leurs armes dans le modèle (test_squelettes_realistes.gd).
	Catalogue.forcer_systeme("squelettes_realistes", false)
	for pnj: Dictionary in Catalogue.lister_pnjs():
		if pnj["equipement"].is_empty() or not seulement.is_empty() and not pnj["id"] in seulement:
			continue
		var e := _ennemi(pnj["id"])
		await _images(3)
		for attache in _squelette(e).find_children("*", "BoneAttachment3D", true, false):
			if not String(attache.bone_name).begins_with("handslot") or attache.get_child_count() == 0:
				continue  # un carquois ne se tient pas
			_verifier_le_sens(pnj["id"], attache.get_child(0), e.lecteur, "ennemi/" + e.anim_attaque)
		e.free()


# Un bouclier ou une arme à distance montre son avant ; une lame frappe du
# tranchant, pointe devant, la main sur le manche.
func _verifier_le_sens(qui: String, piece: Node3D, lecteur: AnimationPlayer, clip: String) -> void:
	var modele := piece.scene_file_path.get_file().get_basename()
	var nom := "%s, %s, %s" % [qui, modele, clip.get_file()]
	var geste := clip.get_file()
	if not lecteur.has_animation(clip):  # sinon on mesurerait une autre pose
		_verifier(false, "%s : le geste %s n'existe pas ici" % [nom, clip])
		return
	if AVANTS.has(modele):
		var avant: Vector3 = AVANTS[modele]
		var tir := avant != Vector3.BACK or modele.contains("rossbow") or modele.begins_with("arbalete")
		if tir or geste == "Blocking":
			var fin: float = _animations()["frappes"].get(geste, lecteur.get_animation(clip).length)
			_poser(lecteur, clip, fin if tir else 0.5)
			var repere := _repere(piece).basis.orthonormalized()
			_verifier((repere * avant).z > 0.7, "%s : face à l'ennemi (%.2f)" % [nom, (repere * avant).z])
			if avant == Vector3.BACK:
				_verifier(repere.y.y > 0.7, "%s : le haut en haut (%.2f)" % [nom, repere.y.y])
		else:  # un squelette ne lève pas son bouclier : il le porte au bras gauche
			_poser(lecteur, clip, 0.0)
			var dehors := (_repere(piece).basis.orthonormalized() * avant).x
			_verifier(dehors > 0.5, "%s : la face au dehors (%.2f)" % [nom, dehors])
		return
	var attache := piece.get_parent() as BoneAttachment3D
	if not attache.bone_name == "handslot.r":
		_verifier(false, "%s : modèle inconnu, écrire son avant dans AVANTS" % nom)
		return
	var bas := INF
	var haut := -INF
	for p in _sommets(piece):
		bas = minf(bas, p.y)
		haut = maxf(haut, p.y)
	_verifier(bas < 0.0 and haut > -bas, "%s : la main sur le manche (%.2f à %.2f m)" % [nom, bas, haut])
	if not _animations()["frappes"].has(geste) or geste.contains("Ranged"):
		return  # un mage lance un sort : son bâton ne frappe pas
	# Juste avant l'impact, la tête va au plus vite : c'est là que le sens compte.
	var touche := float(_animations()["frappes"][geste]) - 0.02
	var tete := Vector3(0.0, haut * 0.7, 0.0)
	_poser(lecteur, clip, touche)
	var repere := _repere(piece)
	_poser(lecteur, clip, touche + 0.01)
	var sens := (_repere(piece) * tete - repere * tete).normalized()
	_verifier(repere.basis.y.normalized().z > 0.3, "%s : pointe devant (%.2f)" % [nom, repere.basis.y.normalized().z])
	var bords := _bords(piece, haut)
	var cote := repere.basis.x.normalized().dot(sens)
	if bords.x < COUPE and bords.y > DOS:
		cote = -cote  # le tranchant est du côté -x
	elif not (bords.y < COUPE and bords.x > DOS):
		cote = absf(cote)  # deux tranchants, ou un bâton
	_verifier(cote > 0.7, "%s : le tranchant mène (%.2f), bords de %.3f et %.3f m" % [nom, cote, bords.x, bords.y])


# L'épaisseur de la lame à son bord -x et à son bord +x : la médiane de coupes
# faites dans sa moitié haute.
func _bords(piece: Node3D, haut: float) -> Vector2:
	var faces := _sommets(piece)
	var gauches := []
	var droites := []
	for n in 12:
		var y := haut * lerpf(0.45, 0.92, n / 11.0)
		var coupe: Array[Vector3] = []
		for i in range(0, faces.size(), 3):
			for j in 3:
				var a := faces[i + j]
				var b := faces[i + (j + 1) % 3]
				if (a.y - y) * (b.y - y) < 0.0:
					coupe.append(a.lerp(b, (y - a.y) / (b.y - a.y)))
		if coupe.size() < 3:
			continue
		var x := coupe.map(func(p: Vector3) -> float: return p.x)
		var marge: float = 0.03 * (x.max() - x.min()) + 0.002
		for bord in [[gauches, x.min(), 1.0], [droites, x.max(), -1.0]]:
			var z := coupe.filter(func(p: Vector3) -> bool: return (p.x - bord[1]) * bord[2] <= marge) \
				.map(func(p: Vector3) -> float: return p.z)
			bord[0].append(z.max() - z.min())
	gauches.sort()
	droites.sort()
	return Vector2(gauches[gauches.size() / 2], droites[droites.size() / 2])
