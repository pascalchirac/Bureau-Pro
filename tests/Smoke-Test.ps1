#requires -Version 5.1
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$core = Join-Path $repo 'payload\Ranger_Bureau.ps1'
$engine = Join-Path ([Environment]::GetFolderPath('System')) 'WindowsPowerShell\v1.0\powershell.exe'

foreach ($script in (Get-ChildItem -LiteralPath (Join-Path $repo 'payload') -Filter '*.ps1' -File)) {
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$tokens, [ref]$parseErrors)
    if ($parseErrors.Count) { throw "Invalid PowerShell syntax: $($script.Name)" }
}

$fixtureParent = (Get-Item -LiteralPath $PSScriptRoot).FullName.TrimEnd('\')
$fixture = Join-Path $fixtureParent ('.smoke-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($fixture)
$desktop = Join-Path $fixture 'Desktop'
[void][IO.Directory]::CreateDirectory($desktop)

function Invoke-TestCore([string]$Mode, [string[]]$Options = @()) {
    & $engine -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File $core -DesktopPath $desktop -PersonalOnly -OutputUtf8 -Mode $Mode @Options
    if ($LASTEXITCODE -ne 0) { throw "Bureau Pro failed in mode $Mode" }
}

function Assert-File([string]$Path, [string]$ExpectedContent) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing file: $Path" }
    if ([IO.File]::ReadAllText($Path) -cne $ExpectedContent) { throw "Unexpected file contents: $Path" }
}

try {
    $document = Join-Path $desktop 'CV-example.pdf'
    $shortcut = Join-Path $desktop 'Chrome.lnk'
    $protected = Join-Path $desktop 'credentials.json'
    [IO.File]::WriteAllText($document, 'document fixture')
    [IO.File]::WriteAllText($shortcut, 'shortcut fixture')
    [IO.File]::WriteAllText($protected, 'protected fixture')

    $hub = Join-Path $desktop 'Bureau - Classement'
    $apps = Join-Path $desktop 'Applications'
    Invoke-TestCore 'Preview' @('-IncludeFolders', '-IncludeShortcuts')
    if ((Test-Path -LiteralPath $hub) -or (Test-Path -LiteralPath $apps)) { throw 'Preview wrote to the fixture' }
    Assert-File $document 'document fixture'
    Assert-File $shortcut 'shortcut fixture'

    Invoke-TestCore 'Apply' @('-IncludeFolders', '-IncludeShortcuts')
    if ((Test-Path -LiteralPath $document) -or (Test-Path -LiteralPath $shortcut)) { throw 'Eligible files were not moved' }
    Assert-File $protected 'protected fixture'
    $sortedDocument = @(Get-ChildItem -LiteralPath $hub -Recurse -File -Filter 'CV-example.pdf')
    $sortedShortcut = @(Get-ChildItem -LiteralPath $apps -Recurse -File -Filter 'Chrome.lnk')
    if ($sortedDocument.Count -ne 1 -or $sortedShortcut.Count -ne 1) { throw 'Expected one sorted document and shortcut' }
    Assert-File $sortedDocument[0].FullName 'document fixture'
    Assert-File $sortedShortcut[0].FullName 'shortcut fixture'

    Invoke-TestCore 'UndoShortcuts'
    Invoke-TestCore 'Undo'
    Assert-File $document 'document fixture'
    Assert-File $shortcut 'shortcut fixture'
    Assert-File $protected 'protected fixture'
    Write-Host 'Isolated preview, classification, protection and restoration passed.'
} finally {
    $checked = (Get-Item -LiteralPath $fixture).FullName
    if ([IO.Path]::GetDirectoryName($checked) -ne $fixtureParent -or [IO.Path]::GetFileName($checked) -notmatch '^\.smoke-[0-9a-f]{32}$') {
        throw 'Unexpected smoke-test directory; refusing cleanup.'
    }
    Remove-Item -LiteralPath $checked -Recurse -Force
}
