extends Node3D
## =============================================================================
## salle_du_coeur.gd — Devant le cœur : trois attaques, trois gestes
## =============================================================================
##   onde    la chair se lève en vague depuis le cœur et traverse la salle : la parer.
##   griffe  elle sort du mur et balaie la salle au ras du sol : la sauter.
##   jet     la chair se fend en bande vers un héros, puis se fixe ; le cœur y crache un torrent
##           d'acide : dasher sur le côté.
## Une attaque toutes les « toutes_les_s », dans un ordre qui change. L'onde attend que
## tous les boucliers soient prêts, le jet que tous les dashs le soient : jamais une
## attaque sans sa réponse. Elles ne font que du mal. Réglages : terre.json, « ventre »,
## « salle ». Le centre du nœud : au pied du cœur.

## Une attaque commence.
signal lancee(quoi: String)
## [param comment] : « touché », « parée », « sautée » ou « évité ».
signal jugee(joueur: Node3D, quoi: String, comment: String)

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Attaques := {
	"onde": preload("res://scripts/boss_final/terre/onde_du_coeur.gd"),
	"griffe": preload("res://scripts/boss_final/terre/griffe_du_mur.gd"),
	"jet": preload("res://scripts/boss_final/terre/jet_du_coeur.gd"),
}

const LUEUR_M := 4.5  # du cœur à sa lampe

## Celles qui sont dans la salle en ce moment.
var attaques: Array = []
var reglages: Dictionary
## Celui de phase_ventre.gd, et sa matière, à lui seul.
var coeur: MeshInstance3D
var rayon := 0.0

var _phase: Node3D
var _active := false
var _temps := 0.0
var _prochaine := 0.0
var _derniere := ""
var _quand := {}          # attaque -> quand elle est partie pour la dernière fois
var _repos: Color
var _lueur: OmniLight3D


func preparer(phase: Node3D, le_coeur: MeshInstance3D) -> void:
	_phase = phase
	coeur = le_coeur
	reglages = phase.reglages["salle"]
	rayon = float(phase.reglages["rayon"])
	_repos = Color("c22a2a")
	_lueur = OmniLight3D.new()
	_lueur.omni_range = rayon * 1.6
	_lueur.position = Vector3(0.0, 4.0, LUEUR_M)
	add_child(_lueur)
	arreter()


## Les héros sont entrés. Rien ne change si c'était déjà commencé.
func commencer() -> void:
	if _active:
		return
	_active = true
	_lueur.visible = true
	_temps = 0.0
	_prochaine = float(reglages["premiere_s"])
	_derniere = ""
	_quand.clear()


func arreter() -> void:
	_active = false
	for attaque in attaques:
		attaque.queue_free()
	attaques.clear()
	_lueur.visible = false
	battre(0.0, _repos)


func avancer(delta: float) -> void:
	if not _active:
		return
	_temps += delta
	_eclairer()
	if _temps >= _prochaine:
		_prochaine += float(reglages["toutes_les_s"])
		if not _phase.exposes().is_empty():
			lancer(_choisir())
	if attaques.is_empty():
		battre(0.06 * maxf(sin(_temps * 5.0), 0.0), _repos)
	for attaque in attaques.duplicate():
		if attaque.avancer(delta):
			attaques.erase(attaque)
			attaque.queue_free()


# Sa lueur reste entre lui et le héros le plus proche : derrière lui, on ne verrait qu'une ombre.
func _eclairer() -> void:
	var pres := Vector3.INF
	for joueur in _phase.joueurs():
		var ici := to_local(joueur.global_position)
		if ici.length() < pres.length():
			pres = ici
	if pres.is_finite() and Vector2(pres.x, pres.z).length() > 0.5:
		_lueur.position = Vector3(pres.x, 0.0, pres.z).normalized() * LUEUR_M + Vector3.UP * 4.0


