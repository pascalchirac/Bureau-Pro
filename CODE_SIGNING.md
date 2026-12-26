# Signature des versions

## Installateur MSI sur GitHub

L'installateur MSI de la [version 1.0.0](https://github.com/pascalchirac/Bureau-Pro/releases/tag/v1.0.0) est non signé. Bureau Pro ne dispose pas actuellement d'un certificat émis par SignPath Foundation. Le statut de signature figure dans les notes de chaque version.

Le [workflow de compilation](.github/workflows/build.yml) vérifie les sources sur Windows et génère le MSI. Pour contrôler l'intégrité du téléchargement, comparez son empreinte SHA-256 à celle indiquée dans `SHA256SUMS.txt`, fourni avec la version.

```powershell
Get-FileHash .\BureauPro-1.0.0.msi -Algorithm SHA256
```

## Édition Microsoft Store

Le paquet MSIX est en préparation. Microsoft signe les paquets MSIX distribués par le Store après certification. Cette signature concerne le paquet distribué par Microsoft. [Exigences Microsoft pour les paquets](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/app-package-requirements)

## Approbation des versions

Le mainteneur, [EPEY Pascal Chirac](https://github.com/pascalchirac), vérifie les changements et approuve les versions publiées. Les versions signées seront identifiées dans les notes de version ou sur la fiche officielle de distribution.

**English summary.** The MSI currently available on GitHub is unsigned. The checksum verifies download integrity. Microsoft Store signing applies to the certified MSIX distributed by the Store.
