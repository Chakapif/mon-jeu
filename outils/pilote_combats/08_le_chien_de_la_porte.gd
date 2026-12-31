extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 08_le_chien_de_la_porte.gd — Quête 8 : Garm et sa chaîne, pour le pilote de l'alpha
## =============================================================================
## « garm » : l'arche ouverte devant les ruines (scripts/histoire/acte2a/aux_ruines.gd) mène à
## sa cour, un monde posé loin sur la même carte (passage_monde.gd). Il y marche (A, D, W).
## Là, le duel : 08_le_chien_de_la_porte/garm.gd (la chaîne enroulée autour des fûts, au clavier et à
## la souris).
## « ombres » : Garm à terre, il repasse le portail de retour, puis le pilote commun reprend.

const MainsSouris := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Duel := preload("res://outils/pilote_combats/08_le_chien_de_la_porte/garm.gd")
const ARCHE_S := 90.0

var bilan := {}
var _duel: Duel = null
var _duel_depuis := 0.0
var _duel_bas := 1.0


func debut(p, etape: Dictionary) -> bool:
	au_but = false
	match str(etape.get("id", "")):
		"enchanter":
			# Une chose sur le chemin (en_chemin.gd) qui ne retient pas l'histoire : laissée dès que
			# le héros est « à la suite » (« depasse » de la fiche, vers les ruines). Comme un joueur
			# pressé, il va droit aux ruines.
			return _aux_ruines(p, {}, 15.0, "la rune de Mélusine laissée : droit aux ruines")
		"ruines":
			# Fait à « rayon_m » du milieu des ruines (aux_ruines.gd, « arriver ») ; les morts qui
			# grattent la porte se retournent : il les combat.
			return _aux_ruines(p, etape, float(etape.get("rayon_m", 20.0)) * 0.6, "les ruines sous la neige")
		"garm":
			# Le duel est à 08_le_chien_de_la_porte/garm.gd : l'arche, le combat, tout au même endroit.
			_duel = Duel.new(MainsSouris.new(p), etape)
			_duel_depuis = p._temps
			_duel_bas = 1.0
			p._noter("Garm : il va à l'arche des ruines, puis l'étrangle avec sa chaîne")
			return true
		"ombres":
			var cour := _la_cour(p)
			if cour != null and distance(p, cour) < 200.0:
				var retour := _portail_de_retour(p, cour)
				var depuis: float = p._temps
				while retour != null and bool(retour.get("verrouille")) and p._temps - depuis < 30.0:
					await attendre(p, 0.5)  # le combat gagné, il s'allume
				if retour != null:
					await _traverser(p, retour, "le portail de retour de la cour")
				else:
					p._noter("Garm : pas de portail de retour allumé dans la cour (retour permis : %s)" % cour.retour_permis())
			# La nuit tombe à « approche_m » des ruines (aux_ruines.gd, « nuit ») : il y va et regarde.
			return _aux_ruines(p, etape, float(etape.get("approche_m", 30.0)) * 0.5, "la porte des ruines, la nuit des ombres")
	return false


func _aux_ruines(p, etape: Dictionary, rayon: float, pourquoi: String) -> bool:
	var ruines := noeud_au_script(p, "acte2a/ruines_sous_la_neige.gd")
	var point := Vector3.INF
	if etape.get("lieu") is Array:
		point = Vector3(float(etape["lieu"][0]), 0.0, float(etape["lieu"][2]))
	if ruines == null and point == Vector3.INF:
		p._noter("ruines : ni ruines sur la carte ni point dans la fiche, le pilote commun joue l'étape")
		return false
	aller_au_but(p, ruines, point, rayon, pourquoi)
	return true


func image(p, _etape: Dictionary) -> bool:
	if _duel != null:
		if not heros_vivant(p):
			return false
		_duel_bas = minf(_duel_bas, float(vie(p)) / maxf(vie_max(p), 1.0))
		var continue_: bool = _duel.jouer(1.0 / 60.0)
		_duel._mains.livrer()
		return continue_
	battement(p, "le combat de l'étape")
	if au_but:
		return tenir_le_but(p)
	return false


## Pour le pilote de l'alpha : pas de marche d'approche avant « garm », le duel va lui-même à l'arche.
func presse(etape: Dictionary) -> bool:
	return str(etape.get("id", "")) == "garm"


func fin(p, _etape: Dictionary) -> void:
	if _duel != null:
		if heros_vivant(p):
			_duel._mains.lacher_tout()
		bilan = {"etape": "08_le_chien_de_la_porte/garm", "gagne": _duel.a_terre(), "mort": not heros_vivant(p), "duree_s": roundi(p._temps - _duel_depuis),
			"vie_au_plus_bas": roundi(_duel_bas * 100.0), "vie_de_garm": _duel.vie_de_garm(), "etranglements": _duel.etranglements,
			"bues": _duel.bues(), "gestes": _duel.gestes, "echec": _duel.echec}
		p._noter("Garm : %s" % JSON.stringify(bilan))
		_duel = null
		return
	lacher(p)
	if au_but:
		p._noter("ruines, au but : %s" % chiffres(p))


# --- Entrer, sortir -------------------------------------------------------------------

func _la_cour(p) -> Node3D:
	return noeud_au_script(p, "mondes/garm/cour_de_garm.gd")


## L'arche des ruines, celle que l'étape a ouverte (aux_ruines.gd).
func _arche(p) -> Node3D:
	var etape := noeud_du_script(p, "histoire/acte2a/aux_ruines.gd")
	var arche: Variant = etape.get("_arche") if etape != null else null
	if is_instance_valid(arche) and arche is Node3D and (arche as Node3D).is_inside_tree():
		return arche
	return null


## Le portail de retour du monde où il est (passage_monde.gd, « portail »).
func _portail_de_retour(p, _cour_ici: Node3D) -> Node3D:
	var passage := noeud_du_script(p, "mondes/passage_monde.gd")
	var portail: Variant = passage.get("portail") if passage != null else null
	return portail if is_instance_valid(portail) and portail is Node3D else null


## À pied jusque dans [param passage] (A, D, W), jusqu'à ce qu'il ait traversé (signal
## « traverse ») ou ARCHE_S secondes.
func _traverser(p, passage: Node3D, nom: String) -> void:
	var passe := [false]
	var sur_passage := func(_joueur: Node3D) -> void: passe[0] = true
	passage.traverse.connect(sur_passage, CONNECT_ONE_SHOT)
	var depuis: float = p._temps
	var de: Vector3 = p._joueur.global_position
	p._noter("Garm : il va à %s, à %.0f m" % [nom, distance(p, passage)])
	while not passe[0] and is_instance_valid(passage) and heros_vivant(p) and p._temps - depuis < ARCHE_S:
		var vers: Vector3 = passage.global_position - p._joueur.global_position
		p._orienter(vers)
		tenir(p, KEY_W, true)
		await p.physics_frame
	lacher(p)
	if is_instance_valid(passage) and passage.traverse.is_connected(sur_passage):
		passage.traverse.disconnect(sur_passage)
	for i in 120:  # le voile, puis l'autre monde
		await p.physics_frame
	p._noter("Garm : %s %s en %d s ; héros de %s à %s" % [nom, "traversé" if passe[0] else "PAS traversé", roundi(p._temps - depuis),
		p._arrondi(de), p._arrondi(p._joueur.global_position)])
