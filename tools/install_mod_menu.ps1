# Shared by the two installers. Only official, checksum-pinned archives are accepted.
function Assert-MenuPath($Root, $Path) {
    $base = [IO.Path]::GetFullPath($Root).TrimEnd('\','/')
    $full = [IO.Path]::GetFullPath($Path)
    if (-not $full.StartsWith($base + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'MODMENU_PATH: 目标越界。' }
    $cursor = $full
    while ($cursor.Length -gt $base.Length) {
        Assert-OrdinaryPath $cursor
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
}

function Get-ModMenuStatus($Root) {
    foreach ($relative in $menuDependency.requiredFiles) { Assert-MenuPath $Root (Join-Path $Root $relative) }
    $main = Join-Path $Root 'ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/PBZModsMenu/main.js'
    $present = @($menuDependency.requiredFiles | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root $_) -PathType Leaf) }).Count -eq 0
    $found = $null
    if (Test-Path -LiteralPath $main -PathType Leaf) {
        $match = [regex]::Match([IO.File]::ReadAllText($main), 'PBZ_MM_VERSION\s*=\s*["''](\d+\.\d+\.\d+)["'']')
        if ($match.Success) { $found = $match.Groups[1].Value }
    }
    [ordered]@{ present=$present; version=$found; latestVerified=$menuDependency.version; supported=($present -and $found -and ([version]$found -ge [version]$menuDependency.minimumVersion)); source=$menuDependency.page }
}

function Add-MenuWrite($Context, $Root, $Relative, $Source) {
    $target = Join-Path $Root $Relative
    Assert-MenuPath $Root $target
    if (Test-Path -LiteralPath $target -PathType Container) { throw "MODMENU_PATH: 文件目标已是目录：$Relative" }
    $oldHash = $null
    if (Test-Path -LiteralPath $target -PathType Leaf) { $oldHash = Get-Sha256 $target }
    $Context.writes.Add([pscustomobject]@{relative=$Relative; target=$target; source=$Source; before=$oldHash; after=(Get-Sha256 $Source); committed=$false; previousMoved=$false}) | Out-Null
}

function Get-MenuBackupName($Relative) {
    $digest = [Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($digest.ComputeHash([Text.Encoding]::UTF8.GetBytes($Relative))).Replace('-','').Substring(0,24)) + '.bin' }
    finally { $digest.Dispose() }
}

