# Nintendo Switch et Switch 2

## Ce qui est prêt

- Deux profils : `profils/switch.gd` (30 images par seconde visées) et `profils/switch2.gd` (60).
- Les boutons Nintendo : A, à droite, valide ; B, en bas, annule ; L, R, ZL, ZR, + et − sont dessinés à l'écran.
- Des textes agrandis pour l'écran portable, le clavier à l'écran, la sauvegarde avant la mise en veille.

## Ce qu'il manque

L'accord de Nintendo, une console de développement et une version de Godot pour Switch.

## Les étapes

1. Inscris-toi sur https://developer.nintendo.com/register. C'est gratuit et ouvert aux particuliers, sans expérience demandée. Il faut être majeur.
2. Demande ensuite l'accès à la Switch : c'est une deuxième demande, que Nintendo accepte ou refuse. Le délai n'est pas public.
3. Le prix de la console de développement s'affiche dans le portail, une fois inscrit. Il n'est pas public.
4. Procure-toi la version de Godot, puis branche le pont : [consoles.md](consoles.md). La balise d'export est `profil_switch` ou `profil_switch2`.

## À vérifier en premier sur la vraie console

La Switch est la moins puissante de toutes : il faudra sans doute alléger encore les images et la mémoire. Les 30 images par seconde sont un objectif, pas une mesure.
