extends Node
## =============================================================================
## butin_laisse.gd — Ce qu'un boss devait à ce héros, et qu'il n'a pas pris, l'attend dehors
## =============================================================================
## Garm et le gardien des orages ne se combattent qu'une fois : l'arche se ferme, le cercle se
## tait. Reparti sans fouiller, ou la partie rouverte avant, le héros perdait leur butin pour
## toujours ; et dans les parties d'avant, leurs corps ne portaient rien. Un coffre pose donc ce
## qui reste à une place fixe de la carte : là où s'ouvrait l'arche, au bord du cercle.
##
## Posé dans scenes/essai.tscn. Rien n'est gardé ici : ce que le héros a déjà gagné est dans
## gains_fixes.gd, et rien ne se gagne deux fois. Un corps qui porte encore ce butin (boss pas
## fouillé, ou combattu de nouveau par un bouton d'essai) passe avant : le coffre s'en va, et ne
## revient que s'il reste quelque chose à prendre. Places et conditions : « laisses » sous
## « sans_hasard », data/essai/butin.json.
##   "etape" : "<quête>/<étape>"   l'histoire l'a dépassée ;
##   "lieu"  : ["<id>", "<étape>"] ce lieu vivant en est là ;
##   "sauf_s_il_l_a" : "cuirasse:epique" : pas de coffre s'il a déjà cette pièce (sur lui, dans son
##             sac ou dans son coffre), d'où qu'elle vienne ;
##   "nom"   : écrit au-dessus du coffre ; "dit" : la phrase, une fois par ouverture de la carte.

const GainsFixes := preload("res://scripts/gains_fixes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Histoire := preload("res://scripts/histoire/histoire.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const COFFRE := preload("res://scenes/coffre.tscn")
const SigneButin := preload("res://scripts/signe_butin.gd")
const D_UN_BOSS := preload("res://scripts/coffre_d_un_boss.gd")
const REGARD_S := 0.5
const DIT_APRES_S := 4.0  # la carte rouverte, ou l'écran noir du retour passé
const HAUT := 60.0  # m : plus haut que tout relief, pour chercher le sol

var _dans := 3.0  # le temps que la carte se pose
var _poses := {}  # source -> son coffre


func _process(delta: float) -> void:
	_dans -= delta
	if _dans > 0.0:
		return
	_dans = REGARD_S
	var laisses: Dictionary = GainsFixes.reglages().get("laisses", {})
	for source: String in laisses:
		var attend := du(source, laisses[source])
		if not _poses.has(source):
			if attend:
				_poser(source, laisses[source])
		elif not attend and not _poses[source].butin.is_empty():
			_retirer(source)


## Vrai si ce boss est vaincu, que le héros n'a pas tout pris, et qu'aucun corps ne le porte encore.
func du(source: String, fiche: Dictionary) -> bool:
	return not GainsFixes.contenu(get_node("/root/Joueur"), source).is_empty() and _vaincu(fiche) \
		and not _tombe_encore() and not _il_l_a(str(fiche.get("sauf_s_il_l_a", ""))) \
		and not get_tree().get_nodes_in_group("ennemis").any(func(e: Node) -> bool:
			return e.get("butin") is Dictionary and str(e.butin.get(GainsFixes.GAIN, "")).begins_with(source + "#"))


# Vorndrak tué en vol ne porte son butin qu'une fois par terre (dragon_combat.gd).
func _tombe_encore() -> bool:
	return get_tree().get_nodes_in_group("dragon_combat").any(func(d: Node) -> bool: return d.situation == d.Situation.CHUTE)


func _il_l_a(piece: String) -> bool:
	if piece == "":
		return false
	var joueur := get_node("/root/Joueur")
	var cles: Array = joueur.inventaire.vers_dictionnaire().keys()
	cles.append_array(get_node("/root/Sauvegarde").coffre.vers_dictionnaire().keys())
	cles.append_array(joueur.personnage.equipement.vers_dictionnaire().values())
	return cles.any(func(c: Variant) -> bool: return str(c) == piece or str(c).begins_with(piece + ":"))


func _vaincu(fiche: Dictionary) -> bool:
	if fiche.has("lieu"):
		var lieu := LieuVivant.trouver(get_tree(), fiche["lieu"][0])
		return lieu != null and lieu.etape == fiche["lieu"][1]
	var histoire := Histoire.ici(self)
	if histoire == null or histoire.deroulement == null:
		return false
	var d = histoire.deroulement
	var quete := Recit.quete(str(fiche["etape"]).get_slice("/", 0), d.dossier)
	if quete.is_empty():
		return false
	match d.situation(quete):
		"finie":
			return true
		"en_cours":
			var rangs: Array = quete["etapes"].map(func(e: Dictionary) -> String: return str(e.get("id", "")))
			return d.numero_etape() > rangs.find(str(fiche["etape"]).get_slice("/", 1))
	return false


func _poser(source: String, fiche: Dictionary) -> void:
	var carte := get_tree().current_scene as Node3D
	var y: Variant = PlaceDeCombat.terrain(carte, Vector3(float(fiche["x"]), HAUT, float(fiche["z"])))
	var coffre := COFFRE.instantiate()
	coffre.set_script(D_UN_BOSS)
	coffre.gain = source
	coffre.name = "ButinLaisse_" + source.get_slice(":", 1)
	coffre.position = Vector3(float(fiche["x"]), 0.0 if y == null else float(y), float(fiche["z"]))
	coffre.rotation.y = deg_to_rad(float(fiche.get("cap_deg", 0.0)))
	_poses[source] = coffre
	carte.add_child(coffre)
	get_node("/root/Debug").noter("butin", "laissé derrière, l'attend dans un coffre : %s, en (%.1f, %.1f)" % [source, coffre.position.x, coffre.position.z])
	SigneButin.nommer(coffre, str(fiche["nom"]), coffre.butin["rarete"])  # de près, il dit de qui il vient
	create_tween().tween_callback(_dire.bind(source, str(fiche["dit"]))).set_delay(DIT_APRES_S)


func _dire(source: String, phrase: String) -> void:
	var messages := get_tree().current_scene.find_child("ButinJoueur", true, false)
	if messages != null and _poses.has(source) and not _poses[source].butin.is_empty():
		messages.message(phrase, Color(1.0, 0.85, 0.3))


func _retirer(source: String) -> void:
	_poses[source].queue_free()
	_poses.erase(source)
	get_node("/root/Debug").noter("butin", "coffre retiré : %s, pris ailleurs ou de nouveau sur un corps" % source)
