param([Parameter(Mandatory=$true)][string]$OutputRoot)
$ErrorActionPreference='Stop'
$sourceRoot=Split-Path -Parent $PSScriptRoot
$output=[IO.Path]::GetFullPath($OutputRoot)
if(Test-Path -LiteralPath $output){throw 'Use a new fixture output directory'}
New-Item -ItemType Directory -Path $output | Out-Null
$names=@('Scripts/main.lua','Scripts/log_window.lua','Scripts/hotkeys.lua','Scripts/probe_candidates.lua',
    'Scripts/qte_probe.lua','Scripts/feedback.lua','Tools/RecorderFeedback.exe','配置工具/录制热键配置.exe',
    '使用说明.md','QTE录制清单.md','probe.ini','hotkeys.ini')
$rows=@()
$originalLocalAppData=$env:LOCALAPPDATA
try {
foreach($kind in @('helperLock','configLock','missingSource','writeFailure','hashFailure','success','freshFailure','freshSuccess')){
    foreach($enabled in @($true,$false)){
        $case=Join-Path $output ($kind+'-'+$enabled)
        $source=Join-Path $case 'source';$game=Join-Path $case 'game'
        $mods=Join-Path $game 'platform/steam/ue4ss/Mods'
        $destination=Join-Path $mods 'PBZHookRecorder'
        New-Item -ItemType Directory -Path $mods -Force | Out-Null
        $fresh=$kind -like 'fresh*'
        foreach($name in $names){
            $p=Join-Path $source $name;New-Item -ItemType Directory -Path (Split-Path -Parent $p) -Force | Out-Null
            [IO.File]::WriteAllText($p,'new:'+ $name)
            if(-not $fresh){
                $p=Join-Path $destination $name;New-Item -ItemType Directory -Path (Split-Path -Parent $p) -Force | Out-Null
                [IO.File]::WriteAllText($p,'old:'+ $name)
            }
        }
        if(-not $fresh){
            [IO.File]::WriteAllText((Join-Path $destination 'pbz-hook-recorder.txt'),'Codex PBZHookRecorder')
            if($enabled){[IO.File]::WriteAllBytes((Join-Path $destination 'enabled.txt'),[byte[]]@())}
        }
        $before=@{}
        if(Test-Path -LiteralPath $destination){Get-ChildItem -LiteralPath $destination -File -Recurse | ForEach-Object{$before[$_.FullName]=[Convert]::ToBase64String([IO.File]::ReadAllBytes($_.FullName))}}
        $exe=Join-Path $game 'platform/steam/PBZ.exe';[IO.File]::WriteAllText($exe,'fake, never run')
        $script=[IO.File]::ReadAllText((Join-Path $sourceRoot 'install.ps1'))
        $script=$script.Replace('044F0C0436EA59B09C542A06CF7EFDA6D79513C6694E8718C5DFFF57745D4BF7',(Get-FileHash -LiteralPath $exe).Hash)
        $script=$script.Replace('$running = Get-Process -Name PBZ,UEModManager -ErrorAction SilentlyContinue','$running = @()')
        if($kind -eq 'writeFailure' -or $kind -eq 'freshFailure'){
            $script=$script.Replace('$changed.Add($name)',"`$changed.Add(`$name)`n        if(`$name -eq 'Scripts/hotkeys.lua'){throw 'injected commit failure'}")
        }
        if($kind -eq 'hashFailure'){
            # Inject verification failure after a real write, while preserving
            # the real hash used by the rollback ownership check.
            $needle="if((Get-FileHash -LiteralPath `$target).Hash -ne `$installedHashes[`$name]){throw ('Recorder file verification failed: '"
            $replacement="if(`$name -eq 'Scripts/hotkeys.lua' -or (Get-FileHash -LiteralPath `$target).Hash -ne `$installedHashes[`$name]){throw ('Recorder file verification failed: '"
            if(-not $script.Contains($needle)){throw 'Verification seam not found'}
            $script=$script.Replace($needle,$replacement)
        }
        $installer=Join-Path $source 'install.ps1';[IO.File]::WriteAllText($installer,$script,[Text.UTF8Encoding]::new($true))
        if($kind -eq 'missingSource'){Remove-Item -LiteralPath (Join-Path $source 'probe.ini')}
        $lock=$null
        if($kind -in @('helperLock','configLock')){
            $locked=if($kind -eq 'helperLock'){'Tools/RecorderFeedback.exe'}else{'配置工具/录制热键配置.exe'}
            $lock=[IO.File]::Open((Join-Path $destination $locked),[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        }
        $env:LOCALAPPDATA=Join-Path $case 'local-app-data'
        $failed=$false
        try{& $installer -GameRoot $game | Out-Null}catch{$failed=$true;$failureMessage=$_.Exception.Message}finally{if($lock){$lock.Dispose()}}
        $success=$kind -in @('success','freshSuccess')
        if($failed -eq $success){throw ('Unexpected result: '+$kind+' '+$failureMessage)}
        if(-not $success){
            foreach($path in $before.Keys){if(-not(Test-Path -LiteralPath $path) -or [Convert]::ToBase64String([IO.File]::ReadAllBytes($path)) -ne $before[$path]){throw ('Rollback bytes differ: '+$path)}}
            if($fresh -and (Test-Path -LiteralPath $destination)){throw 'Failed fresh install left an unowned destination'}
        }else{
            if([IO.File]::ReadAllText((Join-Path $destination 'Scripts/main.lua')) -ne 'new:Scripts/main.lua'){throw 'Main not updated'}
            $expectedEnabled=if($fresh){$true}else{$enabled}
            if((Test-Path -LiteralPath (Join-Path $destination 'enabled.txt')) -ne $expectedEnabled){throw 'Enabled state changed'}
            $expectedKeys=if($fresh){'new:hotkeys.ini'}else{'old:hotkeys.ini'}
            if([IO.File]::ReadAllText((Join-Path $destination 'hotkeys.ini')) -ne $expectedKeys){throw 'Hotkeys changed'}
        }
        $rows+=[pscustomobject]@{case=$kind;originalEnabled=$enabled;expectedFailure=(-not $success);passed=$true}
    }
}
}finally{$env:LOCALAPPDATA=$originalLocalAppData}
[pscustomobject]@{passed=$true;scenarios=$rows.Count;results=$rows} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $output 'results.json') -Encoding utf8
[pscustomobject]@{passed=$true;scenarios=$rows.Count} | ConvertTo-Json
