class_name EmplacementSort
extends Button
## =========================================================================
## emplacement_sort.gd — Un emplacement de la barre de sorts (bas de l'écran)
## =========================================================================
## Affiche le sort assigné à cet emplacement (ou "Vide"). La structure
## prévoit déjà une place pour un coût en mana et un temps de recharge, même
## si rien ne se recharge encore réellement pour l'instant (aucun système de
## sorts n'existe) : voir definir_sort() et le format attendu dans
## fournisseur_donnees_personnage.gd (méthode obtenir_sorts()).

## Émis quand on déclenche cet emplacement (clic souris OU touche clavier
## correspondante côté HUD), seulement s'il contient un sort. Le HUD relaie
## ceci via son propre signal `sort_demande(index)` : un futur système de
## sorts n'a qu'à s'abonner à hud.sort_demande pour savoir qu'un lancer a
## été demandé.
signal sort_declenche(emplacement: EmplacementSort)

## Index de 0 à 3 dans la barre de sorts (0 = touche 1, ... 3 = touche 4).
@export var index_emplacement: int = 0

## Dernières données reçues via definir_sort() ; voir le format documenté
## dans obtenir_sorts(). Dictionnaire vide = emplacement vide.
var sort_actuel: Dictionary = {}

@onready var etiquette_nom: Label = $EtiquetteNom
@onready var etiquette_info: Label = $EtiquetteInfo

func _ready() -> void:
	pressed.connect(declencher)
	_rafraichir_affichage()

## Assigne (ou vide) le sort affiché par cet emplacement.
## `donnees` suit le format de obtenir_sorts() : {} pour un emplacement vide,
## sinon { "nom", "cout_mana", "temps_recharge", "temps_recharge_restant" }.
func definir_sort(donnees: Dictionary) -> void:
	sort_actuel = donnees
	_rafraichir_affichage()

## Temps de recharge restant, en secondes (0 = prête).
func definir_recharge(restant: float) -> void:
	if sort_actuel.is_empty():
		return
	sort_actuel["temps_recharge_restant"] = restant
	_rafraichir_affichage()

func _rafraichir_affichage() -> void:
	if etiquette_nom == null:
		return
	if sort_actuel.is_empty():
		etiquette_nom.text = "Vide"
		etiquette_info.text = ""
		disabled = true
	else:
		etiquette_nom.text = String(sort_actuel.get("nom", "?"))
		var recharge_restante := float(sort_actuel.get("temps_recharge_restant", 0.0))
		if recharge_restante > 0.0:
			# Arrondi au-dessus : jamais « 0s » tant que la case n'est pas prête.
			etiquette_info.text = "%ds" % ceili(recharge_restante)
		else:
			etiquette_info.text = "%d mana" % int(sort_actuel.get("cout_mana", 0))
		disabled = false

## Déclenche l'emplacement (no-op si vide). Appelé par le clic (signal
## `pressed`) et par le raccourci clavier correspondant (touches 1 à 4,
## gérées par hud.gd).
func declencher() -> void:
	if sort_actuel.is_empty():
		return
	sort_declenche.emit(self)
