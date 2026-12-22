#requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (c) 2026 EPEY Pascal Chirac
<#
    Rangement du Bureau Windows, par usage et par type.
    Aperçu sans écriture, historique et annulation des déplacements.
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Preview', 'Apply', 'Undo', 'PreviewShortcuts', 'ApplyShortcuts', 'UndoShortcuts')]
    [string]$Mode = 'Menu',
    [string]$DesktopPath = [Environment]::GetFolderPath('DesktopDirectory'),
    [switch]$IncludeFolders,
    [switch]$IncludeShortcuts,
    [AllowEmptyString()]
    [string]$CommonDesktopPath,
    [switch]$PersonalOnly,
    [switch]$OutputUtf8
)

$ErrorActionPreference = 'Stop'
if ($OutputUtf8) {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $OutputEncoding = [Console]::OutputEncoding
}
$desktopItem = Get-Item -LiteralPath $DesktopPath -Force
if (-not $desktopItem.PSIsContainer -or ($desktopItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Le Bureau doit être un dossier réel et accessible.'
}
$desktop = $desktopItem.FullName.TrimEnd('\')
$hub = Join-Path $desktop 'Bureau - Classement'
$history = Join-Path $hub '00 - Historique'
$applications = Join-Path $desktop 'Applications'
$protectedAttributes = [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReparsePoint
$selfNames = @('BureauPro.ps1', 'BureauPro.ico', 'Ranger_Bureau.ps1', 'Ranger_Raccourcis.ps1', 'Ranger mon bureau.bat', 'Rangement_journal.txt', (Split-Path -Leaf $PSCommandPath))

# Le Bureau commun ne doit jamais être utilisé par défaut lors d'un test sur un autre dossier.
$windowsDesktop = [Environment]::GetFolderPath('DesktopDirectory')
$windowsCommonDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
if ($PersonalOnly) {
    $CommonDesktopPath = ''
} elseif (-not $PSBoundParameters.ContainsKey('CommonDesktopPath') -and $desktop -eq $windowsDesktop) {
    $CommonDesktopPath = $windowsCommonDesktop
}
if ($CommonDesktopPath) { $CommonDesktopPath = [IO.Path]::GetFullPath($CommonDesktopPath).TrimEnd('\') }

$career = '01 - Carrière et candidatures'
$work = '02 - Travail et exploitation IT'
$training = '03 - Formations et certifications'
$projects = '04 - Projets et cybersécurité'
$technical = '05 - Informatique et fichiers techniques'
$office = '06 - Documents et bureautique'
$media = '07 - Médias'
$archives = '08 - Archives et logiciels'

function Get-NormalizedName([string]$Name) {
    return ([regex]::Replace($Name.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '')).ToLowerInvariant()
}

function Get-ProtectionReason($Item) {
    if ($Item.FullName -eq $hub -or $Item.FullName -eq $applications -or $selfNames -contains $Item.Name) { return 'Dispositif de rangement' }
    if ($Item.Attributes -band $protectedAttributes) { return 'Élément système, caché ou lien de dossier' }
    $name = Get-NormalizedName $Item.Name
    if ($name -match '^(~|\.env(?:\.|$)|\.git$|\.ssh$|\.gnupg$|(?:backup|sauvegarde|restauration|restore)(?:[\s_.-]|$)|certificat serveur ssl$)') { return 'Temporaire, sensible ou sauvegarde technique' }
    if ($Item.PSIsContainer) { return $null }
    if ($Item.Extension -in @('.lnk', '.url', '.website', '.appref-ms', '.library-ms', '.scf')) { return 'Raccourci (classement par application)' }
    if ($Item.Extension -in @('.tmp', '.part', '.partial', '.crdownload', '.download', '.lock', '.lck', '.opdownload')) { return 'Fichier temporaire ou téléchargement en cours' }
    if ($Item.Extension -in @('.ini', '.dll', '.sys', '.drv', '.ocx', '.config', '.pem', '.key', '.pfx', '.p12', '.cer', '.crt', '.csr', '.der', '.kdbx', '.ppk', '.ovpn', '.rdp', '.db', '.sqlite', '.sqlite3')) { return 'Fichier système, de configuration ou sensible' }
    if ($name -match '^(index\.html?$|google[0-9a-f]+\.html$|id_(rsa|ed25519)(\.pub)?$|hosts$|(?:credentials|secrets|token|private[_-]?key)(?:[._ -]|$))') { return 'Fichier potentiellement lié à un service actif ou sensible' }
    if ($Item.Extension -eq '.exe' -and $name -notmatch 'setup|installer|installateur|installation') { return 'Application exécutable potentiellement utilisée' }
    return $null
}

# Les thèmes personnels et professionnels passent avant les extensions.
function Get-SubjectCategory([string]$Name) {
    if ($Name -match '^(cv(?:[\s_.-]|$)|curriculum|lettre[\s_-]+(?:de[\s_-]+)?motivation|lm[\s_-]|candidature|offre[\s_-]+(?:d[\s_-]+)?emploi)') { return "$career\CV, lettres et dossiers" }
    if ($Name -match '(^|[\s_.-])(certificats?|certifications?|attestations?|diplomes?|comptia|ccna|security[+])([\s_.+-]|$)|^(?:tutos?|tutoriels?|cours|formations?|examens?)(?:[\s_.-]|$)') { return "$training\Cours, attestations et certifications" }
    if ($Name -match '(^|[\s_.-])(audits?|infogerance|projets?|lab|laboratoire|soutenance)(?:[\s_.-]|$)') { return "$projects\Projets, audits et laboratoires" }
    if ($Name -match '^(rapports?|rapp|memos?|checklist|re[\s_-]+incidents?|incidents?|pca|cr|missions?|compte[\s_-]+rendu|procedure|suivi)(?:[\s_.-]|$)') { return "$work\Rapports, missions et suivi" }
    return $null
}

function Get-Category($Item) {
    $name = Get-NormalizedName $Item.Name
    if ($Item.PSIsContainer) {
        # Récupération des dossiers créés par l'ancien script, sans les fusionner.
        switch ($name) {
            'archives et iso' { return "$archives\Dossiers existants" }
            'documents' { return "$office\Dossiers existants" }
            'tableurs' { return "$office\Dossiers existants" }
            'images' { return "$media\Dossiers existants" }
            'notes txt' { return "$office\Dossiers existants" }
            'scripts' { return "$technical\Dossiers existants" }
        }
        # Un projet avec des dépendances ou un dépôt local peut avoir des chemins actifs.
        foreach ($marker in @('.git', '.venv', 'node_modules')) {
            if (Test-Path -LiteralPath (Join-Path $Item.FullName $marker)) { return $null }
        }
        return Get-SubjectCategory $name
    }

    $subject = Get-SubjectCategory $name
    if ($subject) { return $subject }
    switch ($Item.Extension.ToLowerInvariant()) {
        { $_ -in @('.doc', '.docx', '.docm', '.odt', '.pdf', '.rtf', '.xps') } { return "$office\Documents généraux" }
        { $_ -in @('.xls', '.xlsx', '.xlsm', '.csv', '.ods', '.tsv') } { return "$office\Tableurs" }
        { $_ -in @('.ppt', '.pptx', '.pptm', '.odp', '.pps', '.ppsx') } { return "$office\Présentations" }
        { $_ -in @('.txt', '.md', '.rst', '.one') } { return "$office\Notes" }
        { $_ -in @('.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp', '.svg', '.heic', '.tif', '.tiff', '.ico') } { return "$media\Images et captures" }
        { $_ -in @('.mp4', '.mkv', '.mov', '.avi', '.webm', '.wmv', '.m4v') } { return "$media\Vidéos" }
        { $_ -in @('.mp3', '.wav', '.m4a', '.flac', '.ogg', '.aac') } { return "$media\Audio" }
        { $_ -in @('.zip', '.rar', '.7z', '.iso', '.img', '.gz', '.tar', '.bz2', '.xz', '.vhd', '.vhdx') } { return "$archives\Archives et images disque" }
        { $_ -in @('.exe', '.msi', '.msix', '.appx', '.appxbundle', '.msixbundle', '.apk') } { return "$archives\Installateurs" }
        { $_ -in @('.bat', '.cmd', '.vbs', '.ps1', '.psm1', '.py', '.sh', '.sql', '.js', '.ts', '.cs', '.java', '.php', '.ipynb') } { return "$technical\Scripts et code" }
        { $_ -in @('.html', '.htm', '.css', '.json', '.xml', '.yaml', '.yml', '.toml') } { return "$technical\Web et données" }
        { $_ -in @('.log', '.evtx', '.pcap', '.pcapng', '.etl', '.dmp') } { return "$technical\Journaux et diagnostics" }
        { $_ -in @('.pkt', '.pka', '.drawio', '.vsd', '.vsdx', '.gns3') } { return "$technical\Réseaux et schémas" }
        default { return $null }
    }
}

function Assert-SafeDirectory([string]$Path, [switch]$Create) {
    $fullPath = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($fullPath -ne $desktop -and -not $fullPath.StartsWith($desktop + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Chemin hors du Bureau : $fullPath"
    }
    $current = $fullPath
    while ($true) {
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force
            if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw "Dossier inaccessible, fichier ou lien de redirection : $current"
            }
        }
        if ($current -eq $desktop) { break }
        $current = [IO.Path]::GetDirectoryName($current)
    }
    if ($Create) { [void][IO.Directory]::CreateDirectory($fullPath) }
}

function Assert-MovePair($Entry) {
    $source = [IO.Path]::GetFullPath([string]$Entry.Source)
    $destination = [IO.Path]::GetFullPath([string]$Entry.Destination)
    if ([IO.Path]::GetDirectoryName($source) -ne $desktop -or $source -eq $hub) {
        throw "Source invalide : $source"
    }
    if (-not $destination.StartsWith($hub + '\', [StringComparison]::OrdinalIgnoreCase) -or
        $destination.StartsWith($history + '\', [StringComparison]::OrdinalIgnoreCase) -or $destination -eq $history) {
        throw "Destination invalide : $destination"
    }
    Assert-SafeDirectory ([IO.Path]::GetDirectoryName($destination))
    Assert-SafeDirectory $desktop
}

function Get-UniqueDestination($Item, [string]$Category, $Reserved) {
    $parent = Join-Path $hub $Category
    $candidate = Join-Path $parent $Item.Name
    $number = 2
    if ($Item.PSIsContainer) { $base = $Item.Name; $extension = '' }
    else { $base = $Item.BaseName; $extension = $Item.Extension }
    while ((Test-Path -LiteralPath $candidate) -or $Reserved.Contains($candidate)) {
        $candidate = Join-Path $parent (('{0} ({1}){2}' -f $base, $number, $extension))
        $number++
    }
    [void]$Reserved.Add($candidate)
    return $candidate
}

function New-Plan([bool]$Folders) {
    $moves = [Collections.Generic.List[object]]::new()
    $skipped = [Collections.Generic.List[object]]::new()
    $reserved = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    Assert-SafeDirectory $hub
    foreach ($item in (Get-ChildItem -LiteralPath $desktop -Force | Sort-Object Name)) {
        $reason = Get-ProtectionReason $item
        if (-not $reason -and $item.PSIsContainer -and -not $Folders) { $reason = 'Dossier déjà existant (option dédiée)' }
        if (-not $reason) {
            $category = Get-Category $item
            if (-not $category) { $reason = 'À vérifier manuellement (type ou dossier non reconnu)' }
        }
        if ($reason) {
            $skipped.Add([pscustomobject]@{ Name = $item.Name; Reason = $reason })
            continue
        }
        try {
            Assert-SafeDirectory (Join-Path $hub $category)
            $destination = Get-UniqueDestination $item $category $reserved
        } catch {
            $skipped.Add([pscustomobject]@{ Name = $item.Name; Reason = 'Destination à vérifier : ' + $_.Exception.Message })
            continue
        }
        $entry = [pscustomobject]@{
            Id = [Guid]::NewGuid().ToString('N')
            Source = $item.FullName
            Destination = $destination
            Category = $category
            IsDirectory = [bool]$item.PSIsContainer
            Bytes = if ($item.PSIsContainer) { $null } else { $item.Length }
            WriteTicks = if ($item.PSIsContainer) { $null } else { [string]$item.LastWriteTimeUtc.Ticks }
        }
        try { Assert-MovePair $entry }
        catch {
            $skipped.Add([pscustomobject]@{ Name = $item.Name; Reason = 'Destination à vérifier : ' + $_.Exception.Message })
            continue
        }
        $moves.Add($entry)
    }
    return [pscustomobject]@{ Moves = $moves.ToArray(); Skipped = $skipped.ToArray(); Folders = $Folders }
}

function Show-Plan($Plan) {
    Write-Host "`nAPERÇU DU RANGEMENT" -ForegroundColor Cyan
    Write-Host "Bureau : $desktop"
    Write-Host "Dossier central : $hub"
    Write-Host "Éléments à déplacer : $($Plan.Moves.Count) | Conservés : $($Plan.Skipped.Count)"
    foreach ($group in ($Plan.Moves | Group-Object Category | Sort-Object Name)) {
        Write-Host "`n  $($group.Name)" -ForegroundColor Green
        foreach ($entry in $group.Group) {
            $label = if ($entry.IsDirectory) { '[Dossier]' } else { '[Fichier]' }
            $name = [IO.Path]::GetFileName($entry.Source)
            $destName = [IO.Path]::GetFileName($entry.Destination)
            if ($name -ne $destName) { $name += " -> $destName (nom protégé contre le doublon)" }
            Write-Host "    $label $name"
        }
    }
    if ($Plan.Skipped.Count) {
        Write-Host "`nÉléments conservés :" -ForegroundColor Yellow
        foreach ($group in ($Plan.Skipped | Group-Object Reason | Sort-Object Name)) {
            Write-Host "  $($group.Count) - $($group.Name)"
            if ($group.Name -match 'vérifier') {
                foreach ($item in $group.Group) { Write-Host "    $($item.Name)" }
            }
        }
    }
    Write-Host ''
}

function Open-HistoryLock {
    Assert-SafeDirectory $history -Create
    $lockPath = Join-Path $history 'verrou.lock'
    if (Test-Path -LiteralPath $lockPath) {
        $lockItem = Get-Item -LiteralPath $lockPath -Force
        if ($lockItem.PSIsContainer -or ($lockItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Verrou de rangement invalide.' }
    }
    try { return [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None) }
    catch { throw 'Impossible de verrouiller le classement. Fermez les autres instances et réessayez.' }
}

function Write-Journal([string]$Path, [string]$Action, $Entry, [string]$Message = '') {
    $event = [ordered]@{
        Time = (Get-Date).ToString('o')
        Action = $Action
        Id = $Entry.Id
        Entry = $Entry
        Message = $Message
    }
    $line = ($event | ConvertTo-Json -Compress -Depth 5) + [Environment]::NewLine
    [IO.File]::AppendAllText($Path, $line, [Text.UTF8Encoding]::new($false))
}

function Assert-ExpectedItem($Entry, [string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if (($item.Attributes -band $protectedAttributes) -or ([bool]$item.PSIsContainer -ne [bool]$Entry.IsDirectory)) { throw 'Élément modifié, protégé ou redirigé.' }
    if (-not $Entry.IsDirectory -and ($item.Length -ne $Entry.Bytes -or [string]$item.LastWriteTimeUtc.Ticks -ne [string]$Entry.WriteTicks)) {
        throw 'Le fichier a été modifié depuis le rangement ou son aperçu.'
    }
}

function Invoke-Move($Entry, [switch]$Undo) {
    Assert-MovePair $Entry
    $from = $Entry.Source
    $to = $Entry.Destination
    if ($Undo) { $from = $Entry.Destination; $to = $Entry.Source }
    Assert-ExpectedItem $Entry $from
    if (Test-Path -LiteralPath $to) { throw "Un élément existe déjà à la destination : $to" }
    Assert-SafeDirectory ([IO.Path]::GetDirectoryName($to)) -Create
    # Déplacement exact, sans remplacement ni fusion, même en cas de collision tardive.
    if ($Entry.IsDirectory) { [IO.Directory]::Move($from, $to) }
    else { [IO.File]::Move($from, $to) }
}

function Invoke-Apply($Plan) {
    if (-not $Plan.Moves.Count) { Write-Host 'Aucun élément à ranger.' -ForegroundColor Green; return $true }
    $lock = Open-HistoryLock
    try {
        $journal = Join-Path $history ('Rangement_{0}_{1}.jsonl' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'), [Guid]::NewGuid().ToString('N'))
        $moved = 0
        $failed = 0
        foreach ($entry in $Plan.Moves) {
            # Journaliser la destination avant chaque tentative, y compris en cas d'interruption.
            Write-Journal $journal 'Prepared' $entry
            try { Invoke-Move $entry }
            catch {
                $failed++
                Write-Journal $journal 'Failed' $entry $_.Exception.Message
                Write-Host "Échec : $([IO.Path]::GetFileName($entry.Source)) - $($_.Exception.Message)" -ForegroundColor Yellow
                continue
            }
            $moved++
            # Certains volumes ajustent la date de modification lors du déplacement.
            # Conserver l'état réel à l'arrivée pour une annulation fiable.
            if (-not $entry.IsDirectory) {
                $arrived = Get-Item -LiteralPath $entry.Destination -Force
                $entry.WriteTicks = [string]$arrived.LastWriteTimeUtc.Ticks
                $entry.Bytes = $arrived.Length
            }
            Write-Journal $journal 'Moved' $entry
        }
        Write-Host "`nRANGEMENT TERMINÉ : $moved déplacé(s), $failed échec(s)." -ForegroundColor Green
        Write-Host "Historique : $journal"
        return ($failed -eq 0)
    } finally { $lock.Dispose() }
}

function Get-LastUndoBatch {
    if (-not (Test-Path -LiteralPath $history)) { return $null }
    Assert-SafeDirectory $history
    foreach ($file in (Get-ChildItem -LiteralPath $history -File -Filter 'Rangement_*.jsonl' | Sort-Object Name -Descending)) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $entries = [Collections.Generic.List[object]]::new()
        $movedEntries = @{}
        $states = @{}
        foreach ($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)) {
            if (-not $line.Trim()) { continue }
            try { $event = $line | ConvertFrom-Json -ErrorAction Stop }
            catch { Write-Warning "Entrée illisible dans $($file.Name)."; continue }
            switch ($event.Action) {
                'Prepared' { $entries.Add($event.Entry); $states[$event.Id] = 'Prepared' }
                'Moved' { $states[$event.Id] = 'Moved'; $movedEntries[$event.Id] = $event.Entry }
                'Failed' { $states[$event.Id] = 'Failed' }
                'Undone' { $states[$event.Id] = 'Undone' }
            }
        }
        $remaining = [Collections.Generic.List[object]]::new()
        foreach ($entry in $entries) {
            if ($states[$entry.Id] -eq 'Moved') { $remaining.Add($movedEntries[$entry.Id]) }
            elseif ($states[$entry.Id] -eq 'Prepared') {
                # Une coupure entre le déplacement et son enregistrement peut laisser une intention seule.
                try {
                    Assert-MovePair $entry
                    if (-not (Test-Path -LiteralPath $entry.Source) -and (Test-Path -LiteralPath $entry.Destination)) {
                        Assert-ExpectedItem $entry $entry.Destination
                        $remaining.Add($entry)
                    }
                } catch { Write-Warning "Vérification manuelle nécessaire : $($entry.Source)" }
            }
        }
        if ($remaining.Count) { return [pscustomobject]@{ Journal = $file.FullName; Entries = $remaining.ToArray() } }
    }
    return $null
}

function Invoke-Undo($Batch) {
    if (-not $Batch) { Write-Host 'Aucun rangement à annuler.' -ForegroundColor Green; return $true }
    $lock = Open-HistoryLock
    try {
        # Charger l'état récent après le verrou, pour éviter une annulation en double.
        $latest = Get-LastUndoBatch
        if (-not $latest -or $latest.Journal -ne $Batch.Journal) { throw 'Historique modifié. Affichez de nouveau le rangement à annuler.' }
        $entries = $latest.Entries
        $restored = 0
        $blocked = 0
        for ($i = $entries.Count - 1; $i -ge 0; $i--) {
            $entry = $entries[$i]
            try { Invoke-Move $entry -Undo }
            catch {
                $blocked++
                Write-Journal $latest.Journal 'UndoBlocked' $entry $_.Exception.Message
                Write-Host "Conservé : $([IO.Path]::GetFileName($entry.Source)) - $($_.Exception.Message)" -ForegroundColor Yellow
                continue
            }
            $restored++
            Write-Journal $latest.Journal 'Undone' $entry
        }
        Write-Host "`nANNULATION TERMINÉE : $restored restauré(s), $blocked non restauré(s)." -ForegroundColor Cyan
        return ($blocked -eq 0)
    } finally { $lock.Dispose() }
}

function Get-ShortcutToolPath {
    # Le moteur des raccourcis est installé à côté du moteur principal.
    $candidate = Join-Path $PSScriptRoot 'Ranger_Raccourcis.ps1'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        $item = Get-Item -LiteralPath $candidate -Force
        if (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $item.FullName }
    }
    throw 'Module de rangement des raccourcis introuvable.'
}

function Invoke-ShortcutTool([string]$Action, [string]$Scope, [switch]$Quiet, [switch]$Elevated) {
    $script = Get-ShortcutToolPath
    $engine = Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $engine -PathType Leaf)) { throw 'Windows PowerShell est introuvable.' }
    $argsList = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $script,
        '-Mode', $Action, '-Scope', $Scope, '-PersonalDesktop', $desktop)
    if ($OutputUtf8) { $argsList += '-OutputUtf8' }
    if ($CommonDesktopPath -and $Scope -ne 'Personal') { $argsList += @('-CommonDesktop', $CommonDesktopPath) }
    if ($Action -eq 'CheckUndo' -and $Scope -eq 'Common') { $argsList += '-LatestBatchOnly' }
    if ($Elevated) {
        # Start-Process joint la liste des arguments : conserver les guillemets des chemins.
        $quotedArgs = foreach ($argument in $argsList) { '"' + $argument + '"' }
        $process = Start-Process -FilePath $engine -ArgumentList $quotedArgs -Verb RunAs -WindowStyle Hidden -PassThru -Wait -ErrorAction Stop
        return $process.ExitCode
    }
    if ($Quiet) { & $engine @argsList | Out-Null }
    else { & $engine @argsList | Out-Host }
    return $LASTEXITCODE
}

function Invoke-ShortcutAction([string]$Action) {
    $scope = if ($CommonDesktopPath) { 'Both' } else { 'Personal' }
    if ($Action -eq 'Preview') { return ((Invoke-ShortcutTool 'Preview' $scope) -eq 0) }

    # Seuls les changements sur le vrai Bureau partagé nécessitent les droits administrateur.
    $sharedWindowsDesktop = $CommonDesktopPath -and ($CommonDesktopPath -eq $windowsCommonDesktop)
    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    $isAdministrator = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($sharedWindowsDesktop -and -not $isAdministrator) {
        $checkMode = if ($Action -eq 'Undo') { 'CheckUndo' } else { 'Check' }
        $status = Invoke-ShortcutTool $checkMode 'Common' -Quiet
        if ($status -eq 0) {
            Write-Host "`nWindows peut demander une autorisation administrateur pour les raccourcis communs." -ForegroundColor Yellow
            try {
                $result = Invoke-ShortcutTool $Action $scope -Elevated
                if ($result -eq 0) { Write-Host 'Opération sur les raccourcis terminée.' -ForegroundColor Green }
                else { Write-Warning "Le rangement des raccourcis a signalé une erreur (code $result). Consultez l'historique." }
                return ($result -eq 0)
            } catch {
                Write-Warning "Autorisation administrateur indisponible : $($_.Exception.Message)"
                if ($Action -eq 'Apply') { [void](Invoke-ShortcutTool 'Apply' 'Personal') }
                return $false
            }
        }
        if ($status -ne 2) {
            Write-Warning 'Impossible de vérifier les raccourcis communs.'
            if ($Action -eq 'Apply') { [void](Invoke-ShortcutTool 'Apply' 'Personal') }
            return $false
        }
    }
    return ((Invoke-ShortcutTool $Action $scope) -eq 0)
}

function Show-Menu {
    while ($true) {
        Write-Host "`n========================================" -ForegroundColor Cyan
        Write-Host '  RANGEMENT DU BUREAU PRO' -ForegroundColor Cyan
        Write-Host '========================================' -ForegroundColor Cyan
        Write-Host '  1. Prévisualiser les fichiers'
        Write-Host '  2. Ranger les fichiers'
        Write-Host '  3. Prévisualiser le rangement complet (fichiers, dossiers, applications)'
        Write-Host '  4. Ranger le Bureau complet (fichiers, dossiers, applications)'
        Write-Host '  5. Annuler le dernier rangement de fichiers et dossiers'
        Write-Host '  6. Ouvrir le dossier de classement'
        Write-Host "  7. Ouvrir l'historique"
        Write-Host '  8. Prévisualiser les raccourcis des applications'
        Write-Host '  9. Ranger les raccourcis des applications'
        Write-Host ' 10. Annuler le dernier rangement des raccourcis'
        Write-Host '  0. Quitter'
        $choice = Read-Host 'Votre choix'
        try {
            switch ($choice) {
                { $_ -in @('1', '2', '3', '4') } {
                    $complete = $choice -in @('3', '4')
                    $plan = New-Plan $complete
                    Show-Plan $plan
                    if ($complete) { [void](Invoke-ShortcutAction 'Preview') }
                    if ($choice -in @('2', '4') -and ($plan.Moves.Count -or $complete)) {
                        if ((Read-Host 'Tapez OUI pour appliquer cet aperçu') -eq 'OUI') {
                            [void](Invoke-Apply $plan)
                            if ($complete) { [void](Invoke-ShortcutAction 'Apply') }
                        }
                        else { Write-Host 'Rangement annulé. Aucun déplacement.' }
                    }
                }
                '5' {
                    $batch = Get-LastUndoBatch
                    if (-not $batch) { Write-Host 'Aucun rangement à annuler.'; continue }
                    Write-Host "`n$($batch.Entries.Count) élément(s) à restaurer sur le Bureau :" -ForegroundColor Yellow
                    $batch.Entries | ForEach-Object { Write-Host "  $([IO.Path]::GetFileName($_.Source))" }
                    if ((Read-Host 'Tapez OUI pour restaurer ces éléments') -eq 'OUI') { [void](Invoke-Undo $batch) }
                }
                '6' { if (Test-Path -LiteralPath $hub) { Assert-SafeDirectory $hub; Invoke-Item -LiteralPath $hub } else { Write-Host 'Le classement sera créé lors du premier rangement.' } }
                '7' { if (Test-Path -LiteralPath $history) { Assert-SafeDirectory $history; Invoke-Item -LiteralPath $history } else { Write-Host 'Aucun historique pour le moment.' } }
                '8' { [void](Invoke-ShortcutAction 'Preview') }
                '9' {
                    [void](Invoke-ShortcutAction 'Preview')
                    if ((Read-Host 'Tapez OUI pour ranger les raccourcis') -eq 'OUI') { [void](Invoke-ShortcutAction 'Apply') }
                }
                '10' {
                    if ((Read-Host 'Tapez OUI pour annuler le dernier classement des raccourcis') -eq 'OUI') { [void](Invoke-ShortcutAction 'Undo') }
                }
                '0' { return }
                default { Write-Host 'Choix invalide.' -ForegroundColor Yellow }
            }
        } catch { Write-Host "Erreur : $($_.Exception.Message)" -ForegroundColor Red }
    }
}

try {
    switch ($Mode) {
        'Preview' {
            Show-Plan (New-Plan ([bool]$IncludeFolders))
            if ($IncludeShortcuts -and -not (Invoke-ShortcutAction 'Preview')) { exit 1 }
            exit 0
        }
        'Apply' {
            $plan = New-Plan ([bool]$IncludeFolders)
            Show-Plan $plan
            if ($IncludeShortcuts) { [void](Invoke-ShortcutAction 'Preview') }
            $ok = Invoke-Apply $plan
            if ($IncludeShortcuts) { $shortcutOk = Invoke-ShortcutAction 'Apply'; $ok = $ok -and $shortcutOk }
            if ($ok) { exit 0 } else { exit 1 }
        }
        'Undo' { if (Invoke-Undo (Get-LastUndoBatch)) { exit 0 } else { exit 1 } }
        'PreviewShortcuts' { if (Invoke-ShortcutAction 'Preview') { exit 0 } else { exit 1 } }
        'ApplyShortcuts' { if (Invoke-ShortcutAction 'Apply') { exit 0 } else { exit 1 } }
        'UndoShortcuts' { if (Invoke-ShortcutAction 'Undo') { exit 0 } else { exit 1 } }
        'Menu' { Show-Menu }
    }
} catch {
    Write-Host "Erreur : $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
