# Fabriquer les voix des esprits (boss final)

Les cinq esprits parlent à voix haute. Leurs phrases : [2026-12-27-phrases-esprits.md](2026-12-27-phrases-esprits.md). Discussion : issue #297.
**Choix provisoire.** Cinq essais sont prêts, hors du dépôt. Aucun son n'est ajouté tant qu'ils n'ont pas été écoutés.

## Ce qu'on cherchait
Une voix française de synthèse, meilleure que Piper (déjà refusé), gratuite, sans compte, qui tourne sur un PC sans carte graphique et sans rien envoyer sur internet. Sa licence doit permettre un jeu public. Aucun clonage de la voix d'une vraie personne.

## La comparaison

| Outil | Licence du modèle | Voix françaises | Mémoire mesurée | Verdict |
|---|---|---|---|---|
| [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) | OpenRAIL-M (programme MIT) | 10 voix, 5 de femme et 5 d'homme | 0,5 Go | **retenu** : les phrases sont bien comprises, et chaque esprit a sa voix |
| [Pocket TTS](https://huggingface.co/kyutai/pocket-tts-without-voice-cloning) (Kyutai) | CC BY 4.0 (programme MIT) | 1 seule vraiment française, « estelle » ([CC0](https://huggingface.co/kyutai/tts-voices)) ; les autres gardent un accent anglais | 1 à 1,2 Go | **en complément**, pour la foudre |
| Pocket TTS, grand modèle | la même | la même | plus de 2 Go | écarté, trop lourd ici |
| [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) | Apache 2.0 | 1 seule, faible sur les phrases courtes d'après ses auteurs | pas essayé | écarté sur sa fiche |
| [Qwen3-TTS VoiceDesign](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign) | Apache 2.0 | on décrit la voix voulue avec des mots | pas essayé | à garder en tête : il faut compiler un programme, et environ 1,5 Go |

« Bien comprises » : une transcription automatique (Whisper) retrouve la phrase, effets compris. Cela ne dit rien de la beauté de la voix.

## Ce que les licences demandent
- **Supertonic 3** : l'éditeur ne réclame aucun droit sur les sons (article 6). Il interdit certains usages (tromper, nuire, imiter quelqu'un) et demande de dire que la voix est synthétique (annexe A, point e). C'est donc permis dans le jeu, mais moins libre que du CC0.
- **Pocket TTS** : citer Kyutai (CC BY 4.0). Mêmes usages interdits.
- Les modèles ne sont pas livrés avec le jeu, seulement les sons.

À ajouter dans `assets/CREDITS.md` avec les premiers sons :
> Voix des esprits : voix de synthèse, créées avec Supertonic 3 (Supertone Inc.) et Pocket TTS (Kyutai, CC BY 4.0), puis transformées.

## Les cinq caractères

| Esprit | Voix de départ | Transformation |
|---|---|---|
| Vent | Supertonic F1 | plus aiguë, un souffle dessus, un peu de vent, la voix tourne d'une oreille à l'autre |
| Eau | Supertonic F2 ou M1 | plus grave et plus lente, aigus étouffés, ondulation, bulles |
| Feu | Supertonic M4 ou M3 | plus grave, légèrement éraillée, crépitements surtout entre les mots |
| Terre | Supertonic M5 | très grave (67 Hz), très lente, un silence entre les mots, écho de caverne |
| Foudre | Pocket « estelle » ou Supertonic F1 | très aiguë, rapide, de courts trous entre les syllabes, étincelles |

Les bruits sont calculés et restent nettement sous la voix (14 dB ou plus), sauf une courte étincelle au début de la foudre. Tous les fichiers ont le même volume (−16 LUFS) et ne saturent pas.

## À trancher
1. Quelle voix pour chaque esprit ? L'eau est-elle une vieille femme ou un vieil homme ?
2. Accepte-t-on la licence de Supertonic, ou veut-on seulement du plus libre (Pocket TTS, avec une seule voix française à transformer) ?
3. Ou bien des volontaires qui prêtent leur voix ?
