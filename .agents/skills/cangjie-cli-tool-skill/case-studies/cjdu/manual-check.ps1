# ============================================================================
# manual-check.ps1 —— cjdu CLI 手动检查脚本（逐步演进，可交互暂停）
# ============================================================================
# 用法：
#   交互逐步走：  powershell -NoProfile -ExecutionPolicy Bypass -File .\manual-check.ps1
#   一次性跑完：  powershell -NoProfile -ExecutionPolicy Bypass -File .\manual-check.ps1 -NonInteractive
#
# 目标二进制：.\target\release\bin\cjdu.exe（段 1 现场构建）
# 每条命令运行后显示：实际 stdout / stderr / exit / 每条断言 ✓/✗ / 段末 PASS/FAIL/SKIP
# 段间 Read-Host 暂停（-NonInteractive 跳过）
# ============================================================================

param(
    [switch]$NonInteractive    # 跳过段间暂停
)

$ErrorActionPreference = 'Stop'

$script:projectRoot = $PSScriptRoot
$script:workRoot     = Join-Path $env:TEMP ("cjdu-manual-check-" + [guid]::NewGuid().ToString("N"))
$script:exe          = Join-Path $script:projectRoot 'target\release\bin\cjdu.exe'
$script:buildOk      = $false

$script:passed = 0
$script:failed = 0
$script:skipped = 0

function Show-Section($n, $title) {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Magenta
    Write-Host "  段 $n ：$title" -ForegroundColor Magenta
    Write-Host "============================================================" -ForegroundColor Magenta
}

function Pause-IfInteractive {
    if (-not $script:NonInteractive) {
        Write-Host ""
        Write-Host "(按 Enter 继续下一段)" -ForegroundColor DarkGray
        Read-Host | Out-Null
    }
}

# 按 cjdu 语义计算预期大小：只计普通文件，跳过符号链接/联接，硬链接按路径计数。
function Get-ExpectedSize($path) {
    $item = Get-Item -LiteralPath $path -Force
    if ($item -is [System.IO.FileInfo]) {
        if ($item.LinkType) { return [int64]0 }    # 符号链接文件 → 0
        return [int64]$item.Length
    }
    if ($item -is [System.IO.DirectoryInfo]) {
        $sum = [int64]0
        Get-ChildItem -LiteralPath $path -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
            if (-not $_.LinkType) { $sum += [int64]$_.Length }    # 跳过符号链接文件
        }
        return $sum
    }
    return [int64](-1)
}

