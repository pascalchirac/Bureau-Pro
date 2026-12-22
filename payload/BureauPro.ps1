#requires -Version 5.1
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (c) 2026 EPEY Pascal Chirac
[CmdletBinding()]
param(
    [string]$DesktopPath = [Environment]::GetFolderPath('DesktopDirectory')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
[Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)

$desktop = (Get-Item -LiteralPath $DesktopPath -Force).FullName
$commonDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
$coreScript = Join-Path $PSScriptRoot 'Ranger_Bureau.ps1'
$iconPath = Join-Path $PSScriptRoot 'BureauPro.ico'
$logoPath = Join-Path $PSScriptRoot 'BureauPro.png'
$licensePath = Join-Path $PSScriptRoot 'LICENSE.txt'
if (-not (Test-Path -LiteralPath $licensePath -PathType Leaf)) { $licensePath = Join-Path (Split-Path -Parent $PSScriptRoot) 'LICENSE' }
$hub = Join-Path $desktop 'Bureau - Classement'
$applications = Join-Path $desktop 'Applications'
$sharedApplications = Join-Path $commonDesktop 'Applications communes'
$history = Join-Path $hub '00 - Historique'
$engine = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

$ink = [Drawing.ColorTranslator]::FromHtml('#14242B')
$muted = [Drawing.ColorTranslator]::FromHtml('#57696A')
$surface = [Drawing.ColorTranslator]::FromHtml('#F2F5F3')
$white = [Drawing.Color]::White
$accent = [Drawing.ColorTranslator]::FromHtml('#C4F34E')
$line = [Drawing.ColorTranslator]::FromHtml('#D6E0DD')
$font = [Drawing.Font]::new('Segoe UI', 10)
$fontSmall = [Drawing.Font]::new('Segoe UI', 9)
$fontSection = [Drawing.Font]::new('Segoe UI', 9, [Drawing.FontStyle]::Bold)
$fontTitle = [Drawing.Font]::new('Segoe UI', 25, [Drawing.FontStyle]::Bold)
$fontHeadline = [Drawing.Font]::new('Segoe UI', 13, [Drawing.FontStyle]::Bold)

$form = [Windows.Forms.Form]::new()
$form.Text = 'Bureau Pro | EPC'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = [Drawing.Size]::new(980, 690)
$form.MinimumSize = [Drawing.Size]::new(850, 650)
$form.AutoScaleMode = 'Dpi'
$form.Font = $font
$form.BackColor = $surface
if (Test-Path -LiteralPath $iconPath) { $form.Icon = [Drawing.Icon]::new($iconPath, [Drawing.Size]::new(48, 48)) }

$header = [Windows.Forms.Panel]::new()
$header.Dock = 'Top'
$header.Height = 90
$header.BackColor = $ink
$logo = [Windows.Forms.PictureBox]::new()
$logo.Location = [Drawing.Point]::new(22, 18)
$logo.Size = [Drawing.Size]::new(54, 54)
$logo.SizeMode = 'Zoom'
if (Test-Path -LiteralPath $logoPath) { $logo.Image = [Drawing.Image]::FromFile($logoPath) }
$header.Controls.Add($logo)
$title = [Windows.Forms.Label]::new()
$title.Text = 'Bureau Pro'
$title.Font = $fontTitle
$title.ForeColor = $white
$title.AutoSize = $true
$title.Location = [Drawing.Point]::new(89, 9)
$header.Controls.Add($title)
$author = [Windows.Forms.Label]::new()
$author.Text = 'EPEY Pascal Chirac  |  Organisation du Bureau Windows'
$author.ForeColor = [Drawing.ColorTranslator]::FromHtml('#D5E6DE')
$author.Font = $fontSmall
$author.AutoSize = $true
$author.Location = [Drawing.Point]::new(93, 55)
$header.Controls.Add($author)
$version = [Windows.Forms.Label]::new()
$version.Text = 'v1.0.0  ·  Gratuit'
$version.ForeColor = $accent
$version.Font = $fontSection
$version.TextAlign = 'MiddleRight'
$version.Dock = 'Right'
$version.Width = 185
$version.Padding = [Windows.Forms.Padding]::new(0, 0, 24, 0)
$header.Controls.Add($version)

$footer = [Windows.Forms.Panel]::new()
$footer.Dock = 'Bottom'
$footer.Height = 34
$footer.BackColor = $ink
$status = [Windows.Forms.Label]::new()
$status.Text = 'Prêt  •  Choisissez vos options et lancez un aperçu.'
$status.ForeColor = $white
$status.Font = $fontSmall
$status.Dock = 'Fill'
$status.Padding = [Windows.Forms.Padding]::new(18, 0, 0, 0)
$status.TextAlign = 'MiddleLeft'
$footer.Controls.Add($status)

$body = [Windows.Forms.TableLayoutPanel]::new()
$body.Dock = 'Fill'
$body.BackColor = $surface
$body.Padding = [Windows.Forms.Padding]::new(18, 16, 18, 16)
$body.ColumnCount = 2
$body.RowCount = 1
[void]$body.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Absolute', 302))
[void]$body.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent', 100))
[void]$body.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent', 100))

$optionsPanel = [Windows.Forms.FlowLayoutPanel]::new()
$optionsPanel.FlowDirection = 'TopDown'
$optionsPanel.WrapContents = $false
$optionsPanel.AutoScroll = $true
$optionsPanel.Dock = 'Fill'
$optionsPanel.BackColor = $white
$optionsPanel.Padding = [Windows.Forms.Padding]::new(13, 10, 12, 6)
$optionsPanel.Margin = [Windows.Forms.Padding]::new(0, 0, 10, 0)
$body.Controls.Add($optionsPanel, 0, 0)

function Add-SectionLabel([string]$Text) {
    $label = [Windows.Forms.Label]::new()
    $label.Text = $Text
    $label.Font = $fontSection
    $label.ForeColor = $muted
    $label.TextAlign = 'MiddleLeft'
    $label.Size = [Drawing.Size]::new(255, 23)
    $label.Margin = [Windows.Forms.Padding]::new(1, 5, 1, 0)
    $optionsPanel.Controls.Add($label)
}

function Add-Choice([string]$Text, [bool]$Checked, [string]$Tip = '') {
    $control = [Windows.Forms.CheckBox]::new()
    $control.Text = $Text
    $control.Checked = $Checked
    $control.Font = $fontSmall
    $control.ForeColor = $ink
    $control.Size = [Drawing.Size]::new(256, 29)
    $control.Margin = [Windows.Forms.Padding]::new(1, 0, 1, 0)
    if ($Tip) { $tooltips.SetToolTip($control, $Tip) }
    $optionsPanel.Controls.Add($control)
    return $control
}

function Add-ActionButton([string]$Text, [string]$Style = 'Secondary') {
    $button = [Windows.Forms.Button]::new()
    $button.Text = $Text
    $button.Font = $fontSmall
    $button.Size = [Drawing.Size]::new(258, 32)
    $button.Margin = [Windows.Forms.Padding]::new(1, 3, 1, 1)
    $button.FlatStyle = 'Flat'
    $button.FlatAppearance.BorderSize = 1
    $button.FlatAppearance.BorderColor = $line
    $button.ForeColor = $ink
    $button.BackColor = $white
    if ($Style -eq 'Preview') {
        $button.BackColor = $ink
        $button.ForeColor = $white
        $button.FlatAppearance.BorderColor = $ink
        $button.Size = [Drawing.Size]::new(258, 37)
    } elseif ($Style -eq 'Primary') {
        $button.BackColor = $accent
        $button.FlatAppearance.BorderColor = $ink
        $button.Font = $fontSection
        $button.Size = [Drawing.Size]::new(258, 37)
    }
    $optionsPanel.Controls.Add($button)
    return $button
}

$tooltips = [Windows.Forms.ToolTip]::new()
Add-SectionLabel 'ÉLÉMENTS À RANGER'
$filesChoice = Add-Choice 'Fichiers et documents' $true
$foldersChoice = Add-Choice 'Dossiers existants reconnus' $true 'Les dossiers sont déplacés en gardant leurs fichiers et leur structure.'
$shortcutsChoice = Add-Choice 'Raccourcis des applications' $true
$commonChoice = Add-Choice 'Inclure le Bureau commun' $false 'Les raccourcis partagés avec les autres comptes peuvent nécessiter une autorisation administrateur Windows.'
$previewButton = Add-ActionButton 'Prévisualiser le rangement' 'Preview'
$applyButton = Add-ActionButton 'Ranger le Bureau' 'Primary'
Add-SectionLabel 'RESTAURATION'
$undoFilesButton = Add-ActionButton 'Annuler fichiers et dossiers'
$undoShortcutsButton = Add-ActionButton 'Annuler les raccourcis'
Add-SectionLabel 'ACCÈS RAPIDE'
$openFilesButton = Add-ActionButton 'Ouvrir le classement'
$openAppsButton = Add-ActionButton 'Ouvrir les applications'
$openHistoryButton = Add-ActionButton "Voir l'historique"
$portfolioLink = [Windows.Forms.LinkLabel]::new()
$portfolioLink.Text = "Portfolio de l'auteur"
$portfolioLink.LinkColor = $muted
$portfolioLink.ActiveLinkColor = $ink
$portfolioLink.Font = $fontSmall
$portfolioLink.Size = [Drawing.Size]::new(258, 23)
$portfolioLink.Margin = [Windows.Forms.Padding]::new(1, 5, 1, 0)
$portfolioLink.TextAlign = 'MiddleCenter'
$optionsPanel.Controls.Add($portfolioLink)
$licenseLink = [Windows.Forms.LinkLabel]::new()
$licenseLink.Text = 'Licence GPLv3 — sans garantie'
$licenseLink.LinkColor = $muted
$licenseLink.ActiveLinkColor = $ink
$licenseLink.Font = $fontSmall
$licenseLink.Size = [Drawing.Size]::new(258, 23)
$licenseLink.Margin = [Windows.Forms.Padding]::new(1, 0, 1, 0)
$licenseLink.TextAlign = 'MiddleCenter'
$optionsPanel.Controls.Add($licenseLink)

$resultsCard = [Windows.Forms.Panel]::new()
$resultsCard.Dock = 'Fill'
$resultsCard.BackColor = $white
$resultsCard.Padding = [Windows.Forms.Padding]::new(15)
$resultsCard.Margin = [Windows.Forms.Padding]::new(0)
$body.Controls.Add($resultsCard, 1, 0)
$resultsHeading = [Windows.Forms.Label]::new()
$resultsHeading.Text = 'Aperçu et résultat'
$resultsHeading.Font = $fontHeadline
$resultsHeading.ForeColor = $ink
$resultsHeading.Dock = 'Top'
$resultsHeading.Height = 35
$resultsHeading.TextAlign = 'MiddleLeft'
$resultsHint = [Windows.Forms.Label]::new()
$resultsHint.Text = 'Vérifiez les destinations avant de confirmer le rangement.'
$resultsHint.ForeColor = $muted
$resultsHint.Font = $fontSmall
$resultsHint.Dock = 'Top'
$resultsHint.Height = 25
$resultsHint.TextAlign = 'MiddleLeft'
$log = [Windows.Forms.TextBox]::new()
$log.Dock = 'Fill'
$log.Multiline = $true
$log.ReadOnly = $true
$log.WordWrap = $false
$log.ScrollBars = 'Both'
$log.BackColor = [Drawing.ColorTranslator]::FromHtml('#F6F9F7')
$log.ForeColor = $ink
$log.BorderStyle = 'FixedSingle'
$log.Font = [Drawing.Font]::new('Consolas', 10)
$log.Text = "BIENVENUE DANS BUREAU PRO`r`n`r`nLe rangement utilise des catégories adaptées à vos`r`ndocuments, projets et applications.`r`n`r`n1. Sélectionnez les éléments à organiser.`r`n2. Lancez un aperçu du classement.`r`n3. Confirmez les déplacements.`r`n`r`nChaque rangement est enregistré dans l'historique."
$progress = [Windows.Forms.ProgressBar]::new()
$progress.Dock = 'Bottom'
$progress.Height = 8
$progress.Style = 'Marquee'
$progress.MarqueeAnimationSpeed = 30
$progress.Visible = $false
$resultsCard.Controls.Add($log)
$resultsCard.Controls.Add($resultsHint)
$resultsCard.Controls.Add($resultsHeading)
$resultsCard.Controls.Add($progress)

$form.Controls.Add($body)
$form.Controls.Add($footer)
$form.Controls.Add($header)

$script:job = $null
$script:previewSignature = $null
$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 200

function Get-SelectionSignature {
    return '{0}|{1}|{2}|{3}' -f $filesChoice.Checked, $foldersChoice.Checked, $shortcutsChoice.Checked, $commonChoice.Checked
}

function Update-Controls {
    $busy = $null -ne $script:job
    $filesChoice.Enabled = -not $busy
    $foldersChoice.Enabled = -not $busy -and $filesChoice.Checked
    $shortcutsChoice.Enabled = -not $busy
    $commonChoice.Enabled = -not $busy -and $shortcutsChoice.Checked
    $selected = $filesChoice.Checked -or $shortcutsChoice.Checked
    $previewButton.Enabled = -not $busy -and $selected
    $canApply = -not $busy -and $selected -and $script:previewSignature -eq (Get-SelectionSignature)
    $applyButton.Enabled = $canApply
    $applyButton.BackColor = if ($canApply) { $accent } else { [Drawing.ColorTranslator]::FromHtml('#E0E9E4') }
    $applyButton.ForeColor = if ($canApply) { $ink } else { $muted }
    $undoFilesButton.Enabled = -not $busy
    $undoShortcutsButton.Enabled = -not $busy
    $openFilesButton.Enabled = -not $busy
    $openAppsButton.Enabled = -not $busy
    $openHistoryButton.Enabled = -not $busy
    $progress.Visible = $busy
}

function Get-CoreArguments([string]$Operation) {
    $mode = $Operation
    if ($Operation -in @('Preview', 'Apply') -and -not $filesChoice.Checked) { $mode += 'Shortcuts' }
    $arguments = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-File', $coreScript,
        '-Mode', $mode, '-DesktopPath', $desktop, '-OutputUtf8')
    if ($Operation -in @('Preview', 'Apply') -and $filesChoice.Checked) {
        if ($foldersChoice.Checked) { $arguments += '-IncludeFolders' }
        if ($shortcutsChoice.Checked) { $arguments += '-IncludeShortcuts' }
    }
    if (-not ($commonChoice.Checked -and $shortcutsChoice.Checked)) { $arguments += '-PersonalOnly' }
    return $arguments
}

