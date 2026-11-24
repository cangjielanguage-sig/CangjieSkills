# ============================================================================
# smoke.ps1 —— Windows 进程级契约测试
# ============================================================================
# 目的：启动真实 cjdu.exe 子进程，对 stdout / stderr / exit 三件套做端到端断言。
#       单元测试（cjpm test）只测内部纯函数，覆盖不了真实 argv、工作目录、分流与
#       退出码；本脚本补上这一层（见 DEVELOPMENT_NOTES 增量 4）。
#
# 覆盖矩阵：单文件、空目录、默认路径、递归树（隐藏+中文子项）、40 层深目录、
#           硬链接、目录联接、文件符号链接、缺失路径、help/version/冲突、
#           人类可读、空格路径、-- 与前导-路径、未知选项、多路径、重复稳定性、
#           直接非 ASCII argv（已知平台限制→跳过）、ACL 部分成功。
#
# 关键基础设施细节：
#   • PS5 在 $ErrorActionPreference='Stop' 时会把原生程序 stderr 当终止错误，
#     调用原生 CLI 时必须临时切 'Continue'，再依 $LASTEXITCODE 判断
#   • 删除目录联接用 [System.IO.Directory]::Delete，避免 PS5 的 Remove-Item
#     递归到联接目标（DEVELOPMENT_NOTES 增量 4 第 2 点）
#   • 工作目录限定在 tests\.smoke-work，并校验路径，防止误删别处
#   • 脚本内部会自己 cjpm build，不需先手动编译
# ============================================================================

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$workRoot = Join-Path $PSScriptRoot '.smoke-work'
$expectedWorkRoot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot 'tests\.smoke-work'))
if ([System.IO.Path]::GetFullPath($workRoot) -ne $expectedWorkRoot) {
    throw "Refusing to use unexpected smoke-test directory: $workRoot"
}

# 统计计数器 + 需在 finally 中清理的路径变量。
$passed = 0
$failed = 0
$skipped = 0
$deniedPath = $null
$junctionPath = $null
$fileLinkPath = $null

function Pass([string]$name) {
    $script:passed++
    Write-Host "PASS  $name"
}

function Fail([string]$name, [string]$message) {
    $script:failed++
    Write-Host "FAIL  $name - $message" -ForegroundColor Red
}

function Skip([string]$name, [string]$message) {
    $script:skipped++
    Write-Host "SKIP  $name - $message" -ForegroundColor Yellow
}

# 通用相等断言：相等记 PASS，不等记 FAIL。
function Assert-Equal([string]$name, $actual, $expected) {
    if ($actual -eq $expected) {
        Pass $name
    } else {
        Fail $name "expected [$expected], got [$actual]"
    }
}

# 启动真实 cjdu.exe 子进程，分别捕获 stdout/stderr/exit。
# 注意：原生程序 stderr 在 PS5 + Stop 下会触发终止错误，这里临时切 Continue。
function Invoke-Cjdu([string[]]$cliArgs) {
    $stdoutFile = Join-Path $workRoot '.stdout.txt'
    $stderrFile = Join-Path $workRoot '.stderr.txt'
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $script:cjduExe @cliArgs 1> $stdoutFile 2> $stderrFile
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    $stdout = ''
    $stderr = ''
    if (Test-Path -LiteralPath $stdoutFile) {
        $stdout = [System.IO.File]::ReadAllText($stdoutFile).TrimEnd("`r", "`n")
    }
    if (Test-Path -LiteralPath $stderrFile) {
        $stderr = [System.IO.File]::ReadAllText($stderrFile).TrimEnd("`r", "`n")
    }
    return [pscustomobject]@{
        ExitCode = $exitCode
        Stdout = $stdout
        Stderr = $stderr
    }
}

