extends HBoxContainer
## Barre d'objets, au-dessus de la barre de sorts. Elle ne fait que montrer et
## demander : le contenu est dans joueur.gd, l'usage dans butin_joueur.gd (le
## même que le clic droit du sac). Système « barre_objets » (data/systemes.json).

const CaseBarre := preload("res://scripts/case_barre_objet.gd")

signal objet_utilise(cle: String)
## La composition de la barre a changé : à sauvegarder.
signal composition_changee

var _fournisseur: FournisseurDonneesPersonnage


func _init(cases: int) -> void:
	name = "BarreObjets"
	add_theme_constant_override("separation", 4)
	# Un clic entre deux cases ne va pas au monde.
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in cases:
		var case := CaseBarre.new(i)
		case.pressed.connect(utiliser.bind(i))
		case.pose.connect(_poser.bind(i))
		case.echange.connect(_echanger.bind(i))
		case.retire.connect(_retirer.bind(i))
		add_child(case)


## Lit la barre du [param fournisseur] ; un fournisseur sans barre la laisse vide.
func afficher(fournisseur: FournisseurDonneesPersonnage) -> void:
	_fournisseur = fournisseur
	var objets: Array = fournisseur.obtenir_barre_objets() \
		if fournisseur.has_method("obtenir_barre_objets") else []
	for i in get_child_count():
		get_child(i).definir(objets[i] if i < objets.size() else {})


func utiliser(index: int) -> void:
	var objet: Dictionary = get_child(index).objet
	if not objet.is_empty():
		get_node("/root/Debug").noter("barre", "utilisé : %s, case %d" % [objet["cle"], index + 1])
		objet_utilise.emit(String(objet["cle"]))


func _poser(cle: String, index: int) -> void:
	if _fournisseur.has_method("poser_dans_barre"):
		_fournisseur.poser_dans_barre(index, cle)
		get_node("/root/Debug").noter("barre", "posé : %s, case %d" % [cle, index + 1])
		composition_changee.emit()


func _echanger(depuis: int, index: int) -> void:
	if _fournisseur.has_method("echanger_cases_barre"):
		_fournisseur.echanger_cases_barre(depuis, index)
		composition_changee.emit()


func _retirer(index: int) -> void:
	if _fournisseur.has_method("poser_dans_barre"):
		_fournisseur.poser_dans_barre(index, "")
		composition_changee.emit()
