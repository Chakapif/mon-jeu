# Fabriquer les voix des esprits (boss final)

Les cinq esprits parlent à voix haute. Leurs phrases : [2026-12-27-phrases-esprits.md](2026-12-27-phrases-esprits.md).
**30/12 : des voix de synthèse sont acceptées en provisoire** (Supertonic 3, Pocket TTS), signalées comme telles, en attendant les vraies. Avant : elles étaient écartées, et les sons du boss final se feraient à la fin. D'ici là, leur emplacement est prévu et reste vide : sans fichier, un esprit ne dit rien, et le combat marche quand même.
Ce document garde la comparaison des outils et leurs licences.

## Ce qu'on cherchait
Une voix française de synthèse, meilleure que Piper (déjà refusé), gratuite, sans compte, qui tourne sur un PC sans carte graphique et sans rien envoyer sur internet. Sa licence doit permettre un jeu public. Aucun clonage de la voix d'une vraie personne.

## La comparaison

| Outil | Licence du modèle | Voix françaises | Mémoire mesurée | Verdict |
|---|---|---|---|---|
| [Supertonic 3](https://huggingface.co/Supertone/supertonic-3) | OpenRAIL-M (programme MIT) | 10 voix, 5 de femme et 5 d'homme | 0,5 Go | essayé, puis écarté : les phrases sont bien comprises, mais on ne garde pas de voix de synthèse |
| [Pocket TTS](https://huggingface.co/kyutai/pocket-tts-without-voice-cloning) (Kyutai) | CC BY 4.0 (programme MIT) | 1 seule vraiment française, « estelle » ([CC0](https://huggingface.co/kyutai/tts-voices)) ; les autres gardent un accent anglais | 1 à 1,2 Go | essayé pour la foudre, puis écarté |
| Pocket TTS, grand modèle | la même | la même | plus de 2 Go | écarté, trop lourd ici |
| [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) | Apache 2.0 | 1 seule, faible sur les phrases courtes d'après ses auteurs | pas essayé | écarté sur sa fiche |
| [Qwen3-TTS VoiceDesign](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign) | Apache 2.0 | on décrit la voix voulue avec des mots | pas essayé | écarté : il faut compiler un programme, et environ 1,5 Go |

« Bien comprises » : une transcription automatique (Whisper) retrouve la phrase, effets compris. Cela ne dit rien de la beauté de la voix.

## Ce que les licences demandent
- **Supertonic 3** : l'éditeur ne réclame aucun droit sur les sons (article 6). Il interdit certains usages (tromper, nuire, imiter quelqu'un) et demande de dire que la voix est synthétique (annexe A, point e). Ce serait donc permis dans le jeu, mais moins libre que du CC0.
- **Pocket TTS** : citer Kyutai (CC BY 4.0). Mêmes usages interdits.
- Les modèles ne seraient pas livrés avec le jeu, seulement les sons.

Si l'un de ces outils resservait un jour, à ajouter dans `assets/CREDITS.md` :
> Voix des esprits : voix de synthèse, créées avec Supertonic 3 (Supertone Inc.) et Pocket TTS (Kyutai, CC BY 4.0), puis transformées.

## Les essais, un par caractère

| Esprit | Voix de départ | Transformation |
|---|---|---|
| Vent | Supertonic F1 | plus aiguë, un souffle dessus, un peu de vent, la voix tourne d'une oreille à l'autre |
| Eau | Supertonic F2 ou M1 | plus grave et plus lente, aigus étouffés, ondulation, bulles |
| Feu | Supertonic M4 ou M3 | plus grave, légèrement éraillée, crépitements surtout entre les mots |
| Terre | Supertonic M5 | très grave (67 Hz), très lente, un silence entre les mots, écho de caverne |
| Foudre | Pocket « estelle » ou Supertonic F1 | très aiguë, rapide, de courts trous entre les syllabes, étincelles |

Les bruits sont calculés et restent nettement sous la voix (14 dB ou plus), sauf une courte étincelle au début de la foudre. Tous les fichiers ont le même volume (−16 LUFS) et ne saturent pas.
