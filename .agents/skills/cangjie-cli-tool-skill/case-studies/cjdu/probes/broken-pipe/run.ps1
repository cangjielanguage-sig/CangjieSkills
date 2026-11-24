$ErrorActionPreference = 'Stop'

$probeRoot = $PSScriptRoot
Push-Location $probeRoot
try {
    & cjpm build -o broken-pipe-probe
    if ($LASTEXITCODE -ne 0) {
        throw "cjpm build failed with exit code $LASTEXITCODE"
    }

    $executable = Join-Path $probeRoot 'target\release\bin\broken-pipe-probe.exe'
    for ($run = 1; $run -le 5; $run++) {
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = $executable
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true

        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $startInfo
        if (!$process.Start()) {
            throw "Could not start probe run $run"
        }
        $process.StandardOutput.Dispose()
        if (!$process.WaitForExit(10000)) {
            $process.Kill()
            throw "Probe run $run did not exit within 10 seconds"
        }
        $stderr = $process.StandardError.ReadToEnd()
        if ($process.ExitCode -ne 0 -or $stderr -ne '') {
            throw "Observed behavior changed on run ${run}: exit=$($process.ExitCode), stderr=[$stderr]"
        }
        Write-Host "PASS  run=$run exit=0 stderr=empty"
    }
} finally {
    Pop-Location
}
