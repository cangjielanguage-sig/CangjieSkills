$ErrorActionPreference = 'Stop'

$probeRoot = $PSScriptRoot
$workRoot = Join-Path $probeRoot '.probe-work'
$expectedWorkRoot = [System.IO.Path]::GetFullPath((Join-Path $probeRoot '.probe-work'))
if ([System.IO.Path]::GetFullPath($workRoot) -ne $expectedWorkRoot) {
    throw "Unexpected probe directory: $workRoot"
}

try {
    Push-Location $probeRoot
    try {
        & cjpm build -o cjdu-toctou-probe
        if ($LASTEXITCODE -ne 0) {
            throw "cjpm build failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -LiteralPath $workRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $workRoot | Out-Null
    [System.IO.File]::WriteAllBytes((Join-Path $workRoot 'vanish.bin'), [byte[]](1, 2, 3, 4, 5, 6, 7))

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & (Join-Path $probeRoot 'target\release\bin\cjdu-toctou-probe.exe') $workRoot
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    if ($exitCode -ne 1) {
        throw "Expected stale FileInfo access to exit 1, got $exitCode"
    }
    Write-Host 'PASS  stale FileInfo raised FSException after the file was removed'
} finally {
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -LiteralPath $workRoot -Recurse -Force
    }
}
