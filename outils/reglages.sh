# Lu par les outils en bash : les réglages du poste, sinon leurs valeurs habituelles (reglages.exemple).
_reglages="${MON_JEU_REGLAGES:-$HOME/.config/mon-jeu/outils.conf}"
# shellcheck source=/dev/null
[ ! -f "$_reglages" ] || . "$_reglages"
: "${MON_JEU_CACHE:=$HOME/.cache/mon-jeu-tests}" "${MON_JEU_DONNEES:=$HOME/.local/share/mon-jeu-tools}"
export MON_JEU_CACHE MON_JEU_DONNEES
