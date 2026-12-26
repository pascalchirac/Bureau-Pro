#requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-only
[CmdletBinding()]
param([string]$LegacyPayload)

$ErrorActionPreference = 'Stop'
$sourcePath = Join-Path $PSScriptRoot '..\src\Organizer.cs'
if ($PSVersionTable.PSEdition -eq 'Desktop') {
    Add-Type -Path $sourcePath -ReferencedAssemblies 'System.dll', 'System.Core.dll', 'System.Runtime.Serialization.dll', 'System.Xml.dll'
} else {
    Add-Type -Path $sourcePath
}

function Assert-That([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function New-FixtureFile([string]$Path, [string]$Content = 'Bureau Pro fixture') {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path, $Content)
}

function New-FixtureOrganizer([string]$Name) {
    $desktop = Join-Path $fixtureRoot $Name
    [void][IO.Directory]::CreateDirectory($desktop)
    return [BureauPro.Store.Organizer]::new($desktop)
}

$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
$fixtureRoot = Join-Path $tempRoot ('bureau-pro-tests-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixtureRoot)
$all = [BureauPro.Store.SortOptions]::new()
$all.Files = $true
$all.Folders = $true
$all.Shortcuts = $true
$onlyFiles = [BureauPro.Store.SortOptions]::new()
$onlyFiles.Files = $true

try {
    $organizer = New-FixtureOrganizer 'Classement'
    $desktop = $organizer.DesktopPath
    $original = Join-Path $desktop 'Agenda.txt'
    $notes = Join-Path $organizer.HubPath '06 - Documents et bureautique\Notes'
    New-FixtureFile $original 'Nouveau contenu'
    New-FixtureFile (Join-Path $notes 'Agenda.txt') 'Ancien contenu'
    foreach ($number in 2..9) { New-FixtureFile (Join-Path $notes "Agenda ($number).txt") }
    New-FixtureFile (Join-Path $desktop 'CV Démo.pdf')
    New-FixtureFile (Join-Path $desktop 'Firefox.lnk')
    New-FixtureFile (Join-Path $desktop 'Ce PC.lnk')
    New-FixtureFile (Join-Path $desktop 'Images\Exemple.jpg')
    New-FixtureFile (Join-Path $desktop 'Projet actif\.git\HEAD')
    New-FixtureFile (Join-Path $desktop 'credentials.json')
    New-FixtureFile (Join-Path $desktop 'archive.inconnue')
    $hiddenPath = Join-Path $desktop 'Notes cachées.txt'
    New-FixtureFile $hiddenPath
    [IO.File]::SetAttributes($hiddenPath, [IO.FileAttributes]::Hidden)

    $plan = $organizer.Preview($all)
    Assert-That ($plan.Moves.Count -eq 4) 'Expected exactly four classified items.'
    Assert-That (-not (Test-Path -LiteralPath $organizer.HistoryPath)) 'Preview created history.'
    Assert-That (-not (Test-Path -LiteralPath $organizer.ApplicationsPath)) 'Preview created Applications.'
    Assert-That (Test-Path -LiteralPath $original) 'Preview moved an item.'
    $agenda = $plan.Moves | Where-Object Source -eq $original
    Assert-That ([IO.Path]::GetFileName($agenda.Destination) -eq 'Agenda (10).txt') 'Expected deterministic numbered destination.'
    Assert-That (($plan.Moves | Where-Object IsShortcut).Category -eq '01 - Navigateurs et Web') 'Shortcut category is incorrect.'
    Assert-That ($organizer.Preview($onlyFiles).Moves.Count -eq 2) 'Disabled folders and shortcuts entered the plan.'

    $result = $organizer.Apply($plan)
    Assert-That ($result.Moved -eq 4 -and $result.Failed -eq 0) ($result.Describe())
    Assert-That ([IO.File]::ReadAllText((Join-Path $notes 'Agenda.txt')) -eq 'Ancien contenu') 'Existing file was overwritten.'
    Assert-That ([IO.File]::ReadAllText($agenda.Destination) -eq 'Nouveau contenu') 'Moved content changed.'
    Assert-That ((Test-Path -LiteralPath $hiddenPath) -and (Test-Path -LiteralPath (Join-Path $desktop 'Projet actif\.git\HEAD'))) 'Protected item moved.'
    Assert-That ((Test-Path -LiteralPath (Join-Path $desktop 'Ce PC.lnk')) -and (Test-Path -LiteralPath (Join-Path $desktop 'credentials.json'))) 'System shortcut or sensitive file moved.'

    New-FixtureFile $original 'Bloque la restauration'
    $undo = $organizer.Undo($false)
    Assert-That ($undo.Moved -eq 2 -and $undo.Failed -eq 1) ($undo.Describe())
    Assert-That ((Test-Path -LiteralPath $agenda.Destination) -and [IO.File]::ReadAllText($original) -eq 'Bloque la restauration') 'Undo overwrote an occupied destination.'
    [IO.File]::Delete($original)
    Assert-That ($organizer.Undo($false).Moved -eq 1) 'Blocked undo could not be retried.'
    Assert-That ([IO.File]::ReadAllText($original) -eq 'Nouveau contenu') 'Retried undo restored the wrong content.'
    Assert-That ($organizer.Undo($false).Moved -eq 0) 'Exhausted undo reported an extra restoration.'
    Assert-That (-not (Test-Path -LiteralPath (Join-Path $desktop 'Firefox.lnk'))) 'File undo restored a shortcut.'
    Assert-That ($organizer.Undo($true).Moved -eq 1) 'Shortcut undo failed.'
    Write-Output 'PASS: classification, read-only preview, duplicates and independent retryable undo'

    $organizer = New-FixtureOrganizer 'Changements'
    $first = Join-Path $organizer.DesktopPath 'Agenda.txt'
    $second = Join-Path $organizer.DesktopPath 'Notes.txt'
    New-FixtureFile $first
    New-FixtureFile $second
    $plan = $organizer.Preview($onlyFiles)
    New-FixtureFile $first 'Fichier modifié entre aperçu et application'
    $blockedDestination = ($plan.Moves | Where-Object Source -eq $second).Destination
    New-FixtureFile $blockedDestination 'Créé après la prévisualisation'
    $result = $organizer.Apply($plan)
    Assert-That ($result.Moved -eq 0 -and $result.Failed -eq 2) ($result.Describe())
    Assert-That ((Test-Path -LiteralPath $first) -and (Test-Path -LiteralPath $second)) 'A stale plan moved a file.'
    Assert-That ([IO.File]::ReadAllText($blockedDestination) -eq 'Créé après la prévisualisation') 'A stale plan overwrote the destination.'
    Write-Output 'PASS: stale preview protects modified sources and newly occupied destinations'

    $organizer = New-FixtureOrganizer 'Reprise'
    $source = Join-Path $organizer.DesktopPath 'Agenda.txt'
    New-FixtureFile $source
    $plan = $organizer.Preview($onlyFiles)
    Assert-That ($organizer.Apply($plan).Moved -eq 1) 'Could not prepare interrupted move fixture.'
    $journal = Get-ChildItem -LiteralPath $organizer.HistoryPath -Filter 'Rangement_*.jsonl' -File
    $preparedLine = [IO.File]::ReadAllLines($journal.FullName)[0]
    [IO.File]::WriteAllText($journal.FullName, $preparedLine + "`n{" )
    Assert-That ($organizer.Undo($false).Moved -eq 1) 'Undo did not recover a move interrupted before the completion record.'
    Assert-That (Test-Path -LiteralPath $source) 'Recovery did not restore the source.'
    Assert-That ($organizer.Undo($false).Moved -eq 0) 'Recovered move was offered again.'
    Write-Output 'PASS: interrupted move and truncated journal recovery'

    $organizer = New-FixtureOrganizer 'Périmètre'
    $source = Join-Path $organizer.DesktopPath 'Agenda.txt'
    $outside = Join-Path $fixtureRoot 'Hors Bureau'
    [void][IO.Directory]::CreateDirectory($outside)
    New-FixtureFile $source
    $plan = $organizer.Preview($onlyFiles)
    $plan.Moves[0].Destination = Join-Path $outside 'Agenda.txt'
    Assert-That ($organizer.Apply($plan).Failed -eq 1) 'External destination was accepted.'
    Assert-That (-not (Test-Path -LiteralPath $plan.Moves[0].Destination)) 'A file was written outside the desktop.'

    $notes = Join-Path $organizer.HubPath '06 - Documents et bureautique\Notes'
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($notes))
    $hasJunction = $false
    try {
        [void](New-Item -ItemType Junction -Path $notes -Target $outside)
        $hasJunction = $true
    }
    catch {
        if ($_.FullyQualifiedErrorId -notlike 'NewItemCreateIOError*') { throw }
        Write-Output 'SKIP: junction creation unavailable. Testing blocked destination with a regular file.'
        New-FixtureFile $notes
    }
    try {
        Assert-That ($organizer.Preview($onlyFiles).Moves.Count -eq 0) 'Invalid destination parent was accepted.'
        Assert-That (Test-Path -LiteralPath $source) 'Protected source is missing.'
    }
    finally {
        if ($hasJunction) {
            # Delete the fixture junction itself, without traversing its target.
            [IO.Directory]::Delete($notes)
        } else {
            [IO.File]::Delete($notes)
        }
    }
    Assert-That (Test-Path -LiteralPath $outside) 'The external directory was touched.'
    Write-Output 'PASS: outside paths and invalid destination parents rejected'

    if ($LegacyPayload) {
        $organizer = New-FixtureOrganizer 'Ancien historique'
        $personal = $organizer.DesktopPath
        $common = Join-Path $fixtureRoot 'Autre Bureau'
        New-FixtureFile (Join-Path $personal 'Agenda.txt')
        New-FixtureFile (Join-Path $personal 'Firefox.lnk')
        New-FixtureFile (Join-Path $common 'Chrome.lnk')
        & (Join-Path $LegacyPayload 'Ranger_Bureau.ps1') -Mode Apply -DesktopPath $personal -PersonalOnly
        & (Join-Path $LegacyPayload 'Ranger_Raccourcis.ps1') -Mode Apply -Scope Both -PersonalDesktop $personal -CommonDesktop $common
        Assert-That ($organizer.Undo($false).Moved -eq 1) 'Could not restore file from MSI journal.'
        Assert-That ($organizer.Undo($true).Moved -eq 1) 'Could not restore personal shortcut from MSI journal.'
        Assert-That (-not (Test-Path -LiteralPath (Join-Path $common 'Chrome.lnk'))) 'The editor restored a shared shortcut.'
        Write-Output 'PASS: existing MSI journals honored for personal items only'
    }
}
finally {
    $resolved = (Resolve-Path -LiteralPath $fixtureRoot).Path
    if ([IO.Path]::GetDirectoryName($resolved) -eq $tempRoot -and (Split-Path -Leaf $resolved) -match '^bureau-pro-tests-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
