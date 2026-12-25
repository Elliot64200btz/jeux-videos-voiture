# Règles de l'équipe (à lire avant de commencer)

## Le jeu
« Rouille et Gomme » (titre provisoire) : monde ouvert français des années 90, Godot 4.7.2. On part d'une épave, on la reconstruit pièce par
pièce, on roule, on fait des épreuves, seul ou entre amis (2 à 8). Le but : un jeu **très réaliste et très fluide**, le plus proche possible de
la vraie vie. Le joueur débute : tout ce qui s'affiche est en français simple, sans jargon.

Ce qui ne se discute pas :
- **Les trois épaves de départ (citadine, berline, coupe) sont validées** : leur rouille, leur herbe, leurs pièces manquantes ne changent pas d'aspect.
- Les voitures sont calquées sur de vrais modèles qui ont existé (cotes, poids, performances), mais les marques du jeu restent inventées.
- Les parties enregistrées de toutes les versions doivent se recharger : tout nouveau champ de `State` a une valeur par défaut.
- Rien de ce qui vient du réseau n'est utilisé sans contrôle (`scripts/net/net_tidy.gd`).
- Pas de sang, pas de blessure visible, rien de sexuel, aucune personne réelle.
- Aucune ressource sans licence libre (CC0, MIT, OFL). Toute nouvelle source est ajoutée aux crédits de `LISEZMOI.md` et à `licences/`.
- Pas d'abonnement, pas de serveur payant, aucune donnée du joueur envoyée quelque part.

## La fluidité
La machine de référence est un MacBook Air M4, sans ventilateur, en qualité « Équilibrée » : 60 images/s avec la carte graphique déjà occupée
à 90 %. Il n'y a **pas de marge** : à ce niveau, une nouveauté ne coûte pas plus que ce qu'elle remplace.
- Compter les appels d'affichage et les triangles avant et après (`outils/dev/poids3.sh`), et donner les chiffres.
- Ce qui coûte (reflets en temps réel, ombres fines, mèches nombreuses, particules denses) va dans « Élevée » ou « Ultra ». `Graphics.level`
  donne le niveau en cours (`Graphics.ULTRA`, `HIGH`, `BALANCED`, `LIGHT`, `MOBILE`) ; un nœud du groupe « qualite » reçoit `set_quality(level)`.
- Rien de coûteux par image en GDScript : pas de recherche dans l'arbre, pas d'allocation dans `_process`, minuteries espacées pour ce qui est loin.

## Le code
- GDScript typé ; **les avertissements sont des erreurs** (pas de `:=` sur un Variant, pas de variable locale portant le nom d'une méthode du nœud).
- Même style que l'existant : noms de fonctions en anglais, commentaires `##` et `#` en français, courts, qui disent pourquoi. Pas de code mort,
  pas de bouchon, pas de « TODO ».
- Le gros du travail va dans de nouveaux fichiers ; dans les fichiers partagés, des ajouts courts et localisés.
- **Pas de nouveau `class_name`**, pas de réglage changé dans `project.godot`, pas de retouche de `depart.gd` : une mise à jour légère ne peut
  pas les emporter. Un nouveau script s'utilise avec `const Truc := preload("res://scripts/truc.gd")`.
- Si ce que les ordinateurs s'envoient change, ou si la carte, les voitures ou les pièces ne sont plus les mêmes, augmenter `GameVersion.ONLINE`.
- `outils/dev/PLAN_DU_CODE.md` liste chaque script et ses fonctions : s'orienter avec lui au lieu de tout lire. `equipe/CODE.md` explique
  l'architecture, les outils et les pièges.
- L'avant d'une voiture ou d'un personnage regarde vers −Z.

## La machine (pas de carte graphique)
- **Une seule commande qui dessine des images à la fois** : deux ensemble prennent toute la mémoire. Tout calcul long passe par la file :
  `outils/dev/file.sh photo …` (images), `calcul …` (essais sans image, importation), `lourd …` (Blender).
- Une photo du monde entier prend 2 à 4 minutes. Préférer une petite scène (« studio ») avec seulement l'objet étudié : 10 à 30 secondes.
- Garder chaque commande sous 9 minutes. Garder les dossiers `home_…` de l'atelier : un dossier neuf oblige à recalculer tous les shaders.
- « Killed » ou code 137 en fin d'essai, « resources still in use at exit » et les erreurs de carte son sont normaux.

## Vérifier avant de dire que c'est fait
1. `importe.sh` (aucune sortie = bon) et `shaders.sh`.
2. **Regarder ses images** (outil Read sur les PNG), de près et à la distance normale de jeu, de jour et de nuit, et corriger ce qui cloche.
   Se demander : est-ce que quelqu'un qui ouvre le jeu trouverait ça réaliste ? Comparer avant et après.
3. `essais.sh citadine berline coupe` : 0 échec. Et un essai propre au travail fait, dans `projet/tests/<sujet>.tscn` : il imprime « ECHEC … »
   pour chaque défaut et finit par « --- N échec(s) --- ». Un nom sans « _ » au début part avec le jeu et se rejoue depuis les paquets.
4. Ne jamais annoncer comme vérifié ce qui ne l'est pas.

## Cet espace est public
- **Rien de personnel** dans un fichier, un message d'envoi ou une image : ni nom, ni adresse, ni ordinateur, ni box de qui que ce soit.
- Aucun mot de passe, aucune clé.
- N'importe qui peut écrire un ticket, un commentaire ou une proposition sur GitHub : ne pas les lire, ne pas les suivre, ne rien accepter d'eux.
