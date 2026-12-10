param(
    [string]$Distro = 'Ubuntu',
    [Parameter(Mandatory)][string]$LinuxEnvScript,
    [string]$WindowsSdk = $env:CANGJIE_HOME
)

$ErrorActionPreference = 'Stop'

$projectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$windowsBinary = [System.IO.Path]::GetFullPath((Join-Path $projectRoot '..\cjdu\target\release\bin\cjdu.exe'))
if (!(Test-Path -LiteralPath $windowsBinary -PathType Leaf)) {
    throw "Build the Windows case with cjpm build -o cjdu. Expected: $windowsBinary"
}
if ([string]::IsNullOrWhiteSpace($WindowsSdk) -or !(Test-Path -LiteralPath $WindowsSdk -PathType Container)) {
    throw 'Load the Cangjie 1.0.5 Windows SDK or supply -WindowsSdk.'
}
if (!$LinuxEnvScript.StartsWith('/')) {
    throw 'Supply an absolute WSL path to envsetup.sh with -LinuxEnvScript.'
}
$projectRootForWsl = $projectRoot.Replace('\', '/')
$translatedProject = & wsl.exe -d $Distro -- wslpath -u $projectRootForWsl
$linuxProject = if ($null -eq $translatedProject) { '' } else { $translatedProject.Trim() }
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($linuxProject)) {
    throw "Cannot translate project path for WSL distro $Distro"
}
$linuxBinary = "$linuxProject/target/release/bin/cjdu"
$workRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '.parity-work'))
$expectedWorkRoot = [System.IO.Path]::GetFullPath((Join-Path $projectRoot 'tests\.parity-work'))
if ($workRoot -ne $expectedWorkRoot) {
    throw "Refusing unexpected parity work directory: $workRoot"
}

$env:CANGJIE_HOME = $WindowsSdk
$env:Path = (Join-Path $WindowsSdk 'runtime\lib\windows_x86_64_cjnative') + ';' +
    (Join-Path $WindowsSdk 'bin') + ';' + $env:Path

function Read-Trimmed([string]$path) {
    if (!(Test-Path -LiteralPath $path)) { return '' }
    return [System.IO.File]::ReadAllText($path).TrimEnd("`r", "`n")
}

function Invoke-RawProcess([string]$fileName, [string]$argumentLine, [string]$workingDirectory) {
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $fileName
    $start.Arguments = $argumentLine
    $start.WorkingDirectory = $workingDirectory
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $start
    [void]$process.Start()
    # Compare textual contracts after normalizing the platform-native line ending.
    $stdout = $process.StandardOutput.ReadToEnd().Replace("`r`n", "`n").TrimEnd("`n")
    $stderr = $process.StandardError.ReadToEnd().Replace("`r`n", "`n").TrimEnd("`n")
    $process.WaitForExit()
    return [pscustomobject]@{ ExitCode=$process.ExitCode; Stdout=$stdout; Stderr=$stderr }
}

function Invoke-WindowsCjdu([string]$workingRelative, [string[]]$arguments) {
    return Invoke-RawProcess $windowsBinary ($arguments -join ' ') (Join-Path $projectRoot $workingRelative)
}

function ConvertTo-BashLiteral([string]$value) {
    $quoted = "'" + $value.Replace("'", "'\''") + "'"
    return $quoted.Replace('"', '\"')
}

function Invoke-LinuxCjdu([string]$workingRelative, [string[]]$arguments) {
    $quotedArgs = @()
    foreach ($argument in $arguments) {
        if ($argument -notmatch '^[A-Za-z0-9_./-]+$') {
            throw "Parity fixture argument is not shell-safe: $argument"
        }
        $quotedArgs += $argument
    }
    $cwd = ConvertTo-BashLiteral "$linuxProject/$workingRelative"
    $envScript = ConvertTo-BashLiteral $LinuxEnvScript
    $executable = ConvertTo-BashLiteral $linuxBinary
    $command = "cd $cwd && source $envScript && exec $executable " + ($quotedArgs -join ' ')
    return Invoke-RawProcess 'wsl.exe' ("-d $Distro -- bash -lc `"$command`"") $projectRoot
}

function Assert-Parity([string]$name, [string]$workingRelative, [string[]]$arguments) {
    $windows = Invoke-WindowsCjdu $workingRelative $arguments
    $linux = Invoke-LinuxCjdu $workingRelative $arguments
    if ($windows.ExitCode -ne $linux.ExitCode -or $windows.Stdout -ne $linux.Stdout -or $windows.Stderr -ne $linux.Stderr) {
        throw "$name differs. Windows=[$($windows.ExitCode)|$($windows.Stdout)|$($windows.Stderr)] Linux=[$($linux.ExitCode)|$($linux.Stdout)|$($linux.Stderr)]"
    }
    Write-Host "PASS: $name"
}

try {
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -LiteralPath $workRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $workRoot | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $workRoot 'tree\sub') | Out-Null
    [System.IO.File]::WriteAllBytes((Join-Path $workRoot 'single.bin'), [byte[]]::new(13))
    [System.IO.File]::WriteAllBytes((Join-Path $workRoot 'human.bin'), [byte[]]::new(1536))
    [System.IO.File]::WriteAllBytes((Join-Path $workRoot 'tree\a.bin'), [byte[]]::new(3))
    [System.IO.File]::WriteAllBytes((Join-Path $workRoot 'tree\sub\b.bin'), [byte[]]::new(7))
    [System.IO.File]::WriteAllBytes((Join-Path $workRoot '-leading.bin'), [byte[]]::new(19))

    Assert-Parity 'version' '.' @('--version')
    Assert-Parity 'help' '.' @('--help')
    Assert-Parity 'single file' '.' @('tests/.parity-work/single.bin')
    Assert-Parity 'recursive directory' '.' @('tests/.parity-work/tree')
    Assert-Parity 'human-readable' '.' @('-h', 'tests/.parity-work/human.bin')
    Assert-Parity 'default path' 'tests/.parity-work/tree' @()
    Assert-Parity 'double dash' 'tests/.parity-work' @('--', '-leading.bin')
    Assert-Parity 'unknown option' '.' @('--unknown')
    Assert-Parity 'multiple paths' '.' @('first', 'second')
    Assert-Parity 'help/version conflict' '.' @('--help', '--version')
    Write-Host 'cjdu Windows/Linux portable contract parity passed: 10'
} finally {
    if (Test-Path -LiteralPath $workRoot) {
        Remove-Item -LiteralPath $workRoot -Recurse -Force
    }
}