function Start-Operation([string]$Operation) {
    if ($script:job) { return }
    try {
        if (-not (Test-Path -LiteralPath $coreScript -PathType Leaf)) { throw 'Le moteur de rangement est introuvable.' }
        $arguments = Get-CoreArguments $Operation
        $startInfo = [Diagnostics.ProcessStartInfo]::new()
        $startInfo.FileName = $engine
        $startInfo.Arguments = (($arguments | ForEach-Object { '"' + $_ + '"' }) -join ' ')
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $startInfo.StandardOutputEncoding = [Text.Encoding]::UTF8
        $startInfo.StandardErrorEncoding = [Text.Encoding]::UTF8
        $process = [Diagnostics.Process]::new()
        $process.StartInfo = $startInfo
        [void]$process.Start()
        $script:job = [pscustomobject]@{
            Process = $process
            Output = $process.StandardOutput.ReadToEndAsync()
            Error = $process.StandardError.ReadToEndAsync()
            Operation = $Operation
            Signature = Get-SelectionSignature
        }
        $script:previewSignature = $null
        $status.Text = if ($Operation -eq 'Preview') { 'Analyse du Bureau en cours…' }
            elseif ($Operation -eq 'Apply' -and $commonChoice.Checked) { 'Rangement en cours  •  Windows peut demander une autorisation.' }
            else { 'Opération en cours…' }
        $log.Text = $status.Text
        Update-Controls
        $timer.Start()
    } catch {
        $log.Text = "Impossible de démarrer l'opération.`r`n$($_.Exception.Message)"
        $status.Text = 'Erreur de démarrage.'
        Update-Controls
    }
}

