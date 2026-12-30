extends Node3D
## =============================================================================
## fantomes_de_la_carte.gd — Où attendent tes fantômes, et comment on les bat
## =============================================================================
## Système « ton_fantome » (data/systemes.json), créé par main.gd. À l'ouverture de la
## carte, chaque héros tombé (registre_fantomes.gd) reprend sa place, sur un sol où
## l'on marche et à l'écart du départ. Défié, il se bat (fantome_combat.gd) ; s'il
## lâche, il attend de nouveau, toute sa vie retrouvée. Vaincu, son arme reste plantée
## jusqu'à ce qu'on ait repris un de ses objets (fenetre_fantome.gd) : partir, fermer
## le jeu ou avoir le sac plein ne fait rien perdre.
##
## « /fantome » dans le terminal : ton héros du moment, en fantôme, à quelques pas.

const Registre := preload("res://scripts/registre_fantomes.gd")
const Figure := preload("res://scripts/figure_fantome.gd")
const Fenetre := preload("res://scripts/fenetre_fantome.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Butin := preload("res://scripts/butin.gd")
const ID := "fantome_heros"
const COULEUR := Color(0.75, 0.83, 0.88)

## Le combat est gagné : l'objet reste à choisir.
signal vaincu(fantome: Dictionary)
## Un objet de ce fantôme vient d'être repris.
signal apaise(fantome: Dictionary, cle: String)

var fenetre: CanvasLayer
var combattant: CharacterBody3D   ## celui qui se bat, ou null

var _reglages: Dictionary = Registre.reglages()
var _figures := {}     # id -> figure_fantome.gd
var _navigation: Node

@onready var _sauvegarde: Node = get_node("/root/Sauvegarde")


func _ready() -> void:
	name = "Fantomes"
	add_to_group("fantomes_de_la_carte")
	fenetre = Fenetre.new()
	fenetre.pris.connect(_rendre)
	add_child(fenetre)
	Commandes.ajouter("fantome", "un fantôme de ton héros du moment, à quelques pas, pour l'essayer", _commande)
	_navigation = Navigation.pour(self)
	# Les collisions, puis la carte des chemins, viennent après l'ouverture.
	var limite := Time.get_ticks_msec() + int(float(_reglages["place"]["attente_chemins_s"]) * 1000.0)
	while not _navigation.est_prete() and Time.get_ticks_msec() < limite:
		await get_tree().physics_frame
		if not is_inside_tree():
			return  # la carte s'est refermée pendant l'attente
	for fantome in Registre.lire(_sauvegarde.compte):
		if not _figures.has(fantome["id"]):  # déjà là : appelé pendant l'attente
			poser(fantome)


## Met [param fantome] à sa place, debout ou vaincu.
func poser(fantome: Dictionary, precis := false) -> Node3D:
	var figure := Figure.new(fantome)
	add_child(figure)
	figure.global_position = Registre.lieu(fantome) if precis else _place(Registre.lieu(fantome))
	figure.reset_physics_interpolation()
	figure.appele.connect(_sur_appel.bind(figure))
	_figures[fantome["id"]] = figure
	var tenus := [Registre.en_main(fantome, "arme"), Registre.en_main(fantome, "bouclier")].map(
		func(objet: Dictionary) -> String: return str(objet.get("modele", "rien")).get_file().get_basename())
	_noter("n° %d posé en %s, niveau %d, en main : %s%s" % [fantome["id"], figure.global_position.snappedf(0.1),
		fantome["niveau"], " et ".join(tenus), ", vaincu, un objet à reprendre" if fantome["vaincu"] else ""])
	if not fantome["annonce"]:
		fantome["annonce"] = true
		Registre.noter_champ(_sauvegarde.compte, fantome["id"], "annonce", true)
		_sauvegarde.demander_sauvegarde()
		_dire("Ton fantôme attend là où tu es tombé.")
	return figure


# Là où il est tombé, ramené à un sol qu'un chemin relie au départ : mort sur une île
# ou dans le vide, il attend au plus près.
func _place(tombe: Vector3) -> Vector3:
	var depart := _depart()
	var lieu := _accessible(tombe, depart)
	var regle: Dictionary = _reglages["place"]
	var ecart := Vector3(lieu.x - depart.x, 0.0, lieu.z - depart.z)
	if ecart.length() < float(regle["loin_du_depart_m"]):
		var sens := ecart.normalized() if ecart.length() > 0.5 else Vector3.FORWARD
		for essai in 8:
			var plus_loin := _accessible(depart + sens.rotated(Vector3.UP, essai * TAU / 8.0) * float(regle["loin_du_depart_m"]), depart)
			if Vector2(plus_loin.x - depart.x, plus_loin.z - depart.z).length() > float(regle["loin_du_depart_m"]) * 0.8:
				lieu = plus_loin
				break
	for essai in 8:
		if not _figures.values().any(func(f: Node3D) -> bool:
				return f.global_position.distance_to(lieu) < float(regle["entre_eux_m"]) * 0.75):
			break
		lieu = _accessible(lieu + Vector3.RIGHT.rotated(Vector3.UP, essai * 2.4) * float(regle["entre_eux_m"]), depart)
	return lieu


func _accessible(point: Vector3, depart: Vector3) -> Vector3:
	if not _navigation.est_prete():
		return point
	var sol: Vector3 = _navigation.point_praticable(point)
	var route: PackedVector3Array = _navigation.chemin(depart, sol)
	return route[-1] if not route.is_empty() else sol


func _depart() -> Vector3:
	var point := get_parent().get_node_or_null("SpawnPoint") as Node3D
	return point.global_position if point != null else Vector3.ZERO


# --- Le défi ------------------------------------------------------------------

func _sur_appel(figure: Node3D) -> void:
	if figure.fantome["vaincu"]:
		fenetre.ouvrir(figure.fantome)
		return
	defier(figure.fantome["id"])


## Le combat commence. Faux si un autre fantôme se bat déjà.
func defier(id: int) -> bool:
	if is_instance_valid(combattant):
		_dire("Finis d'abord ce combat.")
		_noter("n° %d : défi refusé, un autre se bat" % id)
		return false
	var abri: Node = get_tree().get_first_node_in_group("retour_sur")
	if abri != null:
		abri.lever("fantôme défié")  # sinon il croit le héros tombé, et renonce
	var figure: Node3D = _figures[id]
	combattant = Apparition.creer(ID)
	combattant.fantome = figure.fantome
	combattant.set_meta("origine", "fantôme n° %d défié" % id)
	combattant.position = figure.global_position
	_figures.erase(id)
	figure.queue_free()
	add_child(combattant)
	combattant.lache.connect(_sur_lache, CONNECT_DEFERRED)
	combattant.mort.connect(_sur_mort)
	_noter("n° %d défié : niveau %d, vie %d, sorts %s" % [id, combattant.fantome["niveau"], combattant.pv_max,
		", ".join(combattant.sorts.map(func(s: Dictionary) -> String: return s["id"]))])
	return true


# Il reprend sa place, avec toute sa vie. Mort, le héros laisse la carte se recharger.
func _sur_lache(pourquoi: String) -> void:
	if not is_instance_valid(combattant):
		return
	var fantome: Dictionary = combattant.fantome
	_noter("n° %d attend de nouveau : %s" % [fantome["id"], pourquoi])
	combattant.queue_free()
	combattant = null
	poser(fantome)


func _sur_mort() -> void:
	var tombe := combattant
	combattant = null
	var fantome: Dictionary = tombe.fantome
	fantome["vaincu"] = true
	fantome["lieu"] = [tombe.global_position.x, tombe.global_position.y, tombe.global_position.z]
	Registre.noter_champ(_sauvegarde.compte, fantome["id"], "vaincu", true)
	Registre.noter_champ(_sauvegarde.compte, fantome["id"], "lieu", fantome["lieu"])
	_sauvegarde.demander_sauvegarde()
	_noter("n° %d vaincu, niveau %d" % [fantome["id"], fantome["niveau"]])
	_dire("Ton fantôme est en paix. Reprends un de ses objets.")
	vaincu.emit(fantome)
	var duree := float(_reglages["allure"]["disparition_s"])
	get_tree().create_timer(duree * 0.6, false).timeout.connect(func() -> void:
		if is_inside_tree():
			poser(fantome, true))
	get_tree().create_timer(duree + 0.5, false).timeout.connect(tombe.queue_free)


# --- La récompense ------------------------------------------------------------

## Donne [param cle] au héros, et le fantôme s'en va. Sac plein : il attend.
func _rendre(fantome: Dictionary, cle: String) -> void:
	if not cle in Registre.objets(fantome):
		return
	if not get_node("/root/Joueur").inventaire.ramasser(cle):
		fenetre.dire("Ton sac est plein : fais de la place, il t'attend.")
		_noter("n° %d : sac plein, %s reste là" % [fantome["id"], cle])
		return
	Registre.retirer(_sauvegarde.compte, fantome["id"])
	get_node("/root/Debug").noter_objet("reçu", cle, 1, "repris à ton fantôme")
	JournalObjets.noter({cle: 1}, "repris à ton fantôme")
	_noter("n° %d : objet repris, %s" % [fantome["id"], cle])
	_dire("Repris : %s" % Butin.nom(cle))
	_sauvegarde.demander_sauvegarde()
	fenetre.fermer()
	var figure: Node3D = _figures.get(fantome["id"])
	_figures.erase(fantome["id"])
	if figure != null:
		figure.occuper(true)
		figure.corps.dissoudre()
		figure.create_tween().tween_callback(figure.queue_free).set_delay(_reglages["allure"]["disparition_s"])
	apaise.emit(fantome, cle)


# --- Essayer sans mourir ------------------------------------------------------

## Le bouton du panneau F1. La réponse s'affiche à l'écran.
func essayer() -> void:
	_dire(_commande(PackedStringArray()))


func _commande(_arguments: PackedStringArray) -> String:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null:
		return "Personne sur la carte."
	var lieu: Vector3 = joueur.global_position + joueur.devant() * 7.0
	var fantome := Registre.retenir(_sauvegarde.compte, get_node("/root/Joueur"), _accessible(lieu, joueur.global_position))
	if fantome.is_empty():
		return "Équipe d'abord un objet : un héros sans rien ne laisse pas de fantôme."
	fantome["annonce"] = true
	var restants := Registre.lire(_sauvegarde.compte).map(func(f: Dictionary) -> int: return f["id"])
	for id in _figures.keys():
		if not id in restants:
			_figures[id].queue_free()
			_figures.erase(id)
	if not fantome["id"] in restants:
		return "Trop faible : trois fantômes plus forts attendent déjà."
	Registre.noter_champ(_sauvegarde.compte, fantome["id"], "annonce", true)
	poser(fantome, true)
	_sauvegarde.demander_sauvegarde()
	return "Ton fantôme, niveau %d, t'attend devant toi." % fantome["niveau"]


func _dire(texte: String) -> void:
	var butin := get_parent().get_node_or_null("ButinJoueur")
	if butin != null:
		butin.message(texte, COULEUR)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("fantome", message)