function New-MenuSettings($Config, $Output) {
    if ((Get-Item -LiteralPath $Config).Length -gt 65536) { throw 'MODMENU_CONFIG: JSON 超出读取上限，已保留原文件并停止迁移。' }
    $raw = [IO.File]::ReadAllText($Config)
    try {
        # ConvertFrom-Json accepts some non-JSON input and duplicate names.
        # Validate the same strict grammar/depth/key rules as the Lua reader first.
        if (-not ('PBZMenuJson' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;
public sealed class PBZMenuJson {
    string s; int i;
    PBZMenuJson(string text) { s=text; }
    void Fail() { throw new FormatException("Invalid JSON"); }
    void Ws() { while(i<s.Length && " \t\r\n".IndexOf(s[i])>=0) i++; }
    char Peek() { return i<s.Length?s[i]:'\0'; }
    bool Take(char c) { if(Peek()!=c)return false; i++; return true; }
    int Hex() {
        if(i+4>s.Length) { Fail(); return 0; }
        int v=0;
        for(int k=0;k<4;k++) {
            char c=s[i++]; int d=c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:c>='A'&&c<='F'?c-'A'+10:-1;
            if(d<0)Fail(); v=v*16+d;
        }
        return v;
    }
    string Str() {
        if(!Take('"'))Fail(); var b=new StringBuilder();
        while(i<s.Length) {
            char c=s[i++]; if(c=='"')return b.ToString();
            if(c<32)Fail();
            if(c=='\\') {
                if(i>=s.Length)Fail(); c=s[i++];
                switch(c) {
                    case '"':case '\\':case '/':break;
                    case 'b':c='\b';break;case 'f':c='\f';break;case 'n':c='\n';break;case 'r':c='\r';break;case 't':c='\t';break;
                    case 'u':
                        int h=Hex();
                        if(h>=0xD800&&h<=0xDBFF) {
                            if(!Take('\\')||!Take('u'))Fail(); int l=Hex();
                            if(l<0xDC00||l>0xDFFF)Fail(); b.Append((char)h);c=(char)l;
                        } else { if(h>=0xDC00&&h<=0xDFFF)Fail();c=(char)h; }
                        break;
                    default:Fail();break;
                }
            }
            b.Append(c);
        }
        Fail();return null;
    }
    void Node(int depth) {
        if(depth>16)Fail();Ws();char c=Peek();
        if(c=='{'||c=='[') {
            bool obj=c=='{';i++;Ws();char end=obj?'}':']';
            var keys=new HashSet<string>(StringComparer.Ordinal);
            if(Take(end))return;
            while(true) {
                if(obj) { Ws();string key=Str();if(!keys.Add(key))Fail();Ws();if(!Take(':'))Fail(); }
                Node(depth+1);Ws();if(Take(end))return;if(!Take(','))Fail();
            }
        }
        if(c=='"') { Str();return; }
        foreach(string literal in new[]{"true","false","null"}) {
            if(s.Length-i>=literal.Length&&s.Substring(i,literal.Length)==literal) { i+=literal.Length;return; }
        }
        var m=Regex.Match(s.Substring(i),@"^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?");
        if(!m.Success)Fail();i+=m.Length;
    }
    public static void Validate(string text) {
        var p=new PBZMenuJson(text);p.Ws();if(p.Peek()!='{')p.Fail();p.Node(0);p.Ws();if(p.i!=text.Length)p.Fail();
    }
}
'@
        }
        [PBZMenuJson]::Validate($raw)
        $configValues = ConvertFrom-Json $raw
        if ($configValues -isnot [pscustomobject]) { throw 'root is not object' }
    } catch { throw 'MODMENU_CONFIG: JSON 无效或存在歧义；已保留原文件，请修复后重试。' }
    $lines = @('; '+$modName+' settings. Save and restart the game to apply.')
    foreach ($field in $menuSchema.fields) {
        $value = $field.default
        $property = @($configValues.PSObject.Properties | Where-Object { $_.Name -ceq $field.key })
        if ($property.Count -eq 1) {
            $candidateValue = $property[0].Value
            $valid = $false
            if ($field.type -eq 'boolean') { $valid = $candidateValue -is [bool] }
            elseif ($field.type -eq 'enum') { $valid = ($candidateValue -is [string]) -and ($candidateValue -cin $field.options) }
            elseif ($candidateValue -is [ValueType] -and $candidateValue -isnot [bool]) {
                $number = [double]$candidateValue
                $valid = -not [double]::IsNaN($number) -and -not [double]::IsInfinity($number) -and $number -ge $field.min -and $number -le $field.max
            }
            if ($valid) { $value = $candidateValue }
            else { Write-Warning "Mod Menu 迁移：$($field.key) 无效，使用 Lua 默认值。原 JSON 保留。" }
        }
        if ($field.type -eq 'boolean') {
            if ($field.invert) { $value = -not $value }
            $textValue = if ($value) { 'On' } else { 'Off' }
        } elseif ($field.type -eq 'enum') { $textValue = [string]$value }
        else { $textValue = ([double]$value * [double]$field.scale + [double]$field.offset).ToString('G15', [Globalization.CultureInfo]::InvariantCulture) }
        $lines += $field.key+'='+$textValue
    }
    [IO.File]::WriteAllText($Output, ($lines -join "`n")+"`n", (New-Object Text.UTF8Encoding $false))
}

function Prepare-ModMenu($Root, $Stage, $Archive, $Candidate) {
    $context = [pscustomobject]@{writes=(New-Object 'System.Collections.Generic.List[object]'); status=(Get-ModMenuStatus $Root); dependencyInstalled=$false}
    $menuStage = Join-Path $Stage 'menu'
    New-Item -ItemType Directory -Path $menuStage | Out-Null
    if (-not $context.status.supported) {
        # Do not overwrite another tool's hid.dll or a partial/unknown framework.
        foreach ($relative in $menuDependency.requiredFiles) {
            Assert-MenuPath $Root (Join-Path $Root $relative)
            if (Test-Path -LiteralPath (Join-Path $Root $relative)) { throw 'MODMENU_CONFLICT: 发现不完整、过旧或未知的 Mod Menu/hid.dll。请先从官方包修复，现有文件未覆盖。' }
        }
        $zipPath = Join-Path $menuStage 'ModsMenu.zip'
        $cache = Join-Path $PSScriptRoot '../.cache/PBZModsMenu-1.5.0.zip'
        if ($ModMenuArchivePath) { Copy-Item -LiteralPath $ModMenuArchivePath -Destination $zipPath }
        elseif (Test-Path -LiteralPath $cache -PathType Leaf) { Copy-Item -LiteralPath $cache -Destination $zipPath }
        elseif ($env:NEXUS_MODS_API_KEY) {
            try {
                $links = Invoke-RestMethod -TimeoutSec 30 -Headers @{apikey=$env:NEXUS_MODS_API_KEY} -Uri $menuDependency.apiDownload
                $url = @($links | Where-Object { $_.URI -match '^https://(?:[^/]+\.nexus-cdn\.com|cf-files\.nexusmods\.com)/' } | Select-Object -First 1).URI
                if (-not $url) { throw 'No authorized HTTPS download' }
                Invoke-WebRequest -UseBasicParsing -TimeoutSec 60 -Uri $url -OutFile $zipPath
            } catch { throw 'MODMENU_DOWNLOAD: Nexus 未提供可用下载。请按 AGENTS.md 从官方页面下载并传 -ModMenuArchivePath；未输出账号密钥或临时下载地址。' }
        } else { throw ('MODMENU_REQUIRED: 请由 agent 按 AGENTS.md 从官方 Main 下载 Mods Menu '+$menuDependency.version+'，然后传 -ModMenuArchivePath；也可放入 .cache/PBZModsMenu-1.5.0.zip。官方：'+$menuDependency.page) }
        if ((Get-Sha256 $zipPath) -ne $menuDependency.sha256) { throw 'MODMENU_SHA256: 官方压缩包校验失败，未安装。' }
        $framework = Join-Path $menuStage 'framework'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
        try {
            foreach ($relative in $menuDependency.requiredFiles) {
                $entries = @($zip.Entries | Where-Object { $_.FullName -ceq $relative })
                if ($entries.Count -ne 1) { throw "MODMENU_ARCHIVE: 缺少或重复：$relative" }
                $destination = Join-Path $framework $relative
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0], $destination)
                Add-MenuWrite $context $Root $relative $destination
            }
            foreach ($relative in $menuDependency.optionalFiles) {
                $entries = @($zip.Entries | Where-Object { $_.FullName -ceq $relative })
                if ($entries.Count -gt 1) { throw 'MODMENU_ARCHIVE: 重复文件。' }
                if ($entries.Count -and -not (Test-Path -LiteralPath (Join-Path $Root $relative))) {
                    $destination = Join-Path $framework $relative
                    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination)) | Out-Null
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0], $destination)
                    Add-MenuWrite $context $Root $relative $destination
                }
            }
        } finally { $zip.Dispose() }
        if ((Get-ModMenuStatus $framework).version -ne $menuDependency.version) { throw 'MODMENU_VERSION: 版本标记不匹配。' }
        $context.dependencyInstalled = $true
    }
    $pluginStage = Join-Path $menuStage 'plugin'
    $pluginRelative = "ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/$modName/main.js"
    Expand-VerifiedFiles $Archive $pluginStage "ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/$modName/" ''
    $plugin = Join-Path $pluginStage 'main.js'
    if ((Get-Sha256 $plugin) -ne $menuSchema.pluginSha256) { throw 'MODMENU_PLUGIN: 菜单入口校验失败。' }
    Add-MenuWrite $context $Root $pluginRelative $plugin
    $settingsRelative = "ProjectPBZ/Content/Paks/~mods/$modName.txt"
    Assert-MenuPath $Root (Join-Path $Root $settingsRelative)
    if (-not (Test-Path -LiteralPath (Join-Path $Root $settingsRelative))) {
        $settings = Join-Path $menuStage 'settings.txt'
        New-MenuSettings (Join-Path $Candidate 'config.json') $settings
        Add-MenuWrite $context $Root $settingsRelative $settings
    }
    $assetStage = Join-Path $menuStage 'animations'
    Expand-VerifiedFiles $Archive $assetStage 'ProjectPBZ/Content/Paks/~mods/' ''
    foreach ($asset in $menuSchema.externalFiles) {
        if ($asset.relative -notmatch '^ProjectPBZ/Content/Paks/~mods/PBZSlitheringSidestep_P\.(pak|utoc|ucas)$') { throw 'ANIMATION_PATH: 非法动画目标。' }
        $source = Join-Path $assetStage ([IO.Path]::GetFileName($asset.relative))
        if (-not (Test-Path -LiteralPath $source -PathType Leaf) -or (Get-Sha256 $source) -ne $asset.sha256) { throw 'ANIMATION_HASH: 动画缺失或校验失败。' }
        Add-MenuWrite $context $Root $asset.relative $source
    }
    return $context
}