$timer.Add_Tick({
    if (-not $script:job -or -not $script:job.Process.HasExited -or -not $script:job.Output.IsCompleted -or -not $script:job.Error.IsCompleted) { return }
    $timer.Stop()
    $finished = $script:job
    try {
        $output = $finished.Output.Result.Trim()
        $errors = $finished.Error.Result.Trim()
        if ($errors) { $output += "`r`n`r`nDÉTAILS`r`n" + $errors }
        if (-not $output.Trim()) { $output = 'Opération terminée.' }
        # WinForms TextBox expects Windows line endings, including the output of native child processes.
        $log.Text = (($output -replace "`r`n", "`n" -replace "`r", "`n") -replace "`n", "`r`n")
        $log.SelectionStart = 0
        $log.ScrollToCaret()
        if ($finished.Process.ExitCode -eq 0) {
            if ($finished.Operation -eq 'Preview') {
                $script:previewSignature = $finished.Signature
                $status.Text = 'Aperçu terminé  •  Vous pouvez confirmer le rangement.'
            } else { $status.Text = 'Opération terminée  •  Résultat affiché ci-dessus.' }
        } else { $status.Text = 'Opération terminée avec des erreurs. Vérifiez les détails.' }
    } catch {
        $log.Text = "Impossible de lire le résultat.`r`n$($_.Exception.Message)"
        $status.Text = 'Erreur de lecture du résultat.'
    } finally {
        $finished.Process.Dispose()
        $script:job = $null
        Update-Controls
    }
})