# 统一调用模板：显示命令、捕获 stdout/stderr/exit、与预期逐条比对、记 PASS/FAIL/SKIP。
function Run-Cjdu {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string[]]$CliArgs = @(),
        [int]$ExpectExit = -999,                 # -999 = 不检查
        [string]$ExpectStdout = $null,            # 精确匹配；null = 不检查
        [string]$ExpectStdoutMatch = $null,       # 正则匹配
        [string]$ExpectStderrMatch = $null,       # 正则匹配
        [switch]$Skip                             # 标记为 SKIP
    )
    Write-Host ""
    Write-Host "  ▶ $Name" -ForegroundColor Cyan
    $display = if ($CliArgs.Count -eq 0) { "(无参数)" } else { ($CliArgs -join ' ') }
    Write-Host "    cmd: cjdu $display" -ForegroundColor DarkGray

    $outFile = Join-Path $script:workRoot '.mc_out.txt'
    $errFile = Join-Path $script:workRoot '.mc_err.txt'
    $ea = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $script:exe @CliArgs 1>$outFile 2>$errFile
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $ea
    }
    $stdout = if (Test-Path $outFile) { [IO.File]::ReadAllText($outFile).TrimEnd("`r","`n") } else { '' }
    $stderr = if (Test-Path $errFile) { [IO.File]::ReadAllText($errFile).TrimEnd("`r","`n") } else { '' }

    Write-Host "    stdout: '$stdout'"
    if ($stderr) { Write-Host "    stderr: '$stderr'" -ForegroundColor Yellow } else { Write-Host "    stderr: (空)" }
    Write-Host "    exit:   $exitCode"

    if ($Skip) {
        $script:skipped++
        Write-Host "    [SKIP] $Name（已知平台限制）" -ForegroundColor Yellow
        return
    }
    $ok = $true
    if ($ExpectExit -ne -999) {
        if ($exitCode -ne $ExpectExit) { $ok = $false; Write-Host "    ✗ 期望 exit=$ExpectExit" -ForegroundColor Red }
        else { Write-Host "    ✓ exit=$ExpectExit" -ForegroundColor DarkGreen }
    }
    # 用 PSBoundParameters.ContainsKey 判断参数是否被显式传入，
    # 不能用 $null 判断——PowerShell 的 [string] 类型会把 $null 默认值强转成 ''，
    # 导致"未传该参数"和"传了空串"无法区分，所有非空 stdout 的测试都会误判 FAIL。
    if ($PSBoundParameters.ContainsKey('ExpectStdout')) {
        if ($stdout -ne $ExpectStdout) { $ok = $false; Write-Host "    ✗ 期望 stdout='$ExpectStdout'" -ForegroundColor Red }
        else { Write-Host "    ✓ stdout 精确匹配" -ForegroundColor DarkGreen }
    }
    if ($PSBoundParameters.ContainsKey('ExpectStdoutMatch')) {
        if ($stdout -notmatch $ExpectStdoutMatch) { $ok = $false; Write-Host "    ✗ 期望 stdout 匹配 /$ExpectStdoutMatch/" -ForegroundColor Red }
        else { Write-Host "    ✓ stdout 匹配 /$ExpectStdoutMatch/" -ForegroundColor DarkGreen }
    }
    if ($PSBoundParameters.ContainsKey('ExpectStderrMatch')) {
        if ($stderr -notmatch $ExpectStderrMatch) { $ok = $false; Write-Host "    ✗ 期望 stderr 匹配 /$ExpectStderrMatch/" -ForegroundColor Red }
        else { Write-Host "    ✓ stderr 匹配 /$ExpectStderrMatch/" -ForegroundColor DarkGreen }
    }
    if ($ok) { $script:passed++; Write-Host "    [PASS] $Name" -ForegroundColor Green }
    else { $script:failed++; Write-Host "    [FAIL] $Name" -ForegroundColor Red }
}

# 准备工作目录
New-Item -ItemType Directory -Path $script:workRoot | Out-Null