function Commit-ModMenu($Context, $Root, $Record) {
    $menuBackup = Join-Path $Record 'menu-before'
    foreach ($write in $Context.writes) {
        Assert-MenuPath $Root $write.target
        $current = $null
        if (Test-Path -LiteralPath $write.target -PathType Leaf) { $current = Get-Sha256 $write.target }
        if ($current -ne $write.before) { throw 'MODMENU_CHANGED: 安装准备期间菜单文件改变，已停止。' }
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($write.target)) | Out-Null
        if ($write.before) {
            $backup = Join-Path $menuBackup (Get-MenuBackupName $write.relative)
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($backup)) | Out-Null
            [IO.File]::Move($write.target, $backup)
            $write.previousMoved = $true
        }
        [IO.File]::Move($write.source, $write.target)
        $write.committed = $true
        if ((Get-Sha256 $write.target) -ne $write.after) { throw 'MODMENU_VERIFY: 菜单文件读回失败。' }
    }
    @($Context.writes | Select-Object relative,before,after) | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $Record 'menu-files.json') -Encoding UTF8
}

function Undo-ModMenu($Context, $Root, $Record) {
    $failures = @()
    foreach ($write in @($Context.writes | Select-Object -Last $Context.writes.Count) | Sort-Object relative -Descending) {
        try {
        Assert-MenuPath $Root $write.target
        if ($write.committed) {
            if ((Get-Sha256 $write.target) -ne $write.after) { throw 'MODMENU_ROLLBACK_CONFLICT: 菜单文件已被外部程序修改，保留现场。' }
            $failed = Join-Path (Join-Path $Record 'menu-failed') (Get-MenuBackupName $write.relative)
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($failed)) | Out-Null
            [IO.File]::Move($write.target, $failed)
        }
        if ($write.previousMoved) { [IO.File]::Move((Join-Path (Join-Path $Record 'menu-before') (Get-MenuBackupName $write.relative)), $write.target) }
        } catch { $failures += $write.relative }
    }
    if ($failures.Count) { throw ('MODMENU_ROLLBACK_CONFLICT: 已尽力恢复其余文件，以下文件需要核对备份：'+($failures -join ', ')) }
}

