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
$files = @(
    'Scripts/main.lua', 'Scripts/log_window.lua', 'Scripts/hotkeys.lua',
    'Scripts/probe_candidates.lua', 'Scripts/qte_probe.lua', 'Scripts/feedback.lua', 'Tools/RecorderFeedback.exe',
    '配置工具/录制热键配置.exe', '使用说明.md', 'QTE录制清单.md', 'probe.ini'
)
# Source validation precedes any deployed write, including the owner/marker.
foreach($name in $files+@('hotkeys.ini')) {
    if(-not(Test-Path -LiteralPath (Join-Path $PSScriptRoot $name) -PathType Leaf)){throw ('Missing recorder source: '+$name)}
}
$existed=Test-Path -LiteralPath $destination
$wasEnabled=Test-Path -LiteralPath $marker
$desiredEnabled=if($existed){$wasEnabled}else{$true}
$transaction=Join-Path $mods ('.PBZHookRecorder-install-'+[Guid]::NewGuid().ToString('N'))
$stage=Join-Path $transaction 'stage'
$backup=Join-Path $transaction 'backup'
New-Item -ItemType Directory -Path $stage,$backup -Force | Out-Null
$names=@($files)
$hotkeys=Join-Path $destination 'hotkeys.ini'
if(-not(Test-Path -LiteralPath $hotkeys)){$names+=@('hotkeys.ini')}
$names+=@('pbz-hook-recorder.txt')
if($desiredEnabled){$names+=@('enabled.txt')}
$before=@{};$installedHashes=@{};$changed=[Collections.Generic.List[string]]::new()
function Same-RecorderBytes($path,$expected) {
    if(-not(Test-Path -LiteralPath $path)){return $null -eq $expected}
    if($null -eq $expected){return $false}
    return [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)) -eq [Convert]::ToBase64String([byte[]]$expected)
}
try {
    foreach($name in $names) {
        $target=Join-Path $destination $name
        $staged=Join-Path $stage $name
        New-Item -ItemType Directory -Path (Split-Path -Parent $staged) -Force | Out-Null
        if($name -eq 'pbz-hook-recorder.txt'){[IO.File]::WriteAllText($staged,$ownerText)}
        elseif($name -eq 'enabled.txt'){[IO.File]::WriteAllBytes($staged,[byte[]]@())}
        else{Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $staged}
        if(Test-Path -LiteralPath $target) {
            # A naming/config helper can outlive the game. Fail before copying
            # any deployed Lua when one of the existing targets is locked.
            $reservation=[IO.File]::Open($target,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::Read)
            try{
                $memory=[IO.MemoryStream]::new()
                try{$reservation.CopyTo($memory);$before[$name]=$memory.ToArray()}finally{$memory.Dispose()}
            }finally{$reservation.Dispose()}
        }else{$before[$name]=$null}
        $installedHashes[$name]=(Get-FileHash -LiteralPath $staged).Hash
    }
    foreach($name in $names) {
        $target=Join-Path $destination $name
        if(-not(Same-RecorderBytes $target $before[$name])){throw ('Recorder target changed before commit: '+$name)}
        $staged=Join-Path $stage $name
        New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
        if($null -ne $before[$name]) {
            $saved=Join-Path $backup $name
            New-Item -ItemType Directory -Path (Split-Path -Parent $saved) -Force | Out-Null
            [IO.File]::Replace($staged,$target,$saved)
        }else{[IO.File]::Move($staged,$target)}
        $changed.Add($name)
        if((Get-FileHash -LiteralPath $target).Hash -ne $installedHashes[$name]){throw ('Recorder file verification failed: '+$name)}
        if($null -ne $before[$name] -and -not(Same-RecorderBytes (Join-Path $backup $name) $before[$name])){
            throw ('Recorder atomic replace captured a concurrent version: '+$name)
        }
    }
    if((Test-Path -LiteralPath $marker) -ne $desiredEnabled){throw 'Recorder enabled state differs'}
} catch {
    $failure=$_;$rollbackErrors=[Collections.Generic.List[string]]::new()
    for($i=$changed.Count-1;$i -ge 0;$i--) {
        $name=$changed[$i];$target=Join-Path $destination $name
        try {
            if((Get-FileHash -LiteralPath $target).Hash -ne $installedHashes[$name]){throw 'Target changed after our write; current bytes preserved'}
            if($null -ne $before[$name]) {
                $recovery=Join-Path $transaction ('recovery-'+$i)
                Copy-Item -LiteralPath (Join-Path $backup $name) -Destination $recovery
                $displaced=Join-Path $transaction ('displaced-'+$i)
                [IO.File]::Replace($recovery,$target,$displaced)
                if((Get-FileHash -LiteralPath $displaced).Hash -ne $installedHashes[$name]){throw ('Concurrent bytes preserved at '+$displaced)}
            }else{
                $displaced=Join-Path $transaction ('created-'+$i)
                [IO.File]::Move($target,$displaced)
                if((Get-FileHash -LiteralPath $displaced).Hash -ne $installedHashes[$name]){
                    if(-not(Test-Path -LiteralPath $target)){[IO.File]::Move($displaced,$target)}
                    throw 'Concurrent newly created file preserved'
                }
            }
        }catch{$rollbackErrors.Add($name+': '+$_.Exception.Message)}
    }
    if(-not $existed -and $rollbackErrors.Count -eq 0 -and (Test-Path -LiteralPath $destination)){
        # Remove only empty directories created by this failed fresh install.
        $emptyCandidates=@(Get-ChildItem -LiteralPath $destination -Directory -Recurse | Sort-Object FullName -Descending)
        $emptyCandidates+=Get-Item -LiteralPath $destination
        foreach($directory in $emptyCandidates){
            if(-not(Get-ChildItem -LiteralPath $directory.FullName -Force | Select-Object -First 1)){
                Remove-Item -LiteralPath $directory.FullName
            }
        }
    }
    throw ('Recorder installation failed: '+$failure.Exception.Message+'; rollback errors='+($rollbackErrors -join ' | ')+'; transaction='+$transaction)
}
$recordings = Join-Path $env:LOCALAPPDATA 'PBZHookRecorder'
New-Item -ItemType Directory -Path $recordings -Force | Out-Null
[pscustomobject]@{ installed=$true; mod=$destination; recordings=$recordings; hotkeyConfig=$hotkeys; buildSha256=$testedBuild; enabled=$desiredEnabled; backup=$backup } | ConvertTo-Json
