# Bureau Pro

<img src="payload/BureauPro.png" alt="Logo Bureau Pro" width="88">

**Rangez votre Bureau Windows et retrouvez vos fichiers.** Bureau Pro affiche chaque déplacement avant de l'appliquer et conserve un historique local pour annuler le dernier rangement.

[![Compilation MSI](https://github.com/pascalchirac/Bureau-Pro/actions/workflows/build.yml/badge.svg)](https://github.com/pascalchirac/Bureau-Pro/actions/workflows/build.yml) [![Licence GPL v3](https://img.shields.io/badge/licence-GPL%20v3-blue)](LICENSE)

**[Télécharger Bureau Pro 1.0.0 pour Windows](https://github.com/pascalchirac/Bureau-Pro/releases/tag/v1.0.0)** · [Versions](CHANGELOG.md) · [Confidentialité](PRIVACY.md) · [Support](https://github.com/pascalchirac/Bureau-Pro/issues)

## Ce que fait Bureau Pro

- **Prévisualiser** les fichiers, dossiers et raccourcis à déplacer avec leur destination.
- **Classer** les éléments reconnus par thème ou type dans `Bureau - Classement` et les raccourcis personnels dans `Applications`.
- **Éviter les écrasements** en attribuant un nom unique si la destination existe déjà.
- **Annuler** le dernier rangement de fichiers et dossiers ou le dernier classement de raccourcis depuis l'historique local.

## Installer et utiliser

1. Sur la [page de la version 1.0.0](https://github.com/pascalchirac/Bureau-Pro/releases/tag/v1.0.0), téléchargez `BureauPro-1.0.0.msi` et `SHA256SUMS.txt`.
2. Comparez l'empreinte du MSI à celle publiée dans `SHA256SUMS.txt`. La commande ci-dessous calcule l'empreinte du fichier téléchargé.
3. Lancez l'installation, puis ouvrez Bureau Pro depuis le menu Démarrer ou le raccourci du Bureau. Le rangement commence uniquement lorsque vous le confirmez.
4. Choisissez les éléments à traiter. Cliquez sur **Prévisualiser le rangement**, vérifiez les destinations, puis cliquez sur **Ranger le Bureau**.

```powershell
Get-FileHash .\BureauPro-1.0.0.msi -Algorithm SHA256
```

L'édition MSI fonctionne sous Windows 10 et 11 avec Windows PowerShell 5.1. Le classement du Bureau partagé est facultatif et peut demander une autorisation administrateur Windows.

Le **MSI 1.0.0 est non signé**. Windows peut afficher un avertissement. La somme SHA-256 sert à vérifier l'intégrité du téléchargement. Consultez le [statut de signature](CODE_SIGNING.md).

## Édition Microsoft Store

Une édition MSIX native est en préparation. Elle est conçue pour le Bureau personnel et fonctionne avec les droits du compte Windows courant. Sa disponibilité et sa signature dépendent de la certification Microsoft Store. Le [code de l’édition MSIX et son guide de compilation](store/) sont disponibles dans ce dépôt.

## Désinstaller

Dans Windows, accédez à **Paramètres → Applications**, sélectionnez **Bureau Pro**, puis **Désinstaller**. Vous pouvez annuler le dernier rangement avant de désinstaller. Vos documents et journaux locaux restent dans leurs dossiers.

## Compiler le MSI

La compilation nécessite Windows, Windows PowerShell 5.1 et Python **3.12** pour le module `msilib`.

```powershell
powershell.exe -NoProfile -File .\tests\Smoke-Test.ps1
py -3.12 .\build\build_msi.py
```

Le test utilise un Bureau fictif. Le MSI est écrit dans `dist/`. Chaque compilation utilise un identifiant de package unique. Une recompilation peut donc produire une empreinte différente. Le [workflow GitHub Actions](.github/workflows/build.yml) exécute le test et génère l'installateur et son empreinte.

## Contribuer

Dans un [signalement](https://github.com/pascalchirac/Bureau-Pro/issues), indiquez la version de Bureau Pro, votre version de Windows et les étapes de reproduction. Utilisez des noms de fichiers fictifs dans les captures et extraits de journaux. Consultez [SECURITY.md](SECURITY.md) pour les problèmes liés à la sécurité ou à une perte de données.

Bureau Pro est développé par [EPEY Pascal Chirac](https://github.com/pascalchirac) et distribué sous [licence GNU GPL v3.0 uniquement](LICENSE), sans garantie.

**English summary.** Bureau Pro is a free, open-source desktop organizer for Windows. Preview file and shortcut moves, sort into folders and undo the last operation using a local history. The current GitHub MSI is unsigned. A native Microsoft Store edition is in development.
