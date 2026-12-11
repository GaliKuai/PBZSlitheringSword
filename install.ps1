[CmdletBinding()]
param(
    [ValidateSet('Install', 'Diagnose', 'Rollback')]
    [string]$Mode = 'Install',
    [string]$GameRoot,
    [string]$ArchivePath,
    [string]$LoaderArchivePath,
    [string]$ModMenuArchivePath
)

$ErrorActionPreference = 'Stop'
$modName = 'PBZSlitheringSword'
$version = '1.0.1'
$modTag = 'v1.0.1'
$modAsset = 'SlitheringSword_1.0.1_Mod_Only.zip'
$modHash = '18322d6b0988b88d40f179a42b833a2dfbcf4fce239861cea2e99e834ddc73a8'
$loaderTag = 'v3.0.1-1195-g1ceefac8'
$loaderAsset = "phantombladezero_ue4ss_$loaderTag.zip"
$loaderHash = '0b6b7f9430502c1fbeadb09740e586063dce42fe4f7d7a3ee7be51c9bd6ca304'
$knownGameHash = '044f0c0436ea59b09c542a06cf7efda6d79513c6694e8718c5dfff57745d4bf7'
$knownLoaderDll = 'e1fb9a7e1d868afef6a091c2012e711c3ec47f05d100ba37f9631a4f75f31df2'
$knownUEHelpers = '7476f02eef0c87bfeab169f2ffe2e704363faeaae4bf9f1bda574b1e34f4a0e9'
$installerRevision = '1.0.1'
$previousSecurityProtocol = [Net.ServicePointManager]::SecurityProtocol

function Get-Sha256($Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Find-GameRoot {
    $steamPaths = @(
        (Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
        (Get-ItemProperty -LiteralPath 'HKLM:\Software\WOW6432Node\Valve\Steam' -ErrorAction SilentlyContinue).InstallPath
        (Get-ItemProperty -LiteralPath 'HKLM:\Software\Valve\Steam' -ErrorAction SilentlyContinue).InstallPath
    ) | Where-Object { $_ } | Select-Object -Unique
    $libraries = @($steamPaths)
    foreach ($steam in $steamPaths) {
        $libraryList = Join-Path $steam 'steamapps/libraryfolders.vdf'
        if (Test-Path -LiteralPath $libraryList -PathType Leaf) {
            $contents = Get-Content -LiteralPath $libraryList -Raw
            $libraries += [regex]::Matches($contents, '(?im)^\s*"(?:path|\d+)"\s*"((?:[a-z]:|\\\\)[^"\r\n]+)"') |
                ForEach-Object { $_.Groups[1].Value.Replace('\\', '\') }
        }
    }
    $matches = @(foreach ($library in ($libraries | Select-Object -Unique)) {
        $manifest = Join-Path $library 'steamapps/appmanifest_4115450.acf'
        if (Test-Path -LiteralPath $manifest -PathType Leaf) {
            $folder = [regex]::Match((Get-Content -LiteralPath $manifest -Raw), '(?im)^\s*"installdir"\s*"([^"/\\:]+)"').Groups[1].Value
            if ($folder -and $folder -notin '.', '..') {
                $candidate = Join-Path $library "steamapps/common/$folder"
                if (Test-Path -LiteralPath (Join-Path $candidate 'platform/steam/PBZ.exe') -PathType Leaf) {
                    (Get-Item -LiteralPath $candidate).FullName
                }
            }
        }
    }) | Select-Object -Unique
    if (@($matches).Count -ne 1) { throw 'GAME_ROOT: 在 Steam 中打开游戏的浏览本地文件，使用 -GameRoot 指定唯一游戏目录。' }
    @($matches)[0]
}

function Assert-OrdinaryPath($Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "REPARSE_POINT: $Path"
    }
}

function Save-VerifiedArchive($LocalPath, $Repository, $Tag, $Asset, $Hash, $Directory) {
    $archive = Join-Path $Directory $Asset
    if ($LocalPath) {
        Copy-Item -LiteralPath $LocalPath -Destination $archive
    } else {
        try {
            Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Uri "https://github.com/$Repository/releases/download/$Tag/$Asset" -OutFile $archive
        } catch {
            $release = Invoke-RestMethod -TimeoutSec 30 -Uri "https://api.github.com/repos/$Repository/releases/tags/$Tag"
            $assetId = @($release.assets | Where-Object name -EQ $Asset).id
            if (@($assetId).Count -ne 1) { throw "RELEASE_ASSET: 找不到 $Asset。" }
            $requestId = [guid]::NewGuid().ToString('N')
            Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Headers @{Accept='application/octet-stream'} -Uri "https://api.github.com/repos/$Repository/releases/assets/${assetId}?download=$requestId" -OutFile $archive
        }
    }
    if ((Get-Sha256 $archive) -ne $Hash) { throw "SHA256_MISMATCH: $Asset" }
    $archive
}

function Expand-VerifiedFiles($Archive, $Directory, $Prefix, $ExcludePrefix) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        foreach ($entry in $zip.Entries) {
            if (-not $entry.Name -or -not $entry.FullName.StartsWith($Prefix, [StringComparison]::Ordinal)) { continue }
            if ($ExcludePrefix -and $entry.FullName.StartsWith($ExcludePrefix, [StringComparison]::Ordinal)) { continue }
            $relative = $entry.FullName.Substring($Prefix.Length)
            if ($relative -match '[\\:\x00-\x1f]' -or $relative.Split('/') -contains '..' -or $relative.StartsWith('/')) {
                throw 'ARCHIVE_LAYOUT: 非法 ZIP 路径。'
            }
            $destination = Join-Path $Directory $relative
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination)
        }
    } finally { $zip.Dispose() }
}

