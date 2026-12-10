# ============================================================================
# stress.ps1 —— 压力检查（已测下限，不是性能承诺）
# ============================================================================
# 目的：给出当前实现在"深目录"和"宽目录"下的已测下限，确认递归与累计在大体量下
#       仍然准确，且 stderr 保持干净。
#
# 两个场景：
#   1. 深度：嵌套 Depth 层目录，最深处放一个 7 字节文件 → 断言合计 = 7
#   2. 宽度：一个目录下 FileCount 个 1 字节文件 → 断言合计 = FileCount
#
# 注意：
#   • 结果只记录本机现象，不构成跨机器性能承诺（见 DEVELOPMENT_NOTES 增量 6 第 12 条）
#   • 是否从递归改为显式栈，应由更深测试和真实 workload 决定
#   • 脚本内部会自己 cjpm build，不需先手动编译
# ============================================================================

param(
    [ValidateRange(1, 100)]
    [int]$Depth = 80,              # 默认 80 层（已验证下限）

    [ValidateRange(1, 20000)]
    [int]$FileCount = 5000         # 默认 5000 个文件
)

$ErrorActionPreference = 'Stop'

# 工作目录限定在 tests\.stress-work 下，并校验路径，防止误删别处。
$projectRoot = Split-Path -Parent $PSScriptRoot
$workRoot = Join-Path $PSScriptRoot '.stress-work'
$expectedWorkRoot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot 'tests\.stress-work'))
if ([System.IO.Path]::GetFullPath($workRoot) -ne $expectedWorkRoot) {
    throw "Refusing to use unexpected stress-test directory: $workRoot"
}

# 启动真实 cjdu.exe 子进程，分别捕获 stdout/stderr/exit。
function Invoke-Cjdu([string]$path) {
    $stdoutFile = Join-Path $workRoot '.stdout.txt'
    $stderrFile = Join-Path $workRoot '.stderr.txt'
    # 原生程序的 stderr 在 PS5 + Stop 下会被当终止错误，这里临时切 Continue。
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $script:cjduExe $path 1> $stdoutFile 2> $stderrFile
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    return [pscustomobject]@{
        ExitCode = $exitCode
        Stdout = [System.IO.File]::ReadAllText($stdoutFile).TrimEnd("`r", "`n")
        Stderr = [System.IO.File]::ReadAllText($stderrFile).TrimEnd("`r", "`n")
    }
}

try {
    # 先构建产品（脚本自给自足，不依赖外部已编译的 exe）。
    Push-Location $projectRoot
    try {
        & cjpm build -o cjdu
        if ($LASTEXITCODE -ne 0) {
            throw "cjpm build -o cjdu failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    $script:cjduExe = Join-Path $projectRoot 'target\release\bin\cjdu.exe'
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -Recurse -Force -LiteralPath $workRoot
    }
    New-Item -ItemType Directory -Path $workRoot | Out-Null

    # ── 场景 1：深目录树 ──────────────────────────────────────────────
    # 嵌套 Depth 层 d\d\d...，最深处放 bottom.bin（7 字节）。
    # 断言：合计 = 7、exit 0、stderr 空。
    $deepRoot = Join-Path $workRoot 'deep'
    $cursor = $deepRoot
    New-Item -ItemType Directory -Path $cursor | Out-Null
    for ($index = 0; $index -lt $Depth; $index++) {
        $cursor = Join-Path $cursor 'd'
        New-Item -ItemType Directory -Path $cursor | Out-Null
    }
    [System.IO.File]::WriteAllBytes((Join-Path $cursor 'bottom.bin'), [byte[]](1, 2, 3, 4, 5, 6, 7))

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $deepResult = Invoke-Cjdu $deepRoot
    $stopwatch.Stop()
    if ($deepResult.ExitCode -ne 0 -or $deepResult.Stdout -ne "7`t$deepRoot" -or $deepResult.Stderr -ne '') {
        throw "Deep-tree check failed: exit=$($deepResult.ExitCode), stdout=[$($deepResult.Stdout)], stderr=[$($deepResult.Stderr)]"
    }
    Write-Host "PASS  depth=$Depth elapsed_ms=$($stopwatch.ElapsedMilliseconds)"

    # ── 场景 2：宽目录树 ──────────────────────────────────────────────
    # 一个目录下 FileCount 个 1 字节文件。断言：合计 = FileCount、exit 0、stderr 空。
    $wideRoot = Join-Path $workRoot 'wide'
    New-Item -ItemType Directory -Path $wideRoot | Out-Null
    $oneByte = [byte[]](65)
    for ($index = 0; $index -lt $FileCount; $index++) {
        $name = 'f{0:D5}.bin' -f $index
        [System.IO.File]::WriteAllBytes((Join-Path $wideRoot $name), $oneByte)
    }

    $stopwatch.Restart()
    $wideResult = Invoke-Cjdu $wideRoot
    $stopwatch.Stop()
    if ($wideResult.ExitCode -ne 0 -or $wideResult.Stdout -ne "$FileCount`t$wideRoot" -or $wideResult.Stderr -ne '') {
        throw "Wide-tree check failed: exit=$($wideResult.ExitCode), stdout=[$($wideResult.Stdout)], stderr=[$($wideResult.Stderr)]"
    }
    Write-Host "PASS  files=$FileCount elapsed_ms=$($stopwatch.ElapsedMilliseconds)"
} finally {
    # 清理工作目录。工作目录是可重生成的临时数据。
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -Recurse -Force -LiteralPath $workRoot
    }
}
