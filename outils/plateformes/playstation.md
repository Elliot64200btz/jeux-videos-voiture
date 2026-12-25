# PlayStation 4 et PlayStation 5

## Ce qui est prêt

- Deux profils : `profils/ps4.gd` (niveau « Légère », 30 images par seconde visées) et `profils/ps5.gd` (niveau « Ultra », 60).
- Les boutons croix, rond, carré, triangle, L1, L2, R1, R2 et OPTIONS dessinés à l'écran.
- Des marges pour la télé, le clavier à l'écran, la sauvegarde avant la mise en veille.

## Ce qu'il manque

L'accord de Sony, une console de développement et une version de Godot pour PlayStation.

## Les étapes

1. Inscris-toi sur https://partners.playstation.net. Sony demande de présenter ton studio et un court projet de jeu.
2. Si Sony accepte, signe son contrat (le « GDPA »). Il ouvre l'accès aux outils et à la documentation. Le délai n'est pas public.
3. Demande le prêt de matériel : Sony annonce prêter gratuitement une console de développement PS5 aux nouveaux partenaires, selon ses conditions. L'annonce ne parle pas de la PS4.
4. Procure-toi la version de Godot, puis branche le pont : [consoles.md](consoles.md). La balise d'export est `profil_ps5` ou `profil_ps4`.

## À vérifier en premier sur la vraie console

La vitesse sur PS4, la vibration de la manette, et les trophées : leurs textes sont dans `projet/scripts/platform/succes.gd`.
