class_name GameVersion
## Les numéros de version. Ils sont dans un script parce qu'une mise à jour légère ne peut pas changer project.godot :
## le moteur l'a déjà lu quand elle s'ouvre.

## La version affichée à l'accueil. À augmenter à chaque mise à jour.
const NUMBER := "1.1.0"
## Deux joueurs ne se rejoignent que s'ils ont le même. À changer seulement si ce que les ordinateurs s'envoient change, ou si
## la carte, les voitures ou les pièces ne sont plus les mêmes. 1.0.0 : trois voitures récentes et trois lieux abandonnés.
const ONLINE := "1.0.0"
