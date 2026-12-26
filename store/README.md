# Bureau Pro pour le Microsoft Store

L’édition MSIX classe les fichiers, les dossiers reconnus et les raccourcis du Bureau personnel. L’aperçu précède chaque rangement. Les déplacements et leur restauration sont suivis dans un historique local.

L’application WinForms fonctionne en français sur les PC x64 à partir de Windows 10, version 2004 (build 19041), avec .NET Framework 4.8. Elle utilise les droits ordinaires du compte Windows. Le paquet contient l’exécutable, ses ressources graphiques et la licence GPL v3. L’exécution de l’application ne nécessite aucun script PowerShell.

## Compiler le paquet de développement

Utilisez un poste Windows x64 avec .NET Framework 4.8 et le programme `makeappx.exe` x64 du [Windows SDK](https://developer.microsoft.com/windows/downloads/windows-sdk/). Le script de compilation cherche l’outil dans le SDK installé. Le paramètre `-MakeAppxPath` permet d’indiquer son emplacement.

Depuis la racine du dépôt, lancez dans PowerShell :

```powershell
.\store\Build-Msix.ps1 -Development
```

Le dossier `store/dist/` reçoit `BureauPro-1.0.0-x64-development.msix` et son empreinte SHA-256. Le paquet de développement utilise une identité de test. Il est non signé et prévu pour la validation du format et du contenu.

## Préparer le paquet de soumission

Relevez le nom du package, son éditeur (`CN=…`) et le nom d’affichage de l’éditeur dans la page d’identité de [Partner Center](https://partner.microsoft.com/dashboard/). Le nom d’affichage de l’application doit correspondre au nom réservé. Renseignez ces valeurs dans la commande suivante :

```powershell
.\store\Build-Msix.ps1 `
  -PackageName '<nom du package>' `
  -Publisher '<éditeur CN=…>' `
  -PublisherDisplayName '<nom affiché de l’éditeur>' `
  -DisplayName '<nom réservé de l’application>' `
  -Version '1.0.0.0'
```

Le paquet de soumission produit dans `store/dist/` est destiné à la certification. Microsoft applique la signature de distribution après validation du paquet. [Exigences relatives aux packages MSIX](https://learn.microsoft.com/windows/apps/publish/publish-your-app/msix/app-package-requirements)

La capacité `runFullTrust` permet à l’application WinForms de prévisualiser puis de déplacer ou restaurer les éléments du Bureau personnel avec les droits de l’utilisateur. Les modifications sont déclenchées par l’utilisateur dans l’interface. [Politique de confidentialité](../PRIVACY.md)
