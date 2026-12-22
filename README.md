# Bureau Pro

![Bureau Pro](payload/BureauPro.png)

Bureau Pro est un utilitaire gratuit pour Windows 10 et Windows 11, développé par **EPEY Pascal Chirac**, qui organise les fichiers, les dossiers et les raccourcis du Bureau. Il fonctionne localement avec Windows PowerShell 5.1.

[Téléchargements](https://github.com/pascalchirac/Bureau-Pro/releases) · [Confidentialité](PRIVACY.md) · [Sécurité](SECURITY.md) · [Code signing policy](CODE_SIGNING.md)

## Fonctionnalités

- Prévisualisation des déplacements et des catégories avant le rangement.
- Classement des fichiers et de certains dossiers par thème et par type dans `Bureau - Classement`.
- Regroupement des raccourcis personnels dans `Applications` et, sur demande, des raccourcis partagés dans `Applications communes`.
- Protection des fichiers système, cachés, sensibles, temporaires et des raccourcis système.
- Nom unique lorsqu'une destination existe déjà, sans écrasement du fichier présent.
- Historique local et annulation du dernier rangement de fichiers et dossiers ou de raccourcis.

## Installation et utilisation

1. Ouvrez la page [Releases](https://github.com/pascalchirac/Bureau-Pro/releases) et téléchargez le fichier MSI de la version souhaitée, une fois publiée.
2. Vérifiez son empreinte SHA-256 à l'aide du fichier de contrôle joint à la version. Dans PowerShell, vous pouvez utiliser `Get-FileHash .\BureauPro-1.0.0.msi -Algorithm SHA256`.
3. Ouvrez l'installateur, puis lancez Bureau Pro depuis le Bureau ou le menu Démarrer.
4. Sélectionnez les éléments à ranger et cliquez sur **Prévisualiser le rangement**. Vérifiez la liste et les dossiers de destination avant de confirmer.
5. Cliquez sur **Ranger le Bureau** pour appliquer les déplacements. Le bouton d'annulation correspondant permet de rétablir les éléments du dernier rangement.

L'installateur fonctionne pour le compte Windows courant. Le traitement du Bureau commun est facultatif et peut demander une autorisation administrateur Windows. Une installation de Bureau Pro, à elle seule, ne lance aucun rangement.

### Signature des fichiers distribués

Le projet a soumis sa demande de signature de code auprès de SignPath Foundation et attend son examen. Les premiers installateurs sont **non signés**. Une empreinte SHA-256 permet de comparer le fichier téléchargé à celui publié, mais ne remplace pas une signature Authenticode. Windows peut avertir lors de l'ouverture d'un installateur non signé. Le statut de signature sera publié avec chaque version.

## Désinstallation

Dans Windows, ouvrez **Paramètres > Applications > Applications installées**, sélectionnez Bureau Pro puis **Désinstaller**.

La désinstallation enlève le programme et ses raccourcis. Les dossiers de classement, vos documents et votre historique restent accessibles. Vous pouvez annuler le rangement avant de désinstaller si vous souhaitez restaurer vos fichiers.

## Compilation depuis les sources

Prérequis de compilation

- Windows avec Windows PowerShell 5.1 et les outils Windows Installer intégrés.
- Python **3.12** pour le module standard `msilib`, supprimé à partir de Python 3.13.

Depuis la racine d'une copie du dépôt, lancez les commandes suivantes.

```powershell
py -3.12 .\build\build_msi.py
Get-FileHash .\dist\BureauPro-1.0.0.msi -Algorithm SHA256
```

Le script fabrique un MSI autonome dans `dist/` et vérifie la liste des fichiers emballés. Les fichiers `.ps1` et les ressources livrées sont dans `payload/`. Le package généré utilise un identifiant d'emballage unique et peut donc avoir une empreinte différente à chaque compilation, même à partir des mêmes sources.

Le test isolé des déplacements et de l'annulation peut être exécuté avec cette commande.

```powershell
powershell.exe -NoProfile -File .\tests\Smoke-Test.ps1
```

Le workflow [GitHub Actions](.github/workflows/build.yml) exécute le test, compile le MSI sur Windows et met le MSI non signé ainsi que son empreinte à disposition dans les artefacts de compilation. Lors de la publication d'une release GitHub, la balise `vX.Y.Z` doit correspondre à la version du MSI. Le workflow joint ensuite l'installateur non signé et son empreinte à la release.

## Licence

Bureau Pro, ses scripts de compilation et ses ressources graphiques sont distribués sous licence [GNU General Public License v3.0 uniquement (GPL-3.0-only)](LICENSE), sans garantie. Copyright © 2026 EPEY Pascal Chirac. Le texte de la licence accompagne également le MSI. Les sources correspondant aux versions officielles figurent dans les archives source de chaque [release](https://github.com/pascalchirac/Bureau-Pro/releases).

## Contribution

Les remarques ou demandes d'amélioration peuvent être publiées dans les [issues du dépôt](https://github.com/pascalchirac/Bureau-Pro/issues). Pour signaler une vulnérabilité ou une perte de données potentielle, consultez [SECURITY.md](SECURITY.md).

**Développeur et mainteneur** — [EPEY Pascal Chirac](https://github.com/pascalchirac)