function Open-Folder([string]$Path) {
    if (Test-Path -LiteralPath $Path -PathType Container) {
        Invoke-Item -LiteralPath $Path
        return $true
    }
    return $false
}

function Confirm-Operation([string]$Message) {
    return [Windows.Forms.MessageBox]::Show($form, $Message, 'Bureau Pro', 'YesNo', 'Question') -eq 'Yes'
}

$selectionChanged = {
    $script:previewSignature = $null
    $status.Text = 'Options mises à jour  •  Relancez un aperçu.'
    Update-Controls
}
$filesChoice.Add_CheckedChanged($selectionChanged)
$foldersChoice.Add_CheckedChanged($selectionChanged)
$shortcutsChoice.Add_CheckedChanged($selectionChanged)
$commonChoice.Add_CheckedChanged($selectionChanged)
$previewButton.Add_Click({ Start-Operation 'Preview' })
$applyButton.Add_Click({
    if ($script:previewSignature -eq (Get-SelectionSignature) -and (Confirm-Operation 'Appliquer le rangement avec les options affichées ?')) { Start-Operation 'Apply' }
})
$undoFilesButton.Add_Click({
    if (Confirm-Operation 'Restaurer les éléments du dernier rangement de fichiers et dossiers ?') { Start-Operation 'Undo' }
})
$undoShortcutsButton.Add_Click({
    if (Confirm-Operation 'Restaurer les raccourcis du dernier rangement correspondant au Bureau sélectionné ?') { Start-Operation 'UndoShortcuts' }
})
$openFilesButton.Add_Click({ if (-not (Open-Folder $hub)) { $status.Text = 'Le dossier de classement sera créé au premier rangement.' } })
$openHistoryButton.Add_Click({ if (-not (Open-Folder $history)) { $status.Text = 'Aucun historique de rangement pour le moment.' } })
$openAppsButton.Add_Click({
    $opened = Open-Folder $applications
    if ($commonChoice.Checked) { $sharedOpened = Open-Folder $sharedApplications; $opened = $opened -or $sharedOpened }
    if (-not $opened) { $status.Text = "Aucun dossier d'applications classées à ouvrir." }
})
$portfolioLink.Add_LinkClicked({ Start-Process 'https://pascalchirac.github.io/PORTFOLIO/' })
$licenseLink.Add_LinkClicked({
    if (Test-Path -LiteralPath $licensePath -PathType Leaf) { Start-Process (Join-Path $env:SystemRoot 'System32\notepad.exe') -ArgumentList ('"' + $licensePath + '"') }
    else { [void][Windows.Forms.MessageBox]::Show('GNU GPL v3. Bureau Pro est distribué sans garantie. Vous pouvez consulter le texte complet dans le dépôt public.', 'Licence Bureau Pro') }
})
$form.Add_FormClosing({
    param($sender, $eventArgs)
    if ($script:job) { $eventArgs.Cancel = $true; $status.Text = "Veuillez attendre la fin de l'opération en cours." }
})

Update-Controls
try { [void]$form.ShowDialog() }
finally {
    $timer.Dispose()
    $tooltips.Dispose()
    if ($logo.Image) { $logo.Image.Dispose() }
    $form.Dispose()
    foreach ($drawingFont in @($font, $fontSmall, $fontSection, $fontTitle, $fontHeadline)) { $drawingFont.Dispose() }
}
