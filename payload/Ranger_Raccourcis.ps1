#requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (c) 2026 EPEY Pascal Chirac
[CmdletBinding()]
param(
    [ValidateSet('Preview', 'Apply', 'Undo', 'Check', 'CheckUndo')]
    [string]$Mode = 'Preview',
    [ValidateSet('Both', 'Personal', 'Common')]
    [string]$Scope = 'Both',
    [string]$PersonalDesktop = [Environment]::GetFolderPath('DesktopDirectory'),
    [AllowEmptyString()]
    [string]$CommonDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory'),
    [switch]$LatestBatchOnly,
    [switch]$OutputUtf8
)

$ErrorActionPreference = 'Stop'
if ($OutputUtf8) {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    $OutputEncoding = [Console]::OutputEncoding
}
$personalItem = Get-Item -LiteralPath $PersonalDesktop -Force
if (-not $personalItem.PSIsContainer -or ($personalItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Le Bureau personnel doit être un dossier réel.' }
$personal = $personalItem.FullName.TrimEnd('\')
$locations = @(
    [pscustomobject]@{ Name = 'Personnel'; Root = $personal; Hub = Join-Path $personal 'Applications' }
)
$historyLocationNames = @('Personnel')
if (-not [string]::IsNullOrWhiteSpace($CommonDesktop)) {
    $historyLocationNames += 'Commun'
    if ($Scope -ne 'Personal') {
        $commonItem = Get-Item -LiteralPath $CommonDesktop -Force
        if (-not $commonItem.PSIsContainer -or ($commonItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Le Bureau commun doit être un dossier réel.' }
        $common = $commonItem.FullName.TrimEnd('\')
        if ($personal -eq $common) { throw 'Les deux bureaux doivent être distincts.' }
        $locations += [pscustomobject]@{ Name = 'Commun'; Root = $common; Hub = Join-Path $common 'Applications communes' }
    }
}
$selectedLocations = @(switch ($Scope) {
    'Personal' { $locations | Where-Object Name -eq 'Personnel' }
    'Common' { $locations | Where-Object Name -eq 'Commun' }
    default { $locations }
})
$selectedLocationNames = @($selectedLocations | ForEach-Object Name)
$history = Join-Path $personal 'Bureau - Classement\00 - Historique'
$extensions = @('.lnk', '.url', '.website', '.appref-ms')
$protectedAttributes = [IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System -bor [IO.FileAttributes]::ReparsePoint

# Identifier les applications courantes à partir de leur nom, y compris les variantes de version.
$categoryPatterns = [ordered]@{
    '01 - Navigateurs et Web' = 'firefox(?: ?portable)?|mozilla|google ?chrome|chrome(?: ?portable)?|chromium|edge|safari|brave|opera|vivaldi|tor browser|duckduckgo|internet explorer'
    '03 - Cybersécurité et confidentialité' = 'antivirus|kaspersky|bitdefender|malwarebytes|defender|burp suite|zap|proton pass|proton ?vpn|nord ?vpn|express ?vpn|surfshark|open ?vpn|vpn|forti ?client|cisco secure client|sophos|symantec|crowdstrike|keepass(?:xc)?|bitwarden|1password|lastpass|nmap|nessus|veracrypt|wireshark security'
    '02 - Réseaux et infrastructure' = 'cisco|packet tracer|gns3|eve ng|putty|winscp|wireshark|securecrt|mremoteng|moba ?xterm|filezilla|remote desktop|bureau a distance|centreon|zabbix|prtg|splunk|vmware|virtual ?box|hyper v|docker(?: ?desktop)?|portainer|mikrotik|winbox|anydesk|teamviewer|proxmox'
    '04 - Développement, données et IA' = 'visual ?studio(?: ?code)?|vs ?code|vscodium|git bash|git gui|github(?: desktop)?|gitlab|dbeaver|mysql|postgresql|pgadmin|mariadb|sqlite|sql developer|sql server management studio|power bi|python|jupyter|anaconda|pycharm|intellij|eclipse|netbeans|jetbrains|postman|insomnia|anything ?llm|ollama|claude|chat ?gpt|gemini|grok|openclaw(?: companion)?|copilot|cursor|notepad|sublime text|windows terminal|powershell|wsl|node js|r studio|android studio|visual paradigm'
    '05 - Maintenance et sauvegardes' = 'acronis|macrium|crystal ?disk(?:info|mark)?|wiztree|tree ?size|rufus|ventoy|7 zip|winrar|3utools|hwi?nfo|hwmonitor|cpu z|gpu z|ccleaner|recuva|clonezilla|veeam|easeus|aomei|disk ?genius|hddscan|memtest|malware removal|glpi|service ?now|manage ?engine service ?desk|ocs inventory'
    '06 - Communication et collaboration' = 'webex|microsip|microsoft teams|teams|skype|slack|zoom|whatsapp|telegram|discord|signal|facebook|messenger|linkedin|thunderbird'
    '07 - Bureautique et carrière' = 'microsoft office|office|microsoft 365|word|excel|power ?point|outlook|libre ?office|open ?office|adobe acrobat|nitro(?: pdf)?|foxit|pdf|one ?drive|google drive|proton drive|drop ?box|notion|todoist|onenote|evernote|calculator|calculatrice'
    '08 - Multimédia' = 'vlc|capcut|itunes|deemix|flemmix|ocam|obs(?: studio)?|audacity|gimp|photoshop|premiere|davinci|spotify|foobar2000|media player|lecteur multimedia|music|musique|paint|photos|mpc hc|kdenlive|blender|handbrake|potplayer'
}

function ConvertTo-NormalizedName([string]$Name) {
    $normalized = $Name.Normalize([Text.NormalizationForm]::FormD)
    $normalized = [regex]::Replace($normalized, '\p{Mn}', '')
    return ([regex]::Replace($normalized.ToLowerInvariant(), '[^\p{L}\p{Nd}]', ' ')).Trim() -replace '\s+', ' '
}

function Test-ProtectedShortcut($File) {
    if ($File.Extension -notin $extensions -or ($File.Attributes -band $protectedAttributes)) { return $true }
    $name = ConvertTo-NormalizedName $File.BaseName
    if ($name -match '^ranger (?:mon |le )?(?:bureau|raccourcis)\b') { return $true }
    # Les liens vers les éléments système du Bureau restent disponibles à la racine.
    return $name -match '^(?:bureau ?pro|ce pc|this pc|ordinateur|mon ordinateur|my computer|computer|corbeille|recycle bin|reseau|network|panneau de configuration|control panel|parametres|settings|explorateur de fichiers|file explorer|windows explorer|bureau|desktop|applications|applications communes|bureau classement)(?: raccourci| shortcut| \d+)*$'
}

function Get-ShortcutCategory($File) {
    $name = ConvertTo-NormalizedName $File.BaseName
    foreach ($patternCategory in $categoryPatterns.Keys) {
        if ($name -match ('(?:^| )(?:' + $categoryPatterns[$patternCategory] + ')(?:$| )')) { return $patternCategory }
    }
    return '09 - Autres raccourcis'
}

function Assert-SafeDirectory([string]$Root, [string]$Path, [switch]$Create) {
    $current = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    if ($current -ne $Root -and -not $current.StartsWith($Root + '\', [StringComparison]::OrdinalIgnoreCase)) { throw "Chemin hors du Bureau : $current" }
    while ($true) {
        if (Test-Path -LiteralPath $current) {
            $item = Get-Item -LiteralPath $current -Force
            if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Dossier ou lien invalide : $current" }
        }
        if ($current -eq $Root) { break }
        $current = [IO.Path]::GetDirectoryName($current)
    }
    if ($Create) { [void][IO.Directory]::CreateDirectory($Path) }
}

function Get-LocationForEntry($Entry) {
    $location = $locations | Where-Object Name -eq $Entry.Location
    if (-not $location) { throw 'Bureau inconnu.' }
    $source = [IO.Path]::GetFullPath($Entry.Source)
    $destination = [IO.Path]::GetFullPath($Entry.Destination)
    if ([IO.Path]::GetDirectoryName($source) -ne $location.Root -or
        -not $destination.StartsWith($location.Hub + '\', [StringComparison]::OrdinalIgnoreCase) -or
        [IO.Path]::GetExtension($source) -notin $extensions -or [IO.Path]::GetExtension($destination) -notin $extensions) {
        throw 'Chemins du raccourci invalides.'
    }
    Assert-SafeDirectory $location.Root ([IO.Path]::GetDirectoryName($destination))
    return $location
}

function Get-ShortcutDigest([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        $sha256 = [Security.Cryptography.SHA256]::Create()
        try { return [BitConverter]::ToString($sha256.ComputeHash($stream)).Replace('-', '') }
        finally { $sha256.Dispose() }
    } finally { $stream.Dispose() }
}

function Get-Plan {
    $entries = [Collections.Generic.List[object]]::new()
    foreach ($location in $selectedLocations) {
        Assert-SafeDirectory $location.Root $location.Hub
        foreach ($file in (Get-ChildItem -LiteralPath $location.Root -File -Force | Sort-Object Name)) {
            if (Test-ProtectedShortcut $file) { continue }
            $category = Get-ShortcutCategory $file
            $parent = Join-Path $location.Hub $category
            Assert-SafeDirectory $location.Root $parent
            $dest = Join-Path $parent $file.Name
            $number = 2
            while (Test-Path -LiteralPath $dest) { $dest = Join-Path $parent ('{0} ({1}){2}' -f $file.BaseName, $number, $file.Extension); $number++ }
            try { $digest = Get-ShortcutDigest $file.FullName }
            catch { Write-Warning "Raccourci inaccessible, conservé : $($file.Name)"; continue }
            $entries.Add([pscustomobject]@{
                Id = [Guid]::NewGuid().ToString('N')
                Location = $location.Name
                Category = $category
                Source = $file.FullName
                Destination = $dest
                Hash = $digest
            })
        }
    }
    return $entries.ToArray()
}

function Show-Plan($Plan) {
    Write-Host "`nRACCOURCIS À CLASSER : $(@($Plan).Count)" -ForegroundColor Cyan
    foreach ($group in ($Plan | Group-Object Location,Category | Sort-Object Name)) {
        Write-Host "`n$($group.Name)" -ForegroundColor Green
        foreach ($entry in $group.Group) { Write-Host "  $([IO.Path]::GetFileName($entry.Source))" }
    }
}

function Open-HistoryLock {
    Assert-SafeDirectory $personal $history -Create
    $lockPath = Join-Path $history 'verrou-raccourcis.lock'
    if (Test-Path -LiteralPath $lockPath) {
        $item = Get-Item -LiteralPath $lockPath -Force
        if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Verrou invalide.' }
    }
    return [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
}

function Write-Journal([string]$Path, [string]$Action, $Entry, [string]$Message = '') {
    $event = [ordered]@{ Time = (Get-Date).ToString('o'); Action = $Action; Id = $Entry.Id; Entry = $Entry; Message = $Message }
    [IO.File]::AppendAllText($Path, (($event | ConvertTo-Json -Depth 5 -Compress) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}

function Assert-Shortcut($Entry, [string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.PSIsContainer -or ($item.Attributes -band $protectedAttributes) -or (Get-ShortcutDigest $Path) -ne $Entry.Hash) { throw 'Raccourci modifié, protégé ou redirigé.' }
}

function Move-Shortcut($Entry, [switch]$Undo) {
    $location = Get-LocationForEntry $Entry
    $from = $Entry.Source
    $to = $Entry.Destination
    if ($Undo) { $from = $Entry.Destination; $to = $Entry.Source }
    Assert-Shortcut $Entry $from
    if (Test-Path -LiteralPath $to) { throw "Destination occupée : $to" }
    Assert-SafeDirectory $location.Root ([IO.Path]::GetDirectoryName($to)) -Create
    [IO.File]::Move($from, $to)
}

function Get-UndoBatch([string[]]$LocationNames = $selectedLocationNames) {
    if (-not (Test-Path -LiteralPath $history)) { return $null }
    Assert-SafeDirectory $personal $history
    foreach ($file in (Get-ChildItem -LiteralPath $history -File -Filter 'Raccourcis_*.jsonl' | Sort-Object Name -Descending)) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $ordered = [Collections.Generic.List[object]]::new()
        $states = @{}
        foreach ($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)) {
            if (-not $line.Trim()) { continue }
            try { $event = $line | ConvertFrom-Json -ErrorAction Stop }
            catch { Write-Warning "Entrée illisible : $($file.Name)"; continue }
            switch ($event.Action) {
                'Prepared' { $ordered.Add($event.Entry); $states[$event.Id] = 'Prepared' }
                'Moved' { $states[$event.Id] = 'Moved' }
                'Failed' { $states[$event.Id] = 'Failed' }
                'Undone' { $states[$event.Id] = 'Undone' }
            }
        }
        $entries = [Collections.Generic.List[object]]::new()
        foreach ($entry in $ordered) {
            if ($entry.Location -notin $LocationNames) { continue }
            if ($states[$entry.Id] -eq 'Moved') { $entries.Add($entry) }
            elseif ($states[$entry.Id] -eq 'Prepared') {
                try {
                    $null = Get-LocationForEntry $entry
                    if (-not (Test-Path -LiteralPath $entry.Source) -and (Test-Path -LiteralPath $entry.Destination)) {
                        Assert-Shortcut $entry $entry.Destination
                        $entries.Add($entry)
                    }
                } catch { Write-Warning "Vérification manuelle requise : $($entry.Source)" }
            }
        }
        if ($entries.Count) { return [pscustomobject]@{ Journal = $file.FullName; Entries = $entries.ToArray() } }
    }
    return $null
}

if ($Mode -eq 'Preview') { Show-Plan @(Get-Plan); exit 0 }
if ($Mode -eq 'Check') {
    if (@(Get-Plan).Count) { exit 0 }
    exit 2
}
if ($Mode -eq 'CheckUndo') {
    if (-not $selectedLocations.Count) { exit 2 }
    $batch = if ($LatestBatchOnly) { Get-UndoBatch $historyLocationNames } else { Get-UndoBatch }
    if ($batch -and @($batch.Entries | Where-Object { $_.Location -in $selectedLocationNames }).Count) { exit 0 }
    exit 2
}
if (-not $selectedLocations.Count) { Write-Host 'Aucun Bureau sélectionné.'; exit 0 }

$lock = Open-HistoryLock
$failed = 0
$done = 0
try {
    if ($Mode -eq 'Apply') {
        $plan = @(Get-Plan)
        Show-Plan $plan
        if ($plan.Count) {
            $journal = Join-Path $history ('Raccourcis_{0}_{1}.jsonl' -f (Get-Date -Format 'yyyyMMdd_HHmmss_fff'), [Guid]::NewGuid().ToString('N'))
            foreach ($entry in $plan) {
                Write-Journal $journal 'Prepared' $entry
                try { Move-Shortcut $entry }
                catch { $failed++; Write-Journal $journal 'Failed' $entry $_.Exception.Message; Write-Warning "$($entry.Source) : $($_.Exception.Message)"; continue }
                Write-Journal $journal 'Moved' $entry
                Assert-Shortcut $entry $entry.Destination
                $done++
            }
            Write-Host "Historique : $journal"
        }
    } else {
        $batch = Get-UndoBatch
        if ($batch) {
            for ($i = $batch.Entries.Count - 1; $i -ge 0; $i--) {
                $entry = $batch.Entries[$i]
                try { Move-Shortcut $entry -Undo }
                catch { $failed++; Write-Journal $batch.Journal 'UndoBlocked' $entry $_.Exception.Message; Write-Warning "$($entry.Source) : $($_.Exception.Message)"; continue }
                Write-Journal $batch.Journal 'Undone' $entry
                $done++
            }
        }
    }
    Write-Host "`nTERMINÉ : $done déplacement(s), $failed échec(s)." -ForegroundColor Green
} finally { $lock.Dispose() }
if ($failed) { exit 1 }
exit 0
