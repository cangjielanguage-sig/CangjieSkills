# ============================================================================
# runtime-prerequisite.ps1 —— 运行时依赖检查
# ============================================================================
# 目的：验证 cjdu.exe 在 Windows 上需要仓颉 SDK 的
#       libcangjie-runtime.dll 和 libboundscheck.dll 在 PATH 上。
#
# 做法：把当前进程的 PATH 缩到只剩 Windows 系统目录、清掉 CANGJIE_HOME，
#       再启动分发产物跑 --version。预期 Windows 加载器因找不到运行时 DLL
#       以状态码 0xC0000135（STATUS_DLL_NOT_FOUND）退出，且程序入口根本没执行。
#
# 证据来源：docs/BEST_PRACTICES_FEEDBACK.md 第 6 条；docs/VERIFICATION_REPORT.md 第 7 节。
# 默认检查 cjpm build -o cjdu 的产物。可通过 -ExecutablePath 检查实际发行文件。
# ============================================================================

param(
    [string]$ExecutablePath = (Join-Path $PSScriptRoot '..\target\release\bin\cjdu.exe')
)

$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $ExecutablePath -PathType Leaf)) {
    throw "Missing executable: $ExecutablePath. Build with cjpm build -o cjdu."
}
$executable = (Resolve-Path -LiteralPath $ExecutablePath).Path

# 备份当前 PATH 和 CANGJIE_HOME，确保无论成功失败都能恢复，不影响用户环境。
$previousPath = $env:PATH
$previousCangjieHome = $env:CANGJIE_HOME
try {
    # 极简化 PATH：只留系统目录，让仓颉运行时 DLL 无法被加载。
    $env:PATH = 'C:\Windows\System32;C:\Windows'
    Remove-Item Env:\CANGJIE_HOME -ErrorAction SilentlyContinue

    # 临时放开 ErrorActionPreference：原生程序的非零退出会触发 PS 的 Stop 行为，
    # 这里我们要的就是非零退出，所以用 Continue 再依 $LASTEXITCODE 判断。
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $executable --version
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
} finally {
    # 恢复环境变量。
    $env:PATH = $previousPath
    if ($null -ne $previousCangjieHome) {
        $env:CANGJIE_HOME = $previousCangjieHome
    }
}

# -1073741515 = 0xC0000135 = STATUS_DLL_NOT_FOUND（Windows 加载器状态）。
if ($exitCode -ne -1073741515) {
    throw "Expected Windows loader status 0xC0000135 without the SDK runtime, got $exitCode"
}

Write-Host 'PASS  cjdu.exe requires the Cangjie runtime DLLs on PATH (exit 0xC0000135 when absent)'