func lancer(quoi: String) -> Node3D:
	var attaque: Node3D = Attaques[quoi].new()
	attaque.salle = self
	attaque.reglages = reglages[quoi]
	attaques.append(attaque)
	add_child(attaque)
	attaque.commencer()
	_derniere = quoi
	_quand[quoi] = _temps
	lancee.emit(quoi)
	return attaque


# La plus ancienne d'abord, avec un peu de hasard ; jamais deux fois la même de suite,
# sauf la griffe quand rien d'autre n'a sa réponse prête.
func _choisir() -> String:
	var possibles := Attaques.keys().filter(func(quoi: String) -> bool: return quoi != _derniere and possible(quoi))
	if possibles.is_empty():
		return "griffe"
	possibles.shuffle()
	if randf() < float(reglages["au_hasard"]):
		return possibles[0]
	possibles.sort_custom(func(a: String, b: String) -> bool: return _quand.get(a, -INF) < _quand.get(b, -INF))
	return possibles[0]


## Tous les héros auront-ils de quoi répondre, avec une marge ?
func possible(quoi: String) -> bool:
	if quoi == "griffe":
		return true
	var geste := "blocage" if quoi == "onde" else "dash"
	var fiche := Catalogue.obtenir_capacite(geste)
	var recharge := float(fiche.get("delai_recharge", 0.0)) + float(fiche.get("duree_blocage", fiche.get("duree", 0.0)))
	var marge := float(reglages["marge_s"])
	if _temps - _quand.get(quoi, -INF) < maxf(float(reglages[quoi]["entre_s"]), recharge + marge) - 0.01:
		return false
	for joueur in _phase.joueurs():
		var combat: Node = joueur.get_node("CombatJoueur")
		# Un bouclier encore levé se recharge une fois baissé.
		var reste: float = recharge if quoi == "onde" and combat.bouclier_leve() else combat.recharge_restante(geste)
		if reste > float(reglages[quoi]["annonce_s"]) - marge / 2.0:
			return false
	return true


# --- Ce que les attaques demandent -------------------------------------------------------

func exposes() -> Array:
	return _phase.exposes().filter(func(j: Node3D) -> bool: return _phase.pente.dans_la_salle(j.global_position))


func gestes() -> Node:
	return _phase.gestes()


## [param pare] : ce qui l'a sauvé, ou "" s'il est touché.
func juger(joueur: Node3D, quoi: String, sauve: String) -> void:
	var comment := sauve
	if sauve == "":
		if not _phase.plateforme.blesser(joueur, float(reglages[quoi]["part"]), str(reglages[quoi]["nom"])):
			return
		comment = "touché"
	else:
		_phase.plateforme.noter("%s : %s" % [reglages[quoi]["nom"], sauve])
		if sauve == "parée":
			_phase.plateforme.punitions.payer_une_part(joueur, float(reglages[quoi]["part"]), str(reglages[quoi]["nom"]))
	jugee.emit(joueur, quoi, comment)


func son(nom: String, point: Vector3) -> void:
	_phase.plateforme.son(nom, point)


## Le cœur enfle de [param part] et prend cette couleur ; toute la salle avec lui.
func battre(part: float, teinte: Color, force := 1.0) -> void:
	coeur.scale = Vector3.ONE * (1.0 + part)
	var matiere: StandardMaterial3D = coeur.material_override
	matiere.albedo_color = _repos.lerp(teinte, 0.35).lerp(Color.WHITE, 0.4)  # la chair reste de la chair
	matiere.emission = teinte
	# Au repos, ses artères rougeoient à peine ; elles ne s'allument que pour prévenir.
	matiere.emission_energy_multiplier = lerpf(1.2, 3.0, clampf((force - 1.0) / 2.5, 0.0, 1.0))
	_lueur.light_color = teinte.lerp(Color.WHITE, 0.25)
	_lueur.light_energy = lerpf(3.0, 3.0 * force, 0.3)  # trop forte, elle blanchit tout


func couleur_de_repos() -> Color:
	return _repos