function Restore-ModMenuPlugin($Root, $Record) {
    $receipt = Join-Path $Record 'menu-files.json'
    if (-not (Test-Path -LiteralPath $receipt -PathType Leaf)) { throw 'MODMENU_ROLLBACK: 缺少文件回执。' }
    Assert-MenuPath $Record $receipt
    $records = Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json
    $owned = @("ProjectPBZ/Content/JavaScript/PBZModsMenu/Mods/$modName/main.js") + @($menuSchema.externalFiles | ForEach-Object { $_.relative })
    $moves = New-Object System.Collections.ArrayList
    foreach ($relative in $owned) {
        $write = @($records | Where-Object relative -EQ $relative)
        if ($write.Count -ne 1) { throw 'MODMENU_ROLLBACK: 文件回执不完整。' }
        $target = Join-Path $Root $relative
        Assert-MenuPath $Root $target
        if ((Get-Sha256 $target) -ne $write[0].after) { throw 'MODMENU_ROLLBACK_CONFLICT: 目标已改变，停止回滚。' }
        $old = Join-Path (Join-Path $Record 'menu-before') (Get-MenuBackupName $relative)
        Assert-MenuPath $Record $old
        if ($write[0].before -and ((Get-Sha256 $old) -ne $write[0].before)) { throw 'MODMENU_ROLLBACK: 备份校验失败。' }
        $after = Join-Path (Join-Path $Record 'external-after-rollback') (Get-MenuBackupName $relative)
        if (Test-Path -LiteralPath $after) { throw 'MODMENU_ROLLBACK: 回滚目标已存在。' }
        $moves.Add([pscustomobject]@{target=$target; old=$old; after=$after; before=$write[0].before; moved=$false; restored=$false}) | Out-Null
    }
    try {
        foreach ($move in $moves) {
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($move.after)) | Out-Null
            [IO.File]::Move($move.target,$move.after); $move.moved=$true
            if ($move.before) { [IO.File]::Move($move.old,$move.target); $move.restored=$true }
        }
    } catch { Undo-ExternalRestore $moves; throw }
    return ,$moves
}

function Undo-ExternalRestore($Moves) {
    for ($i=$Moves.Count-1; $i -ge 0; $i--) {
        $move=$Moves[$i]
        if ($move.restored) { [IO.File]::Move($move.target,$move.old) }
        if ($move.moved) { [IO.File]::Move($move.after,$move.target) }
    }
}