try {

    # ═══ 段 0：环境准备 ═══
    Show-Section 0 "环境准备"
    $home0 = $env:CANGJIE_HOME
    Write-Host "  当前 CANGJIE_HOME: $home0"
    $compilerVersion = & cjc --version
    $compilerExit = $LASTEXITCODE
    $packageManagerVersion = & cjpm --version
    if ($compilerExit -ne 0 -or $LASTEXITCODE -ne 0 -or
        ($compilerVersion -join ' ') -notmatch '\b1\.0\.5\b' -or
        ($packageManagerVersion -join ' ') -notmatch '\b1\.0\.5\b') {
        throw 'Load the Cangjie 1.0.5 SDK before running this check.'
    }
    $compilerVersion | Write-Host
    $packageManagerVersion | Write-Host
    Pause-IfInteractive

    # ═══ 段 1：构建 ═══
    Show-Section 1 "构建 cjdu"
    Push-Location $script:projectRoot
    try {
        & cjpm build -o cjdu
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $script:exe)) {
            $script:buildOk = $true
            Write-Host "  ✓ 构建成功，产物：$script:exe" -ForegroundColor Green
            $script:passed++
        } else {
            Write-Host "  ✗ 构建失败（exit=$LASTEXITCODE），后续段跳过" -ForegroundColor Red
            $script:failed++
        }
    } finally { Pop-Location }
    Pause-IfInteractive

    if ($script:buildOk) {

    # ═══ 段 2：基础扫描 ═══
    Show-Section 2 "基础扫描（单文件 / 目录 / 易读 / 默认路径 / help / version）"

    $f = Join-Path $script:projectRoot 'src\main.cj'
    $expF = Get-ExpectedSize $f
    Run-Cjdu -Name "单文件 main.cj" -CliArgs @($f) -ExpectExit 0 -ExpectStdout "$expF`t$f"

    $d = Join-Path $script:projectRoot 'src'
    $expD = Get-ExpectedSize $d
    Run-Cjdu -Name "递归目录 src（十进制）" -CliArgs @($d) -ExpectExit 0 -ExpectStdout "$expD`t$d"

    Run-Cjdu -Name "递归目录 src（-h 易读）" -CliArgs @('-h',$d) -ExpectExit 0 -ExpectStdoutMatch '^\d+(\.\d+)?\s+(B|KiB|MiB|GiB|TiB|PiB)\t'

    Run-Cjdu -Name "递归目录 src（--human-readable）" -CliArgs @('--human-readable',$d) -ExpectExit 0 -ExpectStdoutMatch '^\d+(\.\d+)?\s+(B|KiB|MiB|GiB|TiB|PiB)\t'

    Push-Location $d
    Run-Cjdu -Name "默认路径 . = src" -CliArgs @() -ExpectExit 0 -ExpectStdout "$expD`t."
    Pop-Location

    Push-Location $d
    Run-Cjdu -Name "默认路径 -h ." -CliArgs @('-h') -ExpectExit 0 -ExpectStdoutMatch '^\d+(\.\d+)?\s+(B|KiB|MiB|GiB|TiB|PiB)\t\.\s*$'
    Pop-Location

    Run-Cjdu -Name "--help" -CliArgs @('--help') -ExpectExit 0 -ExpectStdoutMatch '^Usage: cjdu' -ExpectStderrMatch '^$'

    Run-Cjdu -Name "--version" -CliArgs @('--version') -ExpectExit 0 -ExpectStdout 'cjdu 0.1.0' -ExpectStderrMatch '^$'

    Pause-IfInteractive

    # ═══ 段 3：退出码三件套（错误路径）═══
    Show-Section 3 "退出码三件套（stdout 空 + stderr 诊断 + 非零退出码）"

    Run-Cjdu -Name "缺失路径 → exit 1" -CliArgs @((Join-Path $script:workRoot 'missing')) -ExpectExit 1 -ExpectStdoutMatch '^$' -ExpectStderrMatch 'cannot inspect'

    Run-Cjdu -Name "未知选项 → exit 2" -CliArgs @('--unknown') -ExpectExit 2 -ExpectStdoutMatch '^$' -ExpectStderrMatch 'argument error'

    Run-Cjdu -Name "多路径 → exit 2" -CliArgs @('a','b') -ExpectExit 2 -ExpectStdoutMatch '^$' -ExpectStderrMatch 'at most one PATH'

    # 空串参数边界：PS 5.1 调用原生 exe 时会丢弃空串 argv，无法在进程级可靠触发；
    # 该边界由 cjpm test 的 rejectsInvalidArguments 单元测试覆盖（parseOptions([""])）。
    Write-Host ""
    Write-Host "  ▶ 空串参数 → exit 2（由单元测试覆盖）" -ForegroundColor Cyan
    Write-Host "    [SKIP] PS 5.1 无法可靠传空串 argv；由 cjpm test 的 rejectsInvalidArguments 覆盖" -ForegroundColor Yellow
    $script:skipped++

    Run-Cjdu -Name "help+version 冲突 → exit 2" -CliArgs @('--help','--version') -ExpectExit 2 -ExpectStdoutMatch '^$' -ExpectStderrMatch 'cannot be used together'

    Run-Cjdu -Name "help+path 冲突 → exit 2" -CliArgs @('--help','somepath') -ExpectExit 2 -ExpectStdoutMatch '^$'

    Run-Cjdu -Name "-h+version 冲突 → exit 2" -CliArgs @('-h','--version') -ExpectExit 2 -ExpectStdoutMatch '^$'

    Pause-IfInteractive

    # ═══ 段 4：特殊路径（小夹具）═══
    Show-Section 4 "特殊路径（空目录 / 空格 / -- 与前导-）"

    $empty = Join-Path $script:workRoot 'empty'
    New-Item -ItemType Directory -Path $empty | Out-Null
    Run-Cjdu -Name "空目录 → 0" -CliArgs @($empty) -ExpectExit 0 -ExpectStdout "0`t$empty"

    $sp = Join-Path $script:workRoot 'file with spaces.bin'
    [IO.File]::WriteAllBytes($sp, [byte[]](1..17))
    Run-Cjdu -Name "空格路径（17 字节）" -CliArgs @($sp) -ExpectExit 0 -ExpectStdout "17`t$sp"

    $ld = Join-Path $script:workRoot '-leading.bin'
    [IO.File]::WriteAllBytes($ld, [byte[]](1..19))
    Push-Location $script:workRoot
    Run-Cjdu -Name "-- 与 -leading.bin（19 字节）" -CliArgs @('--','-leading.bin') -ExpectExit 0 -ExpectStdout "19`t-leading.bin"
    Pop-Location

    Pause-IfInteractive

    # ═══ 段 5：文件系统边界 ═══
    Show-Section 5 "文件系统边界（隐藏 / 中文子项 / 硬链接 / 联接 / 符号链接）"

    $edge = Join-Path $script:workRoot 'edge'
    New-Item -ItemType Directory -Path $edge | Out-Null
    [IO.File]::WriteAllBytes("$edge\.hidden.bin", [byte[]](1..5))
    [IO.File]::WriteAllBytes("$edge\top.bin", [byte[]](1..3))
    Run-Cjdu -Name "隐藏文件被统计（5+3=8）" -CliArgs @($edge) -ExpectExit 0 -ExpectStdout "8`t$edge"

    $cn = Join-Path $edge '子目录'
    New-Item -ItemType Directory -Path $cn | Out-Null
    [IO.File]::WriteAllBytes("$cn\中文.bin", [byte[]](1..11))
    Run-Cjdu -Name "中文子项被统计（8+11=19）" -CliArgs @($edge) -ExpectExit 0 -ExpectStdout "19`t$edge"

    $hl = Join-Path $script:workRoot 'hardlink'
    New-Item -ItemType Directory -Path $hl | Out-Null
    $hsrc = Join-Path $hl 'source.bin'
    [IO.File]::WriteAllBytes($hsrc, [byte[]](1..8))
    try {
        New-Item -ItemType HardLink -Path (Join-Path $hl 'alias.bin') -Target $hsrc | Out-Null
        Run-Cjdu -Name "硬链接按路径计数（8+8=16，不去重）" -CliArgs @($hl) -ExpectExit 0 -ExpectStdout "16`t$hl"
    } catch {
        Write-Host "    跳过：无法创建硬链接 — $($_.Exception.Message)" -ForegroundColor Yellow
        $script:skipped++
    }

    $jr = Join-Path $script:workRoot 'junction'
    $jtarget = Join-Path $script:workRoot 'jtarget'
    New-Item -ItemType Directory -Path $jr | Out-Null
    New-Item -ItemType Directory -Path $jtarget | Out-Null
    [IO.File]::WriteAllBytes("$jr\counted.bin", [byte[]](1..4))
    [IO.File]::WriteAllBytes("$jtarget\must-not-be-followed.bin", [byte[]](1..100))
    $jpath = Join-Path $jr 'jn'
    try {
        New-Item -ItemType Junction -Path $jpath -Target $jtarget | Out-Null
        Run-Cjdu -Name "目录联接不跟随（只计 4，不跟随目标的 100）" -CliArgs @($jr) -ExpectExit 0 -ExpectStdout "4`t$jr"
    } catch {
        Write-Host "    跳过：无法创建联接 — $($_.Exception.Message)" -ForegroundColor Yellow
        $script:skipped++
    } finally {
        if (Test-Path $jpath) { [IO.Directory]::Delete($jpath) }
    }

    $fl = Join-Path $jr 'filelink.bin'
    try {
        New-Item -ItemType SymbolicLink -Path $fl -Target "$jtarget\must-not-be-followed.bin" -ErrorAction Stop | Out-Null
        Run-Cjdu -Name "文件符号链接不跟随（仍只 4）" -CliArgs @($jr) -ExpectExit 0 -ExpectStdout "4`t$jr"
    } catch {
        Write-Host "    跳过：无法创建文件符号链接（需权限）— $($_.Exception.Message)" -ForegroundColor Yellow
        $script:skipped++
    } finally {
        if (Test-Path $fl) { [IO.File]::Delete($fl) }
    }

    Pause-IfInteractive

    # ═══ 段 6：部分成功契约（ACL）═══
    Show-Section 6 "部分成功契约（stdout 部分 + stderr 诊断 + exit 1）"

    $partial = Join-Path $script:workRoot 'partial'
    $denied = Join-Path $partial 'denied'
    New-Item -ItemType Directory -Path $denied -Force | Out-Null
    [IO.File]::WriteAllBytes("$partial\visible.bin", [byte[]](1..9))
    [IO.File]::WriteAllBytes("$denied\hidden.bin", [byte[]](1..20))
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    & icacls.exe $denied /deny "${me}:(OI)(CI)(RX)" | Out-Null
    if ($LASTEXITCODE -eq 0) {
        Run-Cjdu -Name "ACL 部分成功（stdout=9 + stderr 诊断 + exit 1）" -CliArgs @($partial) -ExpectExit 1 -ExpectStdout "9`t$partial" -ExpectStderrMatch 'scan incomplete'
        & icacls.exe $denied /remove:d $me | Out-Null
    } else {
        Write-Host "    跳过：icacls 无法设置 ACL" -ForegroundColor Yellow
        $script:skipped++
    }

    Pause-IfInteractive

    # ═══ 段 7：自洽性交叉验证 ═══
    Show-Section 7 "自洽性交叉验证（十进制与易读互算）"

    $docs = Join-Path $script:projectRoot 'docs'
    $expDocs = Get-ExpectedSize $docs
    Run-Cjdu -Name "docs 十进制" -CliArgs @($docs) -ExpectExit 0 -ExpectStdout "$expDocs`t$docs"
    Run-Cjdu -Name "docs -h（与上面十进制对照）" -CliArgs @('-h',$docs) -ExpectExit 0 -ExpectStdoutMatch '^\d+(\.\d+)?\s+(B|KiB|MiB|GiB|TiB|PiB)\t'

    Run-Cjdu -Name "main.cj -h（与段 2 单文件十进制对照）" -CliArgs @('-h',$f) -ExpectExit 0 -ExpectStdoutMatch '^\d+(\.\d+)?\s+(B|KiB|MiB|GiB|TiB|PiB)\t'

    Pause-IfInteractive

    } # end if buildOk

} finally {
    # 清理工作目录
    if (Test-Path -LiteralPath $script:workRoot) {
        Remove-Item -Recurse -Force -LiteralPath $script:workRoot -ErrorAction SilentlyContinue
    }
}

# 汇总
Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  汇总：passed=$script:passed  failed=$script:failed  skipped=$script:skipped" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
if ($script:failed -gt 0) { exit 1 }
exit 0
