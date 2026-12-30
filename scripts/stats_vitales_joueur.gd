extends StatsVitales
## =========================================================================
## stats_vitales_joueur.gd — Composant StatsVitales du joueur
## =========================================================================
## Posé sur le nœud Player. Il ne stocke rien de son côté : les PV et la mana
## restent dans Joueur.personnage (ce que sauvegarde.gd enregistre). Ce nœud
## traduit seulement ce modèle en l'interface StatsVitales que le HUD écoute.
##
## On peut donc modifier les PV par l'un ou l'autre, la barre suit :
##     $StatsVitales.blesser(5)
##     Joueur.personnage.modifier_pv(-5)

## L'autoload est pris par son chemin : écrit "Joueur.", ce script ferait
## échouer le contrôle de syntaxe de outils/verifier.sh (--check-only ne
## connaît pas les autoloads).
@onready var _modele: Personnage = get_node("/root/Joueur").personnage

func _ready() -> void:
	_modele.pv_change.connect(_sur_pv_modele)
	_modele.mana_change.connect(_sur_mana_modele)
	_sur_pv_modele(_modele.obtenir_pv(), _modele.obtenir_pv_max())
	_sur_mana_modele(_modele.obtenir_mana(), _modele.obtenir_mana_max())

func blesser(degats: int, sans_appel := false) -> void:
	if limite.is_valid() and not sans_appel:
		degats = limite.call(degats)
	if degats <= 0 or invincible:
		return
	var avant := _modele.obtenir_pv()
	_modele.modifier_pv(-degats)
	if _modele.obtenir_pv() < avant:
		blesse.emit(avant - _modele.obtenir_pv())

func soigner(montant: int) -> void:
	if montant > 0:
		_modele.modifier_pv(montant)

func consommer_mana(cout: int) -> bool:
	if cout <= 0:
		return true
	if cout > _modele.obtenir_mana():
		return false
	_modele.modifier_mana(-cout)
	return true

func restaurer_mana(montant: int) -> void:
	if montant > 0:
		_modele.modifier_mana(montant)

func _sur_pv_modele(pv: int, maximum: int) -> void:
	pv_courants = pv
	pv_max = maximum
	pv_change.emit(pv, maximum)

func _sur_mana_modele(mana: int, maximum: int) -> void:
	mana_courante = mana
	mana_max = maximum
	mana_change.emit(mana, maximum)
