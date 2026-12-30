class_name StatsVitales
extends Node
## =========================================================================
## stats_vitales.gd — Source de vérité des points de vie ET de la mana
## =========================================================================
## Composant autonome : un simple Node qui porte l'état (PV, mana) et des
## méthodes pour le faire varier. Il ne sait rien du HUD ni de l'affichage :
## il se contente de prévenir par signal à chaque changement.
##
## Aujourd'hui, le joueur n'a pas encore ce composant : le HUD (hud.tscn)
## en porte un exemplaire par défaut ("StatsVitalesParDefaut") juste pour
## avoir quelque chose à afficher. Le jour où un vrai personnage a besoin de
## PV/mana, il suffit de poser une instance de ce script sur lui (comme
## n'importe quel autre Node) puis d'appeler, une seule fois :
##
##     hud.definir_stats_vitales(mon_personnage.stats_vitales)
##
## ... et le HUD bascule dessus sans qu'on touche à hud.gd ni à hud.tscn.
##
## Deux signaux distincts (un pour les PV, un pour la mana) : une barre peut
## changer sans l'autre, pas besoin de réémettre les deux à chaque fois.

signal pv_change(pv_courants: int, pv_max: int)
signal mana_change(mana_courante: int, mana_max: int)
## Un coup vient de retirer [param pris] points de vie (jamais 0, jamais un soin).
signal blesse(pris: int)

@export var pv_max: int = 100
@export var mana_max: int = 50

var pv_courants: int
var mana_courante: int
var invincible := false  # panneau d'essai : les dégâts ne font rien

func _ready() -> void:
	# On aligne les valeurs courantes sur les maximums (définis par défaut
	# ou éventuellement modifiés dans l'Inspecteur avant le lancement), puis
	# on émet une première fois pour que tout abonné tardif soit à jour.
	pv_courants = pv_max
	mana_courante = mana_max
	pv_change.emit(pv_courants, pv_max)
	mana_change.emit(mana_courante, mana_max)

## Borne chaque perte de vie, si elle est posée : func(perte: int) -> int (combat_joueur.gd).
var limite := Callable()

## Inflige des dégâts (PV courants bornés entre 0 et pv_max). [param sans_appel] : une mort
## voulue (le vide, la fin du temps), que « limite » ne retient pas.
func blesser(degats: int, sans_appel := false) -> void:
	if limite.is_valid() and not sans_appel:
		degats = limite.call(degats)
	if degats <= 0 or invincible:
		return
	var avant := pv_courants
	pv_courants = clampi(pv_courants - degats, 0, pv_max)
	pv_change.emit(pv_courants, pv_max)
	if pv_courants < avant:
		blesse.emit(avant - pv_courants)

## Soigne (PV courants bornés entre 0 et pv_max).
func soigner(montant: int) -> void:
	if montant <= 0:
		return
	pv_courants = clampi(pv_courants + montant, 0, pv_max)
	pv_change.emit(pv_courants, pv_max)

## Tente de dépenser de la mana. Renvoie false (et ne change rien) si la
## réserve actuelle est insuffisante.
func consommer_mana(cout: int) -> bool:
	if cout <= 0:
		return true
	if cout > mana_courante:
		return false
	mana_courante = clampi(mana_courante - cout, 0, mana_max)
	mana_change.emit(mana_courante, mana_max)
	return true

## Restaure de la mana (bornée entre 0 et mana_max).
func restaurer_mana(montant: int) -> void:
	if montant <= 0:
		return
	mana_courante = clampi(mana_courante + montant, 0, mana_max)
	mana_change.emit(mana_courante, mana_max)

func est_mort() -> bool:
	return pv_courants <= 0