function Get-LoaderControlIssues($LoaderDir, $ModsDir, [switch]$CheckOwnership) {
    $issues = @()
    if ((Test-Path -LiteralPath (Join-Path $LoaderDir 'UE4SS.dll') -PathType Leaf) -and
        -not (Test-Path -LiteralPath (Join-Path $ModsDir 'shared/UEHelpers/UEHelpers.lua') -PathType Leaf)) {
        $issues += 'UEHELPERS_MISSING'
    }
    $ini = Join-Path $LoaderDir 'UE4SS-settings.ini'
    if ((Test-Path -LiteralPath $ini -PathType Leaf) -and ((Get-Content -LiteralPath $ini -Raw) -match '(?im)^[ \t]*[+-]?(?:ModsFolderPaths?|ControllingModsTxt)[ \t]*=[ \t]*[^;#\s\r\n]')) {
        $issues += 'CUSTOM_MOD_PATHS'
    }
    $txt = Join-Path $ModsDir 'mods.txt'
    if ((Test-Path -LiteralPath $txt -PathType Leaf) -and ((Get-Content -LiteralPath $txt -Raw) -match '(?im)^\s*PBZSlitheringSword\s*:\s*(?:0|false)\b')) {
        $issues += 'MOD_DISABLED'
    }
    $json = Join-Path $ModsDir 'mods.json'
    if (Test-Path -LiteralPath $json -PathType Leaf) {
        try {
            $rows = Get-Content -LiteralPath $json -Raw | ConvertFrom-Json
            if (@($rows | Where-Object { $_.mod_name -eq $modName -and $_.mod_enabled -eq $false }).Count) { $issues += 'MOD_DISABLED' }
        } catch { $issues += 'MOD_LIST_JSON_INVALID' }
    }
    if ($CheckOwnership -and (Test-Path -LiteralPath (Join-Path $ModsDir "$modName/配置工具/manager.local.json") -PathType Leaf)) {
        $issues += 'MANAGER_OWNED'
    }
    foreach ($folder in (Get-ChildItem -LiteralPath $ModsDir -Directory -ErrorAction SilentlyContinue | Where-Object Name -NE $modName)) {
        if ($folder.Name -like "$modName*" -and (Test-Path -LiteralPath (Join-Path $folder.FullName 'Scripts/main.lua') -PathType Leaf)) {
            $issues += 'DUPLICATE_MOD'
            break
        }
    }
    $issues | Select-Object -Unique
}

function Get-BlockingProcesses($Exe, $ModDir) {
    $gui = Join-Path $ModDir '配置工具/灵蛇软剑配置.exe'
    Get-Process -Name 'PBZ','UEModManager','灵蛇软剑配置' -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -eq 'UEModManager' -or -not $_.Path -or $_.Path -in $Exe,$gui
    } | Select-Object -ExpandProperty ProcessName -Unique
}

