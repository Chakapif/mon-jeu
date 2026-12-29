extends "res://scripts/metier_adresse.gd"
## =============================================================================
## graveur.gd — Graver une rune sur un geste du héros
## =============================================================================
## Créé par metiers.gd. Un geste (dash, parade, saut) et un élément (givre, foudre,
## terre) : la rune s'allume, puis se refait de mémoire (geste_trace.gd). Sans faute,
## elle est pure. Trop de fautes : elle ne tient pas, une part des matières est perdue.
## Ce que fait la rune est dans runes.gd ; la fenêtre, fenetre_graveur.gd.
## Réglages : data/metiers.json, « graveur ».

const GesteTrace := preload("res://scripts/geste_trace.gd")
const PanneauTrace := preload("res://scripts/panneau_trace.gd")
const Runes := preload("res://scripts/runes.gd")

var _mouvement := ""  # le geste du héros qui recevra la rune
var _element := ""
var _pierre := Vector3.ZERO
var _tenu := false    # le clic droit : la main touche la pierre


func _init() -> void:
	name = "Graveur"
	metier = "graveur"


## Combien de runes il porte à la fois.
func places() -> int:
	return int(Metiers.fiche_du_rang(self, metier)["runes"])


## Celle qu'une nouvelle rune effacerait, "" s'il reste de la place.
func effacerait(mouvement: String) -> String:
	var toutes := Runes.lire(self)
	return "" if toutes.has(mouvement) or toutes.size() < places() else toutes.keys()[0]


## Pourquoi cette rune ne se grave pas maintenant ; "" : tout est prêt.
func refus(mouvement: String, element: String) -> String:
	if not reglages["gestes"].has(mouvement) or not reglages["elements"].has(element):
		return "Choisis un geste et un élément."
	var deja: Dictionary = Runes.lire(self).get(mouvement, {})
	if deja.get("element", "") == element and deja.get("pure", false):
		return "Cette rune est déjà pure : rien à y gagner."
	var manque := PackedStringArray()
	var matieres: Dictionary = reglages["elements"][element]["matieres"]
	for id: String in matieres:
		var reste: int = int(matieres[id]) - _donnees.inventaire.compter(id)
		if reste > 0:
			manque.append("%d %s" % [reste, str(Catalogue.obtenir_objet(id)["nom"]).to_lower()])
	return "" if manque.is_empty() else "Il manque : %s." % ", ".join(manque)


## Renvoie false (avec un message) si ce n'est pas possible.
func graver(mouvement: String, element: String, pierre: Vector3) -> bool:
	if au_travail() or not _donnees.personnage.est_vivant():
		return false
	var raison := refus(mouvement, element)
	if raison != "":
		_messages.message(raison, RATE)
		return false
	_mouvement = mouvement
	_element = element
	_pierre = pierre
	var trace := GesteTrace.new(reglages["trace"], Runes.rune_de(element, mouvement))
	trace.point_passe.connect(func(juste: bool) -> void:
		_son("clic" if juste else "encaisse", _pierre))
	_se_mettre_au_travail(trace, PanneauTrace.new(trace, Color(str(reglages["elements"][element]["couleur"]))), pierre, reglages["ciseau"])
	_animer()
	return true


func _clic_droit(enfonce: bool) -> void:
	_tenu = enfonce
	if enfonce:
		_souris_bouge()
	else:
		geste.lever()


func _souris_bouge() -> void:
	if _tenu:
		geste.glisser(_panneau.dans_la_rune(_souris))


func _physics_process(delta: float) -> void:
	if not au_travail():
		return
	var pourquoi := _derange()
	if pourquoi != "":
		get_node("/root/Debug").noter("metier", "gravure arrêtée : %s de %s, %s" % [_mouvement, _element, pourquoi])
		interrompre()
		return
	_faire_un_pas(delta)
	geste.avancer(delta)
	if geste.fini():
		_finir(geste.notes[-1])


## La pierre s'éteint. Rien n'est perdu tant qu'on n'a pas touché la rune ; après, c'est raté.
func interrompre() -> void:
	if not au_travail():
		return
	if geste.passes == 0 and geste.fautes == 0:
		_ranger()
	else:
		_finir("ratee")


func _ranger() -> void:
	super()
	_tenu = false


func _finir(note: String) -> void:
	var fautes: int = geste.fautes
	_ranger()
	var fiche: Dictionary = reglages["elements"][_element]
	var debug := get_node("/root/Debug")
	for id: String in fiche["matieres"]:
		var prix := int(fiche["matieres"][id])
		if note == "ratee":
			prix = floori(prix * float(reglages["part_perdue_si_rate"]))
		prix = mini(prix, _donnees.inventaire.compter(id))
		if prix > 0:
			_donnees.inventaire.retirer(id, prix)
			debug.noter_objet("gravé avec", id, prix)
	if note == "ratee":
		debug.noter("metier", "gravure ratée : %s de %s, %d faute(s)" % [_mouvement, _element, fautes])
		_messages.message("La rune ne tient pas : la moitié des matières est perdue", RATE)
		get_node("/root/Sauvegarde").demander_sauvegarde()
		return
	Runes.graver(self, _mouvement, _element, note == "parfaite", places())
	debug.noter("metier", "gravé : %s de %s%s, %d faute(s)" % [_mouvement, _element, ", pure" if note == "parfaite" else "", fautes])
	_messages.message("%s : rune de %s%s" % [reglages["gestes"][_mouvement]["nom"], fiche["nom"].to_lower(),
		", pure" if note == "parfaite" else ""], Color(str(fiche["couleur"])))
	_son("nouveau_sort", _pierre)
	_annoncer_le_rang(Metiers.gagner(self, metier, int(reglages["points_par_note"][note])))
