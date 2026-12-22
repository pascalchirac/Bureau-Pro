# Code signing policy

## Signature des versions actuellement disponibles

Le projet Bureau Pro a soumis sa demande d'admission à [SignPath Foundation](https://signpath.org/). L'admission, l'attribution d'un certificat et la configuration du service restent en attente. Les installateurs actuellement générés par le dépôt ne portent pas de signature Authenticode de SignPath Foundation.

The project has submitted an application for free code signing through SignPath.io with a certificate issued to SignPath Foundation. Availability depends on the Foundation's acceptance and the configuration of a verified build. This policy will be updated to show the approved attribution once free signing is granted.

## Rôles du projet

| Rôle | Responsable |
| --- | --- |
| Auteur / Committer | [pascalchirac](https://github.com/pascalchirac) |
| Reviewer | [pascalchirac](https://github.com/pascalchirac) |
| Approver des signatures | [pascalchirac](https://github.com/pascalchirac) |

Le mainteneur du dépôt contrôle le code, vérifie les changements et approuve les versions destinées à la signature. Les conditions de SignPath prévoient l'authentification multifacteur des comptes des contributeurs concernés, la revue des contributions externes, une compilation vérifiable, et une approbation manuelle avant chaque signature.

## Compilation et intégrité

Le [workflow public de compilation](.github/workflows/build.yml) génère le MSI directement à partir de la version des sources contrôlée par GitHub. Il publie le fichier et un contrôle SHA-256. Si la candidature est acceptée, la compilation officielle sera reliée à SignPath et les signatures seront demandées uniquement pour les artefacts issus de cette compilation.

Une [configuration d'artefact préparatoire](.signpath/artifact-configurations/default.xml) décrit la signature imbriquée des scripts PowerShell puis du MSI. Elle doit être validée lors de la configuration de SignPath. Le workflow fournit à cet effet un artefact `BureauPro-signing-input` contenant uniquement le MSI non signé. Après signature, l'empreinte de téléchargement doit être recalculée à partir du MSI signé.

Chaque release indique son statut de signature. Les empreintes SHA-256 peuvent servir à vérifier l'intégrité du téléchargement. Une signature Authenticode publique pourra être contrôlée avec `Get-AuthenticodeSignature` lorsqu'elle sera effectivement disponible.

## Confidentialité

Bureau Pro traite les données localement, sans transfert automatique de documents ou de journaux. Consultez la [politique de confidentialité](PRIVACY.md) pour les détails concernant les fonctionnalités et les services externes accessibles sur action de l'utilisateur.
