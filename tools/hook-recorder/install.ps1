param(
    [string]$GameRoot = 'E:/SteamLibrary/steamapps/common/PBZ',
    [switch]$Disable
)
$ErrorActionPreference = 'Stop'
$game = (Resolve-Path -LiteralPath $GameRoot).Path
$gameExecutables = @((Join-Path $game 'steam/PBZ.exe'), (Join-Path $game 'platform/steam/PBZ.exe'))
$running = Get-Process -Name PBZ,UEModManager -ErrorAction SilentlyContinue
if ($running | Where-Object { $_.Path -in $gameExecutables -or $_.ProcessName -eq 'UEModManager' }) {
    throw 'Close PBZ and UE MM before changing the recorder installation.'
}
$mods = (Resolve-Path -LiteralPath (Join-Path $game 'platform/steam/ue4ss/Mods')).Path
$destination = Join-Path $mods 'PBZHookRecorder'
$marker = Join-Path $destination 'enabled.txt'
$owner = Join-Path $destination 'pbz-hook-recorder.txt'
$ownerText = 'Codex PBZHookRecorder'
if ((Test-Path -LiteralPath $destination) -and (
    -not (Test-Path -LiteralPath $owner) -or [IO.File]::ReadAllText($owner) -ne $ownerText)) {
    throw 'Existing recorder directory has a different owner.'
}
if ($Disable) {
    if (Test-Path -LiteralPath $marker) { Remove-Item -LiteralPath $marker }
    Write-Output 'PBZHookRecorder disabled. Existing recordings are preserved.'
    return
}
$testedBuild = '044F0C0436EA59B09C542A06CF7EFDA6D79513C6694E8718C5DFFF57745D4BF7'
if ((Get-FileHash -LiteralPath $gameExecutables[1]).Hash -ne $testedBuild) {
    throw 'The game executable differs from the recorder candidate build.'
}
$scriptDir = Join-Path $destination 'Scripts'
$recordings = Join-Path $env:LOCALAPPDATA 'PBZHookRecorder'
New-Item -ItemType Directory -Path $scriptDir,$recordings -Force | Out-Null
[IO.File]::WriteAllText($owner,$ownerText)
$files = @(
    'Scripts/main.lua', 'Scripts/log_window.lua', 'Scripts/hotkeys.lua',
    'Scripts/probe_candidates.lua', 'Scripts/qte_probe.lua', 'Scripts/feedback.lua', 'Tools/RecorderFeedback.exe',
    '配置工具/录制热键配置.exe', '使用说明.md', 'QTE录制清单.md', 'probe.ini'
)
foreach ($name in $files) {
    $source = Join-Path $PSScriptRoot $name
    $target = Join-Path $destination $name
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $target -Force
    if ((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $source).Hash) {
        throw ('Recorder file verification failed for '+$name)
    }
}
$hotkeys = Join-Path $destination 'hotkeys.ini'
if (-not (Test-Path -LiteralPath $hotkeys)) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'hotkeys.ini') -Destination $hotkeys
}
[IO.File]::WriteAllText($marker,'')
[pscustomobject]@{ installed=$true; mod=$destination; recordings=$recordings; hotkeyConfig=$hotkeys; buildSha256=$testedBuild } | ConvertTo-Json
