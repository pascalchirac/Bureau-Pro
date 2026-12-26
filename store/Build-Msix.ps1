# SPDX-License-Identifier: GPL-3.0-only
# Copyright (c) 2026 EPEY Pascal Chirac
[CmdletBinding(DefaultParameterSetName = 'Development')]
param(
    [Parameter(ParameterSetName = 'Development')]
    [switch] $Development,

    [Parameter(Mandatory, ParameterSetName = 'Store')]
    [ValidatePattern('^[A-Za-z0-9.-]{3,50}$')]
    [string] $PackageName,

    [Parameter(Mandatory, ParameterSetName = 'Store')]
    [ValidatePattern('^CN=.+$')]
    [string] $Publisher,

    [Parameter(Mandatory, ParameterSetName = 'Store')]
    [ValidateNotNullOrEmpty()]
    [string] $PublisherDisplayName,

    [Parameter(Mandatory, ParameterSetName = 'Store')]
    [ValidateNotNullOrEmpty()]
    [string] $DisplayName,

    [ValidatePattern('^\d{1,5}\.\d{1,5}\.\d{1,5}\.0$')]
    [string] $Version = '1.0.0.0',

    [string] $MakeAppxPath,

    [string] $OutputDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Resize-Logo {
    param([Drawing.Image] $Logo, [string] $Path, [int] $Size)

    $bitmap = [Drawing.Bitmap]::new($Size, $Size, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $graphics = [Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.Clear([Drawing.Color]::Transparent)
            $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $graphics.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
            $graphics.DrawImage($Logo, 0, 0, $Size, $Size)
        } finally {
            $graphics.Dispose()
        }
        $bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $bitmap.Dispose()
    }
}

$packageVersion = [version] $Version
$versionParts = @($packageVersion.Major, $packageVersion.Minor, $packageVersion.Build)
if ($packageVersion.Major -eq 0 -or ($versionParts | Where-Object { $_ -gt 65535 })) {
    throw 'Use an MSIX version with a nonzero major version and fields between 0 and 65535.'
}

$isDevelopment = $PSCmdlet.ParameterSetName -eq 'Development'
if ($isDevelopment) {
    $PackageName = 'BureauPro.Development'
    $Publisher = 'CN=Bureau Pro Development'
    $PublisherDisplayName = 'Bureau Pro Development'
    $DisplayName = 'Bureau Pro (test)'
} elseif ($PackageName -eq 'BureauPro.Development' -or $Publisher -eq 'CN=Bureau Pro Development') {
    throw 'Supply the production identity exactly as shown in Partner Center.'
}

if (-not $MakeAppxPath) {
    $sdkRoots = @((Join-Path $PSScriptRoot 'tools'))
    if (${env:ProgramFiles(x86)}) {
        $sdkRoots += Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'
    }
    $makeAppx = Get-ChildItem -LiteralPath $sdkRoots -Filter 'makeappx.exe' -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -eq 'x64' } |
        Sort-Object { [version] $_.Directory.Parent.Name } -Descending |
        Select-Object -First 1
    if (-not $makeAppx) {
        throw 'Install Windows SDK Build Tools or pass -MakeAppxPath to the SDK x64 makeappx.exe.'
    }
    $MakeAppxPath = $makeAppx.FullName
}
$MakeAppxPath = (Resolve-Path -LiteralPath $MakeAppxPath).ProviderPath

$csc = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) {
    throw 'The 64-bit .NET Framework compiler is required.'
}

$repo = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath (Join-Path $repo 'LICENSE') -PathType Leaf)) {
    $repo = Join-Path $repo 'Public-Repository'
}
$source = Join-Path $PSScriptRoot 'src'
$brand = Join-Path $repo 'payload'
$logoPath = Join-Path $brand 'BureauPro.png'
$iconPath = Join-Path $brand 'BureauPro.ico'
$appManifest = Join-Path $source 'BureauPro.manifest'

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not $OutputDirectory) { $OutputDirectory = Join-Path $PSScriptRoot 'dist' }
$outPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$out = [IO.Directory]::CreateDirectory($outPath).FullName
$suffix = if ($isDevelopment) { 'development' } else { 'store-submission' }
$name = 'BureauPro-{0}-x64-{1}.msix' -f $packageVersion.ToString(3), $suffix
$package = Join-Path $out $name
$checksum = Join-Path $out ($name + '.sha256')
$stage = Join-Path $out ('.package-' + [Guid]::NewGuid().ToString('N'))
[void] [IO.Directory]::CreateDirectory($stage)

