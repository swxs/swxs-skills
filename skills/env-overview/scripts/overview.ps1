# 只读盘点当前 Windows 环境，向标准输出打印一览表 Markdown。
# 由 overview.bat 调用。也可: powershell -NoProfile -File scripts/overview.ps1 --env WSL

param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ArgsRest
)

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$SkillDir = Split-Path -Parent $PSScriptRoot
$CatalogPath = Join-Path $SkillDir "catalog.conf"
$Requested = ""
if ($ArgsRest -and $ArgsRest.Count -ge 1) {
    if ($ArgsRest[0] -eq "--env") {
        $Requested = (($ArgsRest | Select-Object -Skip 1) -join " ").Trim()
    } else {
        $Requested = ($ArgsRest -join " ").Trim()
    }
}

$Sections = @("系统", "运行时", "包管理器", "命令行工具", "容器", "编辑器", "其他")

function Read-Catalog {
    if (-not (Test-Path -LiteralPath $CatalogPath)) {
        Write-Error "找不到配置: $CatalogPath"
        exit 1
    }
    $items = @()
    $miss = @()
    foreach ($raw in Get-Content -LiteralPath $CatalogPath -Encoding UTF8) {
        $line = $raw.Trim()
        if (-not $line -or $line.StartsWith("#")) { continue }
        $parts = $line.Split("|")
        if ($parts.Count -lt 2) { continue }
        switch ($parts[0]) {
            "item" {
                $items += [pscustomobject]@{
                    Section = $parts[1]
                    Name    = $parts[2]
                    Cmds    = @($parts[3].Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                    VersionArgs = @($parts[4].Split(" ", [System.StringSplitOptions]::RemoveEmptyEntries))
                    Flags   = if ($parts.Count -ge 6) { $parts[5] } else { "" }
                }
            }
            "miss" {
                $miss += [pscustomobject]@{
                    Kind = "miss"; Section = $parts[1]; MissName = $parts[2]; FoundName = $parts[3]; Dep = ""
                }
            }
            "miss-if" {
                $miss += [pscustomobject]@{
                    Kind = "miss-if"; Section = $parts[1]; MissName = $parts[2]; FoundName = $parts[3]; Dep = $parts[4]
                }
            }
        }
    }
    return @{ Items = $items; Miss = $miss }
}

function Invoke-Cmd {
    param(
        [string]$File,
        [string[]]$ArgumentList = @(),
        [int]$TimeoutSec = 20
    )
    try {
        $out = & $File @ArgumentList 2>&1
        $code = $LASTEXITCODE
        if ($null -eq $code) { $code = 0 }
        $text = ($out | ForEach-Object { "$_" }) -join "`n"
        return @{ Ok = ($code -eq 0); StdOut = $text.Trim(); Code = $code }
    } catch {
        return @{ Ok = $false; StdOut = ""; Code = -1 }
    }
}

function Find-All {
    param([string]$Cmd)
    $r = Invoke-Cmd -File "where.exe" -ArgumentList @($Cmd)
    if (-not $r.Ok -or -not $r.StdOut) { return @() }
    $found = @($r.StdOut -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $noCmd = @{}
    foreach ($item in $found) {
        if (-not $item.ToLower().EndsWith(".cmd")) { $noCmd[$item.ToLower()] = $true }
    }
    return @($found | Where-Object {
        $lower = $_.ToLower()
        if (-not $lower.EndsWith(".cmd")) { return $true }
        return -not $noCmd.ContainsKey($lower.Substring(0, $lower.Length - 4))
    })
}

function Extract-Version {
    param([string]$Text)
    if (-not $Text) { return "-" }
    $first = ($Text -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
    if (-not $first) { return "-" }
    if ($first -match '(\d+\.\d+(?:\.\d+)?(?:[.-][A-Za-z0-9]+)*)') { return $Matches[1] }
    if ($first.Length -gt 80) { return $first.Substring(0, 80) }
    return $first
}

function Read-Version {
    param($Item, [string]$ExePath)
    $command = $ExePath
    if (-not ($ExePath -match '\.(exe|cmd|bat)$') -and (Test-Path -LiteralPath ($ExePath + ".cmd"))) {
        $command = $ExePath + ".cmd"
    }
    $r = Invoke-Cmd -File $command -ArgumentList $Item.VersionArgs
    $text = $r.StdOut
    if ($ExePath -match '(?i)windowsapps[\\/]python') {
        if (-not $r.Ok -or $text -notmatch '\d+\.\d+' -or $text -match '(?i)microsoft store|Python was not found|not found') {
            return $null
        }
    }
    if (-not $text) { return "-" }
    if (-not $r.Ok -and $text -notmatch '\d+\.\d+') { return "-" }
    return Extract-Version $text
}

function Get-WingetIndex {
    $r = Invoke-Cmd -File "winget" -ArgumentList @("list", "--disable-interactivity", "--accept-source-agreements") -TimeoutSec 45
    $rows = @()
    if (-not $r.StdOut) { return $rows }
    foreach ($line in ($r.StdOut -split "`r?`n")) {
        $t = $line.Trim()
        if (-not $t -or $t -match '^(名称|Name)\b' -or $t -match '^-+$') { continue }
        $parts = [regex]::Split($t, '\s{2,}')
        if ($parts.Count -lt 2) { continue }
        $rows += [pscustomobject]@{ Name = $parts[0]; Id = $parts[1] }
    }
    return $rows
}

function Get-Source {
    param([string]$ExePath, $WingetIndex)
    $base = [System.IO.Path]::GetFileNameWithoutExtension($ExePath).ToLower()
    foreach ($row in $WingetIndex) {
        if ($row.Id.ToLower().Contains($base) -or $row.Name.ToLower().Contains($base)) { return "winget" }
    }
    if ($ExePath -match '(?i)nvm') { return "nvm" }
    if ($ExePath -match '(?i)\\\.local\\bin\\') { return "~/.local/bin" }
    if ($ExePath -match '(?i)windowsapps') { return "WindowsApps" }
    if ($ExePath -match '(?i)program files') { return "安装程序" }
    if ($ExePath) { return "PATH" }
    return "-"
}

function Escape-Cell {
    param([string]$Value)
    if ($null -eq $Value -or $Value -eq "") { return "-" }
    return ($Value -replace '\|', '\|')
}

function Get-WslInfo {
    $status = Invoke-Cmd -File "wsl.exe" -ArgumentList @("--status")
    if (-not $status.Ok) { return @{ Available = $false; Distros = @(); Path = "" } }
    $listed = Invoke-Cmd -File "wsl.exe" -ArgumentList @("-l", "-v")
    $distros = @()
    if ($listed.StdOut) {
        foreach ($raw in ($listed.StdOut -split "`r?`n")) {
            $line = ($raw -replace '^\s*\*\s*', '').Trim()
            if (-not $line -or $line -match '^(NAME|名称)\b') { continue }
            $parts = @($line -split '\s+' | Where-Object { $_ })
            if ($parts.Count -lt 3) { continue }
            $version = $parts[-1]
            $name = ($parts[0..($parts.Count - 3)] -join " ")
            if ($name -and $version -match '^\d+$') {
                $distros += [pscustomobject]@{ Name = $name; Version = $version }
            }
        }
    }
    $wslPath = (Find-All "wsl" | Select-Object -First 1)
    if (-not $wslPath) { $wslPath = "C:\Windows\System32\wsl.exe" }
    return @{ Available = $true; Distros = $distros; Path = $wslPath }
}

function Convert-ToWslPath {
    param([string]$WindowsPath)
    $full = [System.IO.Path]::GetFullPath($WindowsPath)
    if ($full -match '^([A-Za-z]):\\(.*)$') {
        return "/mnt/$($Matches[1].ToLower())/$($Matches[2] -replace '\\', '/')"
    }
    return ($full -replace '\\', '/')
}

function Resolve-Target {
    param([string]$Text, $Wsl)
    if (-not $Text) { return @{ Type = "local" } }
    $lower = $Text.ToLower()
    if ($Text -match '(?i)windows|win32' -and $Text -notmatch '(?i)wsl|ubuntu|linux') {
        return @{ Type = "local" }
    }
    if ($Text -match '(?i)macos|darwin|\bmac\b') {
        return @{ Type = "missing"; Message = "找不到环境: $Text" }
    }
    if ($Text -match '(?i)\blinux\b' -and $Text -notmatch '(?i)wsl|ubuntu') {
        return @{ Type = "missing"; Message = "找不到环境: $Text" }
    }
    $wantsWsl = $Text -match '(?i)wsl|ubuntu'
    foreach ($d in $Wsl.Distros) {
        if ($lower.Contains($d.Name.ToLower())) { $wantsWsl = $true }
    }
    if ($wantsWsl) {
        if (-not $Wsl.Available) { return @{ Type = "missing"; Message = "找不到环境: $Text" } }
        $distro = $Wsl.Distros | Where-Object { $lower.Contains($_.Name.ToLower()) } | Select-Object -First 1
        if (-not $distro -and $Text -match '(?i)wsl' -and $Wsl.Distros.Count -gt 0) { $distro = $Wsl.Distros[0] }
        if (-not $distro -and $Wsl.Distros.Count -eq 1) { $distro = $Wsl.Distros[0] }
        if (-not $distro) { return @{ Type = "missing"; Message = "找不到环境: $Text" } }
        return @{ Type = "wsl"; Distro = $distro.Name }
    }
    return @{ Type = "missing"; Message = "找不到环境: $Text" }
}

$catalog = Read-Catalog
$wsl = Get-WslInfo
$target = Resolve-Target -Text $Requested -Wsl $wsl

if ($target.Type -eq "missing") {
    Write-Output $target.Message
    exit 2
}

if ($target.Type -eq "wsl") {
    $sh = Convert-ToWslPath (Join-Path $PSScriptRoot "overview.sh")
    $arg = "bash '$sh' --env WSL"
    & wsl.exe -d $target.Distro -- bash -lc $arg
    exit $LASTEXITCODE
}

$wingetIndex = Get-WingetIndex
$found = New-Object 'System.Collections.Generic.HashSet[string]'
$tables = @{}

$os = Get-CimInstance Win32_OperatingSystem
$tables["系统"] = @(
    [pscustomobject]@{ Name = "Windows"; Version = "$($os.Caption) $($os.Version)"; Path = "-"; Source = "系统" }
)

foreach ($section in $Sections) {
    if ($section -eq "系统") { continue }
    $rows = @()
    try {
        foreach ($item in ($catalog.Items | Where-Object { $_.Section -eq $section })) {
            $seen = @{}
            foreach ($cmd in $item.Cmds) {
                foreach ($exe in (Find-All $cmd)) {
                    $key = $exe.ToLower()
                    if ($seen.ContainsKey($key)) { continue }
                    $seen[$key] = $true
                    $version = Read-Version -Item $item -ExePath $exe
                    if ($null -eq $version) { continue }
                    $rows += [pscustomobject]@{
                        Name = $item.Name
                        Version = $version
                        Path = $exe
                        Source = Get-Source -ExePath $exe -WingetIndex $wingetIndex
                    }
                    [void]$found.Add($item.Name)
                }
            }
        }
    } catch {
        $rows = @([pscustomobject]@{ Name = "查询失败"; Version = "-"; Path = "-"; Source = "-" })
    }
    $tables[$section] = $rows
}

if ($wsl.Available) {
    $ver = "-"
    if ($wsl.Distros.Count -gt 0) {
        $ver = (($wsl.Distros | ForEach-Object { "$($_.Name) (WSL $($_.Version))" }) -join ", ")
    }
    $tables["命令行工具"] += [pscustomobject]@{
        Name = "wsl"; Version = $ver; Path = $wsl.Path; Source = "WSL"
    }
    [void]$found.Add("wsl")
}

function Get-Missing {
    param([string]$Section)
    $names = @()
    foreach ($rule in ($catalog.Miss | Where-Object { $_.Section -eq $Section })) {
        if ($rule.Kind -eq "miss") {
            if (-not $found.Contains($rule.FoundName)) { $names += $rule.MissName }
        } elseif ($rule.Kind -eq "miss-if") {
            if ($found.Contains($rule.Dep) -and -not $found.Contains($rule.FoundName)) { $names += $rule.MissName }
        }
    }
    return $names
}

Write-Output "# 环境一览表"
Write-Output ""
Write-Output "当前环境: Windows"
Write-Output ""
foreach ($section in $Sections) {
    Write-Output "## $section"
    Write-Output ""
    Write-Output "| 名称 | 版本 | 路径 | 来路 |"
    Write-Output "| --- | --- | --- | --- |"
    foreach ($row in @($tables[$section])) {
        Write-Output ("| {0} | {1} | {2} | {3} |" -f (Escape-Cell $row.Name), (Escape-Cell $row.Version), (Escape-Cell $row.Path), (Escape-Cell $row.Source))
    }
    Write-Output ""
    if ($section -ne "系统") {
        $miss = @(Get-Missing $section)
        if ($miss.Count -gt 0) {
            Write-Output ("未安装: " + ($miss -join ", "))
            Write-Output ""
        }
    }
}
