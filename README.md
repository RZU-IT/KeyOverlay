# KeyOverlay

Afficher ZQSD, les clics souris et Espace pendant le jeu.

[Télécharger pour Windows](https://github.com/RZU-IT/KeyOverlay/releases/tag/v0.1.0-beta.1)

## Utilisation

F8 : position. F9 : ZQSD ou WASD. F10 : couleur. F11 : style. Échap : fermer. Les cases s’allument pendant l’appui. Aucune saisie clavier n’est conservée dans un fichier.

## Compiler

gem install gosu ocra

```sh
ruby build.rb
```

## Validation

Bêta testée sur un PC Windows 11. Validation des préférences, raccourcis et persistance. Rendu réel hors écran des cases au repos et actives, des deux dispositions et des trois styles. Aucune touche physique n’a été injectée.
Les six programmes ont également été ouverts puis fermés sur un bureau Windows isolé, sans basculer le bureau actif. Ce contrôle de démarrage ne remplace pas un test de chaque fonction sur d’autres PC.

Copyright 2026 RZU Informatique. Les dépendances conservent leurs licences respectives.