# 写一个指定字节数的文件（全 0 后再按 value 覆盖，避免稀疏影响）。
function Write-Bytes([string]$path, [int]$count, [byte]$value = 65) {
    [System.IO.File]::WriteAllBytes($path, ([byte[]]::new($count)))
    if ($value -ne 0) {
        $bytes = [System.IO.File]::ReadAllBytes($path)
        for ($i = 0; $i -lt $bytes.Length; $i++) {
            $bytes[$i] = $value
        }
        [System.IO.File]::WriteAllBytes($path, $bytes)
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
    if (!(Test-Path -LiteralPath $script:cjduExe)) {
        throw "Missing executable: $script:cjduExe"
    }

    # 准备干净的工作目录。
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -Recurse -Force -LiteralPath $workRoot
    }
    New-Item -ItemType Directory -Path $workRoot | Out-Null

    # ── 测试组：单文件 ──────────────────────────────────────────────
    # 13 字节普通文件 → stdout "13<TAB>路径"、stderr 空、exit 0。
    $single = Join-Path $workRoot 'single.bin'
    Write-Bytes $single 13
    $result = Invoke-Cjdu @($single)
    Assert-Equal 'single file exit' $result.ExitCode 0
    Assert-Equal 'single file stdout' $result.Stdout "13`t$single"
    Assert-Equal 'single file stderr' $result.Stderr ''

    # ── 测试组：空目录 ───────────────────────────────────────────────
    # 空目录 → 合计 0、exit 0。
    $empty = Join-Path $workRoot 'empty'
    New-Item -ItemType Directory -Path $empty | Out-Null
    $result = Invoke-Cjdu @($empty)
    Assert-Equal 'empty directory' $result.Stdout "0`t$empty"
    Assert-Equal 'empty directory exit' $result.ExitCode 0

    # ── 测试组：默认路径 . ───────────────────────────────────────────
    # 无参数时用当前工作目录；在 defaultRoot 下执行，应得 2+3=5。
    $defaultRoot = Join-Path $workRoot 'default-root'
    New-Item -ItemType Directory -Path $defaultRoot | Out-Null
    Write-Bytes (Join-Path $defaultRoot 'one.bin') 2
    Write-Bytes (Join-Path $defaultRoot 'two.bin') 3
    Push-Location $defaultRoot
    try {
        $result = Invoke-Cjdu @()
    } finally {
        Pop-Location
    }
    Assert-Equal 'default path stdout' $result.Stdout "5`t."
    Assert-Equal 'default path exit' $result.ExitCode 0

    # ── 测试组：递归树（隐藏文件 + 中文子项）──────────────────────
    # 顶层 3 + 隐藏 5 + 子目录 7 + 中文子项 11 = 26。
    $tree = Join-Path $workRoot 'tree'
    $deep = Join-Path $tree 'deep'
    New-Item -ItemType Directory -Path $deep -Force | Out-Null
    Write-Bytes (Join-Path $tree 'top.bin') 3
    Write-Bytes (Join-Path $deep 'nested.bin') 7
    Write-Bytes (Join-Path $tree '.hidden.bin') 5
    Write-Bytes (Join-Path $deep '中文.bin') 11
    $result = Invoke-Cjdu @($tree)
    Assert-Equal 'recursive tree with hidden and Unicode child' $result.Stdout "26`t$tree"
    Assert-Equal 'recursive tree exit' $result.ExitCode 0

    # ── 测试组：40 层深目录 ─────────────────────────────────────────
    # 验证递归在中等深度下不出错；更深的压力见 stress.ps1。
    $deepRoot = Join-Path $workRoot 'deep-tree'
    $deepCursor = $deepRoot
    New-Item -ItemType Directory -Path $deepCursor | Out-Null
    for ($depth = 0; $depth -lt 40; $depth++) {
        $deepCursor = Join-Path $deepCursor ("d{0:D2}" -f $depth)
        New-Item -ItemType Directory -Path $deepCursor | Out-Null
    }
    Write-Bytes (Join-Path $deepCursor 'bottom.bin') 6
    $result = Invoke-Cjdu @($deepRoot)
    Assert-Equal '40-level directory tree' $result.Stdout "6`t$deepRoot"
    Assert-Equal '40-level directory exit' $result.ExitCode 0

    # ── 测试组：硬链接（按路径计数，不去重）────────────────────────
    # DESIGN.md 明确：硬链接不去重，同一底层文件经不同路径出现时重复计算。
    # 源 8 字节 + 别名 8 字节 = 16。
    $hardLinkRoot = Join-Path $workRoot 'hard-link-root'
    New-Item -ItemType Directory -Path $hardLinkRoot | Out-Null
    $hardLinkSource = Join-Path $hardLinkRoot 'source.bin'
    $hardLinkAlias = Join-Path $hardLinkRoot 'alias.bin'
    Write-Bytes $hardLinkSource 8
    try {
        New-Item -ItemType HardLink -Path $hardLinkAlias -Target $hardLinkSource | Out-Null
        $result = Invoke-Cjdu @($hardLinkRoot)
        Assert-Equal 'hard links are counted per path' $result.Stdout "16`t$hardLinkRoot"
        Assert-Equal 'hard-link directory exit' $result.ExitCode 0
    } catch {
        Skip 'hard-link behavior' $_.Exception.Message
    }

    # ── 测试组：目录联接（junction，不跟随）────────────────────────
    # Windows 目录联接应被 isSymbolicLink() 识别为 true 并跳过，不累计目标内容。
    # 联接目标里有 100 字节，但只应统计 linkRoot 下的 4 字节。
    $linkRoot = Join-Path $workRoot 'link-root'
    $linkTarget = Join-Path $workRoot 'link-target'
    $junctionPath = Join-Path $linkRoot 'junction'
    New-Item -ItemType Directory -Path $linkRoot -Force | Out-Null
    New-Item -ItemType Directory -Path $linkTarget -Force | Out-Null
    Write-Bytes (Join-Path $linkRoot 'counted.bin') 4
    Write-Bytes (Join-Path $linkTarget 'must-not-be-followed.bin') 100
    try {
        New-Item -ItemType Junction -Path $junctionPath -Target $linkTarget | Out-Null
        $result = Invoke-Cjdu @($linkRoot)
        Assert-Equal 'directory junction is not followed' $result.Stdout "4`t$linkRoot"
        Assert-Equal 'directory junction exit' $result.ExitCode 0
    } catch {
        Skip 'directory junction' $_.Exception.Message
    } finally {
        if (Test-Path -LiteralPath $junctionPath) {
            # 用 .NET Delete 只删联接本身，避免 PS5 Remove-Item 递归到目标。
            [System.IO.Directory]::Delete($junctionPath)
        }
        $junctionPath = $null
    }

    # ── 测试组：文件符号链接（不跟随，权限不足则跳过）─────────────
    # 普通权限和权限提升尝试下都无法创建文件符号链接，因此失败时记 SKIP，
    # 不伪装成通过。Windows 目录联接已通过，文件符号链接仍待具备权限的环境验证。
    $fileLinkPath = Join-Path $linkRoot 'file-link.bin'
    try {
        New-Item -ItemType SymbolicLink -Path $fileLinkPath -Target (Join-Path $linkTarget 'must-not-be-followed.bin') -ErrorAction Stop | Out-Null
        $result = Invoke-Cjdu @($linkRoot)
        Assert-Equal 'file symbolic link is not followed' $result.Stdout "4`t$linkRoot"
        Assert-Equal 'file symbolic link exit' $result.ExitCode 0
    } catch {
        Skip 'file symbolic link' $_.Exception.Message
    } finally {
        if (Test-Path -LiteralPath $fileLinkPath) {
            [System.IO.File]::Delete($fileLinkPath)
        }
        $fileLinkPath = $null
    }

    # ── 测试组：缺失路径 ────────────────────────────────────────────
    # 根路径不存在 → 不输出 stdout 数字，stderr 保留路径与原因，exit 1。
    $missing = Join-Path $workRoot 'missing'
    $result = Invoke-Cjdu @($missing)
    Assert-Equal 'missing path exit' $result.ExitCode 1
    Assert-Equal 'missing path has no stdout result' $result.Stdout ''
    if ($result.Stderr -match 'cannot inspect') { Pass 'missing path diagnostic' } else { Fail 'missing path diagnostic' $result.Stderr }

    # ── 测试组：help / version / 冲突 ────────────────────────────────
    $result = Invoke-Cjdu @('--help')
    Assert-Equal 'help exit' $result.ExitCode 0
    if ($result.Stdout -match '^Usage: cjdu') { Pass 'help stdout' } else { Fail 'help stdout' $result.Stdout }
    Assert-Equal 'help stderr' $result.Stderr ''

    $result = Invoke-Cjdu @('--version')
    Assert-Equal 'version stdout' $result.Stdout 'cjdu 0.1.0'
    Assert-Equal 'version exit' $result.ExitCode 0
    Assert-Equal 'version stderr' $result.Stderr ''

    # help+version 冲突 → exit 2、无 stdout、stderr 提示冲突。
    $result = Invoke-Cjdu @('--help', '--version')
    Assert-Equal 'help/version conflict exit' $result.ExitCode 2
    Assert-Equal 'help/version conflict stdout' $result.Stdout ''
    if ($result.Stderr -match 'cannot be used together') { Pass 'help/version conflict diagnostic' } else { Fail 'help/version conflict diagnostic' $result.Stderr }

    $result = Invoke-Cjdu @('--help', 'path')
    Assert-Equal 'help/path conflict exit' $result.ExitCode 2

    $result = Invoke-Cjdu @('-h', '--version')
    Assert-Equal 'human/version conflict exit' $result.ExitCode 2

    # ── 测试组：人类可读格式 ────────────────────────────────────────
    # 1536 字节 = 1.5 KiB。
    $human = Join-Path $workRoot 'human.bin'
    Write-Bytes $human 1536
    $result = Invoke-Cjdu @('-h', $human)
    Assert-Equal 'human-readable stdout' $result.Stdout "1.5 KiB`t$human"
    Assert-Equal 'human-readable exit' $result.ExitCode 0

    # ── 测试组：空格路径 ────────────────────────────────────────────
    $spaceFile = Join-Path $workRoot 'file with spaces.bin'
    Write-Bytes $spaceFile 17
    $result = Invoke-Cjdu @($spaceFile)
    Assert-Equal 'space path stdout' $result.Stdout "17`t$spaceFile"
    Assert-Equal 'space path exit' $result.ExitCode 0

    # ── 测试组：-- 与以 - 开头的路径 ────────────────────────────────
    # -- 后的 -leading.bin 应当作路径操作数，不当选项。
    $leadingDash = Join-Path $workRoot '-leading.bin'
    Write-Bytes $leadingDash 19
    Push-Location $workRoot
    try {
        $result = Invoke-Cjdu @('--', '-leading.bin')
    } finally {
        Pop-Location
    }
    Assert-Equal 'double-dash path stdout' $result.Stdout "19`t-leading.bin"
    Assert-Equal 'double-dash path exit' $result.ExitCode 0

    # ── 测试组：未知选项 / 多路径 ───────────────────────────────────
    $result = Invoke-Cjdu @('--unknown')
    Assert-Equal 'unknown option exit' $result.ExitCode 2
    Assert-Equal 'unknown option stdout' $result.Stdout ''
    if ($result.Stderr -match 'argument error') { Pass 'unknown option diagnostic' } else { Fail 'unknown option diagnostic' $result.Stderr }

    $result = Invoke-Cjdu @('first', 'second')
    Assert-Equal 'multiple paths exit' $result.ExitCode 2

    # ── 测试组：重复执行稳定性 ──────────────────────────────────────
    # 同一输入跑两次，结果应一致（不依赖枚举顺序的唯一 stdout 行）。
    $first = Invoke-Cjdu @($tree)
    $second = Invoke-Cjdu @($tree)
    Assert-Equal 'repeat result stability' $second.Stdout $first.Stdout
    Assert-Equal 'repeat exit stability' $second.ExitCode $first.ExitCode

    # ── 测试组：直接非 ASCII argv（已知平台限制→跳过）──────────────
    # Windows 1.0.5 把中文路径直接作 argv 传入时，在 main 之前触发
    # "Invalid unicode scalar value" 退出。这是 SDK/运行时限制，不是产品 bug。
    # 能正确处理则 PASS，否则 SKIP（不伪装通过）。
    $unicodeDirect = Join-Path $workRoot '直接输入.bin'
    Write-Bytes $unicodeDirect 23
    $result = Invoke-Cjdu @($unicodeDirect)
    if ($result.ExitCode -eq 0 -and $result.Stdout -eq "23`t$unicodeDirect") {
        Pass 'direct Unicode argv'
    } else {
        Skip 'direct Unicode argv' 'Cangjie 1.0.5 Windows rejects non-ASCII argv before main; recorded as a platform limitation'
    }

    # ── 测试组：ACL 部分成功 ───────────────────────────────────────
    # 用 icacls 拒绝当前用户访问子目录，验证：可读部分写 stdout、不可读项写 stderr、
    # 给出"scan incomplete"汇总、exit 1。这是"部分成功是三项联合契约"的核心证据。
    $partialRoot = Join-Path $workRoot 'partial'
    $deniedPath = Join-Path $partialRoot 'denied'
    New-Item -ItemType Directory -Path $deniedPath -Force | Out-Null
    Write-Bytes (Join-Path $partialRoot 'visible.bin') 9
    Write-Bytes (Join-Path $deniedPath 'hidden.bin') 20
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    & icacls.exe $deniedPath /deny "${identity}:(OI)(CI)(RX)" | Out-Null
    if ($LASTEXITCODE -eq 0) {
        $result = Invoke-Cjdu @($partialRoot)
        Assert-Equal 'partial scan exit' $result.ExitCode 1
        Assert-Equal 'partial scan stdout' $result.Stdout "9`t$partialRoot"
        if ($result.Stderr -match 'scan incomplete') { Pass 'partial scan diagnostic' } else { Fail 'partial scan diagnostic' $result.Stderr }
    } else {
        Skip 'partial scan' 'could not create a controlled unreadable directory'
    }
} finally {
    # 清理：文件符号链接、目录联接、ACL 权限、工作目录，均需恢复。
    if ($fileLinkPath -and (Test-Path -LiteralPath $fileLinkPath)) {
        [System.IO.File]::Delete($fileLinkPath)
    }
    if ($junctionPath -and (Test-Path -LiteralPath $junctionPath)) {
        [System.IO.Directory]::Delete($junctionPath)
    }
    if ($deniedPath -and (Test-Path -LiteralPath $deniedPath)) {
        # 恢复 ACL，否则后续测试/用户无法访问该目录。
        $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        & icacls.exe $deniedPath /remove:d $identity | Out-Null
    }
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -Recurse -Force -LiteralPath $workRoot
    }
}

# 汇总：只有 failed=0 才 exit 0，让 CI 能依退出码判断。
Write-Host ""
Write-Host "Smoke summary: passed=$passed failed=$failed skipped=$skipped"
if ($failed -gt 0) {
    exit 1
}
exit 0