$menuDependency = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'dependencies/mod-menu.json') -Raw | ConvertFrom-Json
$menuSchema = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ModMenu/install-schema.json') -Raw | ConvertFrom-Json
. (Join-Path $PSScriptRoot 'tools/install_mod_menu.ps1')

$lock = $null
$stage = $null
try {
    [Net.ServicePointManager]::SecurityProtocol = $previousSecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (-not $GameRoot) { $GameRoot = Find-GameRoot }
    $GameRoot = (Get-Item -LiteralPath $GameRoot).FullName
    $gameDir = Join-Path $GameRoot 'platform/steam'
    $exe = Join-Path $gameDir 'PBZ.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'GAME_ROOT: 找不到 platform/steam/PBZ.exe。' }
    $loaderDir = Join-Path $gameDir 'ue4ss'
    $modsDir = Join-Path $loaderDir 'Mods'
    $modDir = Join-Path $modsDir $modName
    $proxy = Join-Path $gameDir 'dwmapi.dll'
    $legacyProxy = Join-Path $gameDir 'version.dll'
    $loaderDll = Join-Path $loaderDir 'UE4SS.dll'
    $helpersDir = Join-Path $modsDir 'shared/UEHelpers'
    $helpersFile = Join-Path $helpersDir 'UEHelpers.lua'
    $backupRoot = Join-Path $gameDir '.PBZSlitheringSword-backups'
    foreach ($folder in @($GameRoot, (Join-Path $GameRoot 'platform'), $gameDir, $loaderDir, $modsDir, $modDir, $backupRoot, $proxy, $legacyProxy, $loaderDll, (Join-Path $modsDir 'shared'), $helpersDir, $helpersFile)) {
        Assert-OrdinaryPath $folder
    }
    $gameHash = Get-Sha256 $exe
    $loaderPresent = (Test-Path -LiteralPath $loaderDll -PathType Leaf) -and ((Test-Path -LiteralPath $proxy -PathType Leaf) -or (Test-Path -LiteralPath $legacyProxy -PathType Leaf))
    $loaderMatches = $loaderPresent -and ((Get-Sha256 $loaderDll) -eq $knownLoaderDll)
    $issues = @(Get-LoaderControlIssues $loaderDir $modsDir -CheckOwnership)
    $running = @(Get-BlockingProcesses $exe $modDir)
    $status = [ordered]@{
        version = $version
        animations = @(foreach ($asset in $menuSchema.externalFiles) {
            $assetPath = Join-Path $GameRoot $asset.relative
            Assert-MenuPath $GameRoot $assetPath
            $assetPresent = Test-Path -LiteralPath $assetPath -PathType Leaf
            [ordered]@{ file=$asset.relative; present=$assetPresent; matchesRelease=($assetPresent -and ((Get-Sha256 $assetPath) -eq $asset.sha256)) }
        })
        menuPluginPresent = (Test-Path -LiteralPath (Join-Path $GameRoot "ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/$modName/main.js") -PathType Leaf)
        modMenu = Get-ModMenuStatus $GameRoot
        installerRevision = $installerRevision
        gameRoot = $GameRoot
        gameSha256 = $gameHash
        referenceBuild = '26936481'
        gameMatchesReference = ($gameHash -eq $knownGameHash)
        loaderPresent = $loaderPresent
        loaderDllMatchesReference = $loaderMatches
        ueHelpersPresent = (Test-Path -LiteralPath $helpersFile -PathType Leaf)
        ueHelpersMatchesReference = ((Test-Path -LiteralPath $helpersFile -PathType Leaf) -and ((Get-Sha256 $helpersFile) -eq $knownUEHelpers))
        modInstalled = (Test-Path -LiteralPath (Join-Path $modDir 'Scripts/main.lua') -PathType Leaf)
        issues = $issues
        running = $running
    }
    if ($Mode -eq 'Diagnose') {
        $log = Join-Path $loaderDir 'UE4SS.log'
        $config = Join-Path $modDir 'config.json'
        if (Test-Path -LiteralPath $config -PathType Leaf) {
            try { $status.configJsonObject = ((Get-Content -LiteralPath $config -Raw | ConvertFrom-Json) -is [pscustomobject]) } catch { $status.configJsonObject = $false }
        }
        $status.logPresent = Test-Path -LiteralPath $log -PathType Leaf
        if ($status.logPresent) {
            $tail = Get-Content -LiteralPath $log -Tail 2500
            $versionPattern = [regex]::Escape($version)
            $status.recentModStartup = [bool]($tail -match "\[PBZSlitheringSword\].*${versionPattern} loaded")
        }
        $status | ConvertTo-Json -Depth 5
        return
    }
    if ($running.Count) { throw "RUNNING: 请先退出 $($running -join ', ') 后重试。" }
    $managerFilters = @('MANAGER_OWNED')
    if ($Mode -eq 'Install') { $managerFilters += 'CUSTOM_MOD_PATHS','MOD_DISABLED','MOD_LIST_JSON_INVALID','DUPLICATE_MOD' }
    $blocks = @($issues | Where-Object { $_ -in $managerFilters })
    if ($blocks.Count) { throw "INSTALL_LAYOUT: $($blocks -join ', ')。请按 AGENTS.md 处理。" }

    if ($Mode -eq 'Install' -and $gameHash -ne $knownGameHash) {
        throw 'GAME_BUILD: 该游戏程序未经本版本验证。已停止安装，请参照 AGENTS.md 的版本排查。'
    }
    New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null
    $lockPath = Join-Path $backupRoot 'install.lock'
    Assert-OrdinaryPath $lockPath
    $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    if ($Mode -eq 'Rollback') {
        $previous = Get-ChildItem -LiteralPath $backupRoot -Directory | Sort-Object Name -Descending | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'installed.txt') -PathType Leaf } | Select-Object -First 1
        if (-not $previous) { throw 'ROLLBACK_MISSING: 此安装器没有可回滚的安装记录。' }
        $record = $previous.FullName
        Assert-OrdinaryPath $record
        Assert-OrdinaryPath (Join-Path $record 'installed.txt')
        $oldMod = Join-Path $record 'previous'
        $current = Join-Path $record 'after-rollback'
        Assert-OrdinaryPath $oldMod
        if (Test-Path -LiteralPath $current) { throw 'ROLLBACK_CONFLICT: 回滚目录已存在。' }
        $externalRestore = Restore-ModMenuPlugin $GameRoot $record
        try {
            if (Test-Path -LiteralPath $modDir) { Move-Item -LiteralPath $modDir -Destination $current }
            try {
                if (Test-Path -LiteralPath $oldMod) { Move-Item -LiteralPath $oldMod -Destination $modDir }
            } catch {
                if (Test-Path -LiteralPath $current) { Move-Item -LiteralPath $current -Destination $modDir }
                throw
            }
        } catch {
            Undo-ExternalRestore $externalRestore
            throw
        }
        Rename-Item -LiteralPath (Join-Path $record 'installed.txt') -NewName 'rolled-back.txt'
        [ordered]@{result='rolled-back'; backup=$record} | ConvertTo-Json
        return
    }
    $loaderPresent = (Test-Path -LiteralPath $loaderDll -PathType Leaf) -and ((Test-Path -LiteralPath $proxy -PathType Leaf) -or (Test-Path -LiteralPath $legacyProxy -PathType Leaf))
    $loaderMatches = $loaderPresent -and ((Get-Sha256 $loaderDll) -eq $knownLoaderDll)
    if (-not $loaderPresent -and ((Test-Path -LiteralPath $loaderDir) -or (Test-Path -LiteralPath $proxy) -or (Test-Path -LiteralPath $legacyProxy))) {
        throw 'LOADER_PARTIAL: 发现既有或不完整的加载器。请先识别并修复它。'
    }
    if ($loaderPresent -and -not $loaderMatches) { Write-Warning '现有 UE4SS 与参考构建不同。保留现有加载器，按 AGENTS.md 验证游戏日志。' }
    $helpersPresent = Test-Path -LiteralPath $helpersFile -PathType Leaf
    if ($loaderPresent -and -not $loaderMatches -and -not $helpersPresent) {
        throw 'UEHELPERS_MISSING: 现有加载器版本未知，不能自动混装共享模块。请从该加载器的对应发行包恢复 shared/UEHelpers，再重试。'
    }

    $record = Join-Path $backupRoot ([DateTime]::UtcNow.ToString('yyyyMMddHHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,16))
    $stage = Join-Path $gameDir ('.pbzss-' + [guid]::NewGuid().ToString('N').Substring(0,16))
    New-Item -ItemType Directory -Path $stage | Out-Null
    $archive = Save-VerifiedArchive $ArchivePath 'GaliKuai/PBZSlitheringSword' $modTag $modAsset $modHash $stage
    $candidate = Join-Path $stage $modName
    Expand-VerifiedFiles $archive $candidate "platform/steam/ue4ss/Mods/$modName/" ''
    foreach ($relative in @('enabled.txt','config.json','Scripts/main.lua','Audio/MomentumAudio.dll','UI/Ink/frame00.png','UI/Ink/frame15.png')) {
        if (-not (Test-Path -LiteralPath (Join-Path $candidate $relative) -PathType Leaf)) { throw "ARCHIVE_LAYOUT: 缺少 $relative。" }
    }
    $existingConfig = Join-Path $modDir 'config.json'
    $configHash = $null
    if (Test-Path -LiteralPath $existingConfig -PathType Leaf) {
        Assert-OrdinaryPath $existingConfig
        $configHash = Get-Sha256 $existingConfig
        Copy-Item -LiteralPath $existingConfig -Destination (Join-Path $candidate 'config.json') -Force
    }
    $expected = @{}
    foreach ($file in (Get-ChildItem -LiteralPath $candidate -File -Recurse -Force)) {
        $expected[$file.FullName.Substring($candidate.Length + 1)] = Get-Sha256 $file.FullName
    }
    if ($expected.Count -ne 62) { throw 'ARCHIVE_LAYOUT: 发布文件数不一致。' }
    $menuContext = Prepare-ModMenu $GameRoot $stage $archive $candidate
    New-Item -ItemType Directory -Path $record | Out-Null
    $newLoader = $false
    $newProxy = $false
    $newHelpers = $false
    $oldMoved = $false
    $modMoved = $false
    try {
        if (-not $loaderPresent -or -not $helpersPresent) {
            $loaderArchive = Save-VerifiedArchive $LoaderArchivePath 'KintaroModding/ue4ss' $loaderTag $loaderAsset $loaderHash $stage
            $helpersStage = Join-Path $stage 'shared-helper'
            Expand-VerifiedFiles $loaderArchive $helpersStage 'ue4ss/Mods/shared/UEHelpers/' ''
            $stagedHelper = Join-Path $helpersStage 'UEHelpers.lua'
            if ((Get-Sha256 $stagedHelper) -ne $knownUEHelpers) { throw 'UEHELPERS_HASH: 共享模块缺失或与参考发行版不一致。' }
        }
        if (-not $loaderPresent) {
            $loaderStage = Join-Path $stage 'loader'
            # Sample MODs stay excluded; the required shared module is staged separately.
            Expand-VerifiedFiles $loaderArchive $loaderStage '' 'ue4ss/Mods/'
            $seed = Join-Path $loaderStage 'ue4ss'
            if ((Get-Sha256 (Join-Path $seed 'UE4SS.dll')) -ne $knownLoaderDll) { throw 'LOADER_HASH: UE4SS.dll 与参考版本不一致。' }
            $seedHelpers = Join-Path $seed 'Mods/shared/UEHelpers'
            New-Item -ItemType Directory -Path $seedHelpers -Force | Out-Null
            Move-Item -LiteralPath $stagedHelper -Destination (Join-Path $seedHelpers 'UEHelpers.lua')
            Move-Item -LiteralPath $seed -Destination $loaderDir
            $newLoader = $true
            Move-Item -LiteralPath (Join-Path $loaderStage 'dwmapi.dll') -Destination $proxy
            $newProxy = $true
        } elseif (-not $helpersPresent) {
            # Repair installations made by the old installer without replacing
            # the loader, any existing helper, or other MODs.
            foreach ($path in @((Join-Path $modsDir 'shared'), $helpersDir, $helpersFile)) { Assert-OrdinaryPath $path }
            New-Item -ItemType Directory -Path $helpersDir -Force | Out-Null
            [IO.File]::Move($stagedHelper, $helpersFile)
            $newHelpers = $true
        }
        if (-not (Test-Path -LiteralPath $helpersFile -PathType Leaf) -or
            (($newLoader -or $newHelpers) -and ((Get-Sha256 $helpersFile) -ne $knownUEHelpers))) {
            throw 'UEHELPERS_VERIFY: 运行必需的共享模块未通过安装读回。'
        }
        if (Get-BlockingProcesses $exe $modDir) { throw 'RUNNING: 安装准备期间游戏或配置工具已启动。' }
        if ((Get-Sha256 $exe) -ne $gameHash) { throw 'GAME_BUILD: 安装准备期间游戏程序发生变化。' }
        $lateIssues = @(Get-LoaderControlIssues $loaderDir $modsDir -CheckOwnership)
        if ($lateIssues.Count) { throw "INSTALL_LAYOUT: $($lateIssues -join ', ')。请按 AGENTS.md 处理。" }
        if (-not (Test-Path -LiteralPath $modsDir)) { New-Item -ItemType Directory -Path $modsDir | Out-Null }
        if ($configHash -and -not (Test-Path -LiteralPath $existingConfig -PathType Leaf)) { throw 'CONFIG_CHANGED: 安装准备期间配置被移动，请重试。' }
        if ((Test-Path -LiteralPath $existingConfig -PathType Leaf) -and ((Get-Sha256 $existingConfig) -ne $configHash)) { throw 'CONFIG_CHANGED: 安装准备期间配置发生变化，请重试。' }
        if (Test-Path -LiteralPath $modDir) {
            Move-Item -LiteralPath $modDir -Destination (Join-Path $record 'previous')
            $oldMoved = $true
        }
        Move-Item -LiteralPath $candidate -Destination $modDir
        $modMoved = $true
        foreach ($relative in $expected.Keys) {
            if ((Get-Sha256 (Join-Path $modDir $relative)) -ne $expected[$relative]) { throw "INSTALL_VERIFY: $relative" }
        }
        Commit-ModMenu $menuContext $GameRoot $record
        Set-Content -LiteralPath (Join-Path $record 'installed.txt') -Value $modHash -Encoding Ascii
    } catch {
        try { Undo-ModMenu $menuContext $GameRoot $record } catch { Write-Warning $_.Exception.Message }
        if ($modMoved) { Move-Item -LiteralPath $modDir -Destination (Join-Path $record 'failed-mod') }
        if ($oldMoved) { Move-Item -LiteralPath (Join-Path $record 'previous') -Destination $modDir }
        if ($newHelpers) {
            if ((Test-Path -LiteralPath $helpersFile -PathType Leaf) -and ((Get-Sha256 $helpersFile) -eq $knownUEHelpers)) {
                Move-Item -LiteralPath $helpersFile -Destination (Join-Path $record 'failed-UEHelpers.lua')
            } else { Write-Warning 'UEHELPERS_ROLLBACK: 共享模块已被其他程序改变，保留当前文件。' }
        }
        if ($newProxy) { Move-Item -LiteralPath $proxy -Destination (Join-Path $record 'failed-proxy.dll') }
        if ($newLoader) { Move-Item -LiteralPath $loaderDir -Destination (Join-Path $record 'failed-loader') }
        throw
    }
    [ordered]@{result='installed'; version=$version; menuRevision='1.0.0'; modMenuInstalled=$menuContext.dependencyInstalled; modMenu=(Get-ModMenuStatus $GameRoot); restartRequired=$true; installerRevision=$installerRevision; filesVerified=$expected.Count; configPreserved=($null -ne $configHash); loaderInstalled=$newLoader; ueHelpersInstalled=($newLoader -or $newHelpers); ueHelpersPresent=$true; ueHelpersMatchesReference=((Get-Sha256 $helpersFile) -eq $knownUEHelpers); backup=$record} | ConvertTo-Json
} finally {
    if ($stage -and (Test-Path -LiteralPath $stage)) {
        $verifiedStage = (Resolve-Path -LiteralPath $stage).Path
        if ((Split-Path -LiteralPath $verifiedStage) -eq $gameDir -and [IO.Path]::GetFileName($verifiedStage) -match '^\.pbzss-[0-9a-f]{16}$') {
            Remove-Item -LiteralPath $verifiedStage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    if ($lock) { $lock.Dispose() }
    [Net.ServicePointManager]::SecurityProtocol = $previousSecurityProtocol
}
