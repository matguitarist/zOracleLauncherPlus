# Oracle Launcher Plus

> [English version](README.md)

Un lanceur natif pour Mac Apple Silicon qui compile [`oracle-recompiled`](https://github.com/sp00nznet/oracle-recompiled) — les recompilations statiques de *The Legend of Zelda: Oracle of Ages* et *The Legend of Zelda: Oracle of Seasons* propulsées par [`gb-recompiled`](https://github.com/sp00nznet/gb-recompiled) — directement sur votre Mac à partir de vos propres ROM `.gbc`, puis vous permet d’y jouer avec des profils, sauvegardes, réglages et succès RetroAchievements.

**[Télécharger Oracle Launcher Plus](https://github.com/matguitarist/zOracleLauncherPlus/releases/latest/download/zOracleLauncherPlus.dmg)** · macOS 26 ou plus récent, Apple Silicon.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/play-dark.webp">
  <img src="docs/screenshots/play-light.webp" alt="Page Jouer d’Oracle Launcher Plus pour Oracle of Ages et Oracle of Seasons">
</picture>

## Ce qu’il fait

- **Vérifie vos ROM sur place** (`.gbc`, `.zip` ou `.7z`) pour *Oracle of Ages* (USA) et *Oracle of Seasons* (USA), sans jamais les copier ni les envoyer.
- **Compile nativement sur Apple Silicon** à partir de commits épinglés d’`oracle-recompiled` et de `gb-recompiled`, avec les outils de ligne de commande d’Apple, CMake et Ninja vérifiés par SHA-256, et SDL2 compilé depuis les sources (sans Homebrew).
- **Profils et sauvegardes** : gérez plusieurs profils par jeu, sauvegardez et restaurez vos fichiers `.sav` de 32 Kio, et importez vos sauvegardes d’émulateur.
- **Réglages par profil** : configurez la taille de la fenêtre, le filtre d’image, les lignes de balayage, la synchronisation verticale, le volume, la vitesse, le clavier et la manette (`bindings.cfg`).
- **Vos médias et RetroAchievements** : affichez les jaquettes et manuels de votre dossier média GBC et consultez votre progression RetroAchievements.

## Compiler depuis les sources

Nécessite macOS 26 sur Apple Silicon et Swift 6.2 (Xcode ou outils de ligne de commande) :

```zsh
./build.sh --open
```

## Mentions légales

Oracle Launcher Plus ne contient **aucune ROM, aucun fichier de jeu et aucun code généré**. Vous fournissez vos propres ROM `.gbc` obtenues légalement ; chaque portage est compilé localement sur votre Mac. Projet non officiel, non affilié à Nintendo, Capcom ni aux auteurs d’`oracle-recompiled` ou `gb-recompiled`.

## Licence

MIT — voir [LICENSE](LICENSE).