try {
    $layout = Join-Path $stage 'layout'
    $assets = Join-Path $layout 'Assets'
    [void] [IO.Directory]::CreateDirectory($assets)
    Copy-Item -LiteralPath $iconPath, $logoPath -Destination $assets
    Copy-Item -LiteralPath (Join-Path $repo 'LICENSE') -Destination (Join-Path $layout 'LICENSE.txt')
    Copy-Item -LiteralPath (Join-Path $source 'BureauPro.exe.config') -Destination $layout

    $logo = [Drawing.Image]::FromFile($logoPath)
    try {
        Resize-Logo -Logo $logo -Path (Join-Path $assets 'StoreLogo.png') -Size 50
        Resize-Logo -Logo $logo -Path (Join-Path $assets 'Square44x44Logo.png') -Size 44
        Resize-Logo -Logo $logo -Path (Join-Path $assets 'Square150x150Logo.png') -Size 150
    } finally {
        $logo.Dispose()
    }

    $versionSource = Join-Path $stage 'VersionInfo.cs'
    @"
using System.Reflection;
[assembly: AssemblyTitle("Bureau Pro")]
[assembly: AssemblyDescription("Personal Windows desktop organizer")]
[assembly: AssemblyProduct("Bureau Pro")]
[assembly: AssemblyCompany("EPEY Pascal Chirac")]
[assembly: AssemblyCopyright("Copyright 2026 EPEY Pascal Chirac")]
[assembly: AssemblyVersion("$packageVersion")]
[assembly: AssemblyFileVersion("$packageVersion")]
"@ | Set-Content -LiteralPath $versionSource -Encoding ASCII

    $executable = Join-Path $layout 'BureauPro.exe'
    $compileArgs = @(
        '/nologo', '/target:winexe', '/platform:x64', '/langversion:5', '/optimize+', '/codepage:65001',
        '/r:System.Drawing.dll', '/r:System.Windows.Forms.dll', '/r:System.Runtime.Serialization.dll',
        "/out:$executable", "/win32icon:$iconPath", "/win32manifest:$appManifest",
        (Join-Path $source 'BureauPro.cs'), (Join-Path $source 'Organizer.cs'), $versionSource
    )
    & $csc @compileArgs
    if ($LASTEXITCODE -ne 0) { throw 'Bureau Pro compilation failed.' }

    $manifest = [xml] (Get-Content -LiteralPath (Join-Path $source 'AppxManifest.xml') -Encoding UTF8 -Raw)
    $namespaces = [Xml.XmlNamespaceManager]::new($manifest.NameTable)
    $namespaces.AddNamespace('appx', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
    $namespaces.AddNamespace('uap', 'http://schemas.microsoft.com/appx/manifest/uap/windows10')
    $identity = $manifest.SelectSingleNode('/appx:Package/appx:Identity', $namespaces)
    $identity.SetAttribute('Name', $PackageName)
    $identity.SetAttribute('Publisher', $Publisher)
    $identity.SetAttribute('Version', $packageVersion.ToString())
    $manifest.SelectSingleNode('/appx:Package/appx:Properties/appx:DisplayName', $namespaces).InnerText = $DisplayName
    $manifest.SelectSingleNode('/appx:Package/appx:Properties/appx:PublisherDisplayName', $namespaces).InnerText = $PublisherDisplayName
    $manifest.SelectSingleNode('//uap:VisualElements', $namespaces).SetAttribute('DisplayName', $DisplayName)
    $manifest.Save((Join-Path $layout 'AppxManifest.xml'))

    $stagedPackage = Join-Path $stage $name
    & $MakeAppxPath pack /d $layout /p $stagedPackage /h SHA256
    if ($LASTEXITCODE -ne 0) { throw 'Windows SDK package validation failed.' }

    $archive = [IO.Compression.ZipFile]::OpenRead($stagedPackage)
    try {
        foreach ($required in @('AppxManifest.xml', 'AppxBlockMap.xml', 'BureauPro.exe', 'LICENSE.txt')) {
            if (-not $archive.GetEntry($required)) { throw "Package is missing $required." }
        }
        if ($archive.GetEntry('AppxSignature.p7x')) { throw 'Expected an unsigned package.' }
    } finally {
        $archive.Dispose()
    }

    $hash = (Get-FileHash -LiteralPath $stagedPackage -Algorithm SHA256).Hash
    Move-Item -LiteralPath $stagedPackage -Destination $package -Force
    "$hash  $name" | Set-Content -LiteralPath $checksum -Encoding ASCII
    Write-Output $package, $checksum
} finally {
    $resolvedStage = (Resolve-Path -LiteralPath $stage).ProviderPath
    if ((Split-Path -Parent $resolvedStage) -ne $out -or (Split-Path -Leaf $resolvedStage) -notmatch '^\.package-[0-9a-f]{32}$') {
        throw 'Unexpected staging directory. Automatic cleanup aborted.'
    }
    Remove-Item -LiteralPath $resolvedStage -Recurse -Force
}
