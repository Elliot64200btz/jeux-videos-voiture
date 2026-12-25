# Consoles : ce que les trois constructeurs ont en commun

Une page par constructeur : [Switch](switch.md), [PlayStation](playstation.md), [Xbox](xbox.md).

## Obtenir une version de Godot pour console

Deux chemins, et les deux demandent d'abord l'accord du constructeur.

- **La fondation Godot** : gratuit pour les développeurs acceptés. PS5 et Xbox Series d'abord, la Switch ensuite, sans date précise. L'accès se demande par courriel : l'adresse est dans [l'annonce](https://godotengine.org/article/godot-foundation-receives-donation-of-console-porting-technology-from-w4-games).
- **Une société de portage** : [la liste de Godot](https://godotengine.org/consoles/index.html) cite W4 Games, RAWRLAB Games, Lone Wolf Technology, Pineapple Works, mazette!, Tuanisapps, Seaven Studio, Sickhead Games, Alchemy Games et Piktiv. Godot précise que cette liste n'est pas une garantie de qualité. Leurs prix ne sont pas publics : demande un devis à plusieurs d'entre elles.

## Brancher la console sur le jeu

Les fonctions des constructeurs sont secrètes : elles n'apparaissent nulle part dans ce projet. Celui qui y a droit écrit un petit fichier privé, le « pont », et le range hors du dépôt public.

1. Dans l'export de la console, ajouter la balise du profil : `profil_switch`, `profil_switch2`, `profil_ps4`, `profil_ps5`, `profil_xbox_one` ou `profil_xbox_series` (plus `profil_xbox_series_s` pour la Series S).
2. Écrire le pont. On n'y met que les fonctions utiles ; pour les autres, le jeu garde sa version locale.
3. Donner son chemin dans `projet/project.godot`, à la ligne `console/pont`.

Exemple de pont :

    extends RefCounted

    func player_name() -> String:
    	return ""  # le nom du compte, demandé au module du constructeur

    func unlock(id: String) -> void:
    	pass  # donner le succès « id »

| Fonction | Quand le jeu l'appelle | Ce qu'elle doit faire |
|---|---|---|
| `player_name()` | Au démarrage | Rendre le nom du compte |
| `write(chemin, texte)`, `read(chemin)`, `exists(chemin)`, `erase(chemin)` | À chaque sauvegarde ou chargement | Seulement si la console interdit d'écrire dans `user://` |
| `commit(chemin)` | Juste après une sauvegarde | La faire valider par la console |
| `unlock(succès)`, `progress(succès, nombre, but)` | Quand un succès avance | Le transmettre à la console |
| `can_invite()`, `invite(code)` | Dans l'écran des amis | Ouvrir les invitations de la console |
| `presence(texte)` | Quand l'activité change | L'afficher sur le profil du joueur |
| `ask_text(titre, texte, longueur, suite)` | Pour taper un nom ou un code | Ouvrir le clavier de la console |
| `sleep()`, `wake()` | Mise en veille et reprise | Libérer puis reprendre ce qu'exige la console |

## Ce que le jeu sait déjà faire

- Tout se fait à la manette, sans clavier ni souris. Un essai automatique ouvre, parcourt et ferme les écrans avec les boutons de la PS5 et de la Switch.
- Les textes affichent les boutons de la manette tenue en main.
- La partie s'enregistre avant la mise en veille ; si l'enregistrement est coupé net, la sauvegarde précédente reste lisible.
- Il n'y a pas de bouton Quitter, et rien d'important ne touche les bords de la télé.

Chaque constructeur vérifie aussi le jeu avec sa propre liste d'exigences. Elle est confidentielle : on ne la découvre qu'après l'accord, et il faudra sans doute corriger des détails à ce moment-là.
