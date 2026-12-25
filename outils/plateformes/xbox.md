# Xbox One et Xbox Series

## Ce qui est prêt

- Deux profils : `profils/xbox_one.gd` (niveau « Légère », 30 images par seconde visées) et `profils/xbox_series.gd` (niveau « Ultra » sur Series X, « Équilibrée » sur Series S, 60).
- Les boutons A, B, X, Y, LB, RB, LT, RT, Menu et Affichage dessinés à l'écran.
- Des marges pour la télé, le clavier à l'écran, la sauvegarde avant la mise en veille.

## Ce qu'il manque

L'accord de Microsoft, une console de développement et une version de Godot pour Xbox.

## Les étapes

1. Inscris-toi au programme ID@Xbox : https://developer.microsoft.com/en-US/games/publish/id. Microsoft ne prend pas de frais pour le dossier, la vérification ou la publication ; il annonce une petite somme unique pour ouvrir le compte de publication.
2. Prépare un numéro d'entreprise, un site ou une page du jeu, et une vidéo publique : Microsoft les demande. En France, demande-lui si un numéro SIRET de micro-entreprise suffit.
3. Envoie une présentation du jeu. Si elle est acceptée, signe les deux contrats : tu entres dans le programme et tu peux obtenir des consoles de développement. Le délai n'est pas public.
4. Procure-toi la version de Godot, puis branche le pont : [consoles.md](consoles.md). La balise d'export est `profil_xbox_series` ou `profil_xbox_one`, avec `profil_xbox_series_s` en plus pour la Series S.

## À vérifier en premier sur la vraie console

La vitesse sur Xbox One, la mémoire sur Series S, et les succès : leurs textes sont dans `projet/scripts/platform/succes.gd`.
