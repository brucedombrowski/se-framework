#Requires -Version 5.1
<#
.SYNOPSIS
    Baseline install for a Tier 3 Windows Flight Node, from the bootstrap USB.
    PHASE-0-WINDOWS-BOOTSTRAP.md, Step 1.

.DESCRIPTION
    Run from the root of the bootstrap USB, in PowerShell as Administrator:

        .\bootstrap.ps1

    Four substeps, each safe to re-run:

      1. Install Python from installers\python-3.*-amd64.exe unless
         'python --version' already reports 3.11 or later.
      2. Install Git from installers\Git-*-64-bit.exe unless 'git --version'
         already answers. An installer runs only if its file name is in the
         installer register ($InstallerRegister below) with the SHA-256 the
         file hashes to, and it carries a valid Authenticode signature.
      3. Stage runtime\ to C:\Stack\bin\. llama-server.exe must match the
         "llama-server SHA-256" line of runtime\BUILD-RECORD.txt. The chat
         template runtime\qwen2.5-coder-tool-calls.jinja must match its
         register row (LLAMA-CPP-RUNTIME.md section 3.4, copied into
         $TemplateSha256 below), on the USB and again after the copy.
      4. Stage models\ to C:\Stack\models\. Every .gguf must be listed in
         models\SHA256SUMS, must be in the model register (LLAMA-CPP-RUNTIME.md
         section 3, copied into $Register below) with the same hash, and must
         hash to that value after the copy. A file already in place with the
         right hash is not copied again.

    A file already in place with a wrong hash is deleted first. A copy is
    written under a temporary name and renamed only after its hash matches, so
    once a copy has been attempted a file with a wrong hash does not sit at a
    path the launch script would load. Any mismatch stops the script.

    The checks themselves are in runtime\verify-functions.ps1, which this
    script loads and stages beside the launch script.

    Everything comes from the USB. The script makes no network request. It
    creates no service and no registry entry for the runtime.

    Every action is logged with a timestamp to bootstrap-<timestamp>.log in
    -AuditDir, or in the temp directory when the work drive is not attached.

.PARAMETER UsbRoot
    Root of the bootstrap USB. Default: the directory this script is in.

.PARAMETER StackRoot
    Install root on internal storage. Default: C:\Stack.

.PARAMETER AuditDir
    Where the log goes when the directory exists. Default: E:\Work\audit.
#>
[CmdletBinding()]
param(
    [string]$UsbRoot = $PSScriptRoot,
    [string]$StackRoot = 'C:\Stack',
    [string]$AuditDir = 'E:\Work\audit'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Model register: LLAMA-CPP-RUNTIME.md section 3. Keep in step with that table
# and with the copy in runtime\start-llama-server.ps1. The 0.5B row is for
# build-machine smoke tests only. Qwen2.5-Coder-3B is excluded on licence
# (section 3.1).
$Register = @{
    'qwen2.5-coder-14b-instruct-q4_k_m.gguf'  = 'c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940'
    'qwen2.5-coder-7b-instruct-q4_k_m.gguf'   = '509287f78cb4d4cf6b3843734733b914b2c158e43e22a7f4bf5e963800894d3c'
    'qwen2.5-coder-1.5b-instruct-q4_k_m.gguf' = 'cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046'
    'qwen2.5-coder-0.5b-instruct-q4_k_m.gguf' = '1d9614638d18024d0fbb36575a15f1302a3adf044df10345688ec4f6e1c4ff32'
}

# Chat-template register: LLAMA-CPP-RUNTIME.md section 3.4. Keep in step with
# that table and with the copy in runtime\start-llama-server.ps1. The hash is of
# the file's exact bytes, so a checkout that rewrote its line endings fails.
$TemplateName   = 'qwen2.5-coder-tool-calls.jinja'
$TemplateSha256 = 'c47ad7f123f00f1f608884c40ea908ff0d69e402c560676e93e1ee545102ac7a'

# Installer register: file name -> SHA-256, lower-case hex. An installer runs
# as Administrator, so a valid signature from anyone is not enough: it must be
# the exact file the kit's assembler chose. Whoever assembles the USB adds one
# row for each file in installers\, with the SHA-256 the publisher prints
# (python.org, git-scm.com), checked against the download. It ships empty
# because this repository pins no installer version: with no row, the script
# refuses to run an installer.
#   'python-3.11.x-amd64.exe' = '<64 hex digits>'
#   'Git-2.x.x-64-bit.exe'    = '<64 hex digits>'
$InstallerRegister = @{
}

# Write-AuditLog, Get-Sha256, Assert-RegisteredHash, Copy-Verified,
# Read-BuildRecordHash and Read-ChecksumFile: the checks shared with
# runtime\start-llama-server.ps1, tested by scripts/bootstrap-usb-test.sh.
$shared = Join-Path (Join-Path $UsbRoot 'runtime') 'verify-functions.ps1'
if (-not (Test-Path -LiteralPath $shared -PathType Leaf)) {
    Write-Host "FAILED: Missing from the USB kit: $shared"
    exit 1
}
. $shared

function Test-IsAdministrator {
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-InstalledPath {
    # An installer changes the machine PATH; this session still has the old one.
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user    = [Environment]::GetEnvironmentVariable('Path', 'User')
    return (@($machine, $user) | Where-Object { $_ }) -join ';'
}

function Get-ToolVersion {
    # First line of '<tool> --version', or $null when the tool is absent or
    # does not answer (the Windows Store 'python' stub is one such case).
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)) { return $null }
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $Name --version 2>&1 | Out-String
    } catch {
        $output = ''
    } finally {
        $ErrorActionPreference = $previous
    }
    $first = @($output -split "`r?`n" | Where-Object { $_.Trim() })
    if ($first.Count -eq 0) { return $null }
    return $first[0].Trim()
}

function Test-PythonOk {
    $version = Get-ToolVersion -Name 'python'
    if ($version -and $version -match 'Python (\d+)\.(\d+)') {
        $major = [int]$Matches[1]
        $minor = [int]$Matches[2]
        return (($major -eq 3 -and $minor -ge 11) -or $major -gt 3)
    }
    return $false
}

function Install-FromUsb {
    # Runs exactly one installer matching $Filter from installers\ and waits.
    param(
        [Parameter(Mandatory = $true)][string]$Filter,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )
    $found = @(Get-ChildItem -LiteralPath (Join-Path $UsbRoot 'installers') -Filter $Filter -File)
    if ($found.Count -ne 1) {
        throw "Expected exactly one installers\$Filter on the USB; found $($found.Count)."
    }
    $installer = $found[0].FullName
    $installerHash = Assert-RegisteredHash -Path $installer -Register $InstallerRegister -What 'installer register ($InstallerRegister in bootstrap.ps1)'
    Write-AuditLog "Installer $installer SHA-256 $installerHash matches the installer register"

    $signature = Get-AuthenticodeSignature -LiteralPath $installer
    $signer = '(none)'
    if ($signature.SignerCertificate) { $signer = $signature.SignerCertificate.Subject }
    Write-AuditLog "Authenticode status: $($signature.Status); signer: $signer"
    if ($signature.Status -ne 'Valid') {
        throw "$installer does not carry a valid Authenticode signature. Not running it."
    }

    Write-AuditLog "Running $installer $($Arguments -join ' ')"
    $process = Start-Process -FilePath $installer -ArgumentList $Arguments -Wait -PassThru
    if ($process.ExitCode -eq 3010) {
        Write-AuditLog 'Installer asks for a restart (exit code 3010).'
    } elseif ($process.ExitCode -ne 0) {
        throw "$installer exited with code $($process.ExitCode)."
    }
    $env:Path = Get-InstalledPath
}

try {
    if (-not (Test-IsAdministrator)) {
        throw 'Run this script from PowerShell as Administrator.'
    }

    $stamp  = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
    $logDir = [IO.Path]::GetTempPath()
    if (Test-Path -LiteralPath $AuditDir -PathType Container) { $logDir = $AuditDir }
    $script:LogPath = Join-Path $logDir "bootstrap-$stamp.log"
    Write-AuditLog "bootstrap.ps1 started. USB root: $UsbRoot. Install root: $StackRoot. Log: $script:LogPath"

    $usbRuntime = Join-Path $UsbRoot 'runtime'
    $usbModels  = Join-Path $UsbRoot 'models'
    $binDir     = Join-Path $StackRoot 'bin'
    $modelDir   = Join-Path $StackRoot 'models'

    # Check the kit before changing anything.
    $required = @(
        (Join-Path $usbRuntime 'llama-server.exe'),
        (Join-Path $usbRuntime 'BUILD-RECORD.txt'),
        (Join-Path $usbRuntime 'LICENSE-llama.cpp'),
        (Join-Path $usbRuntime 'start-llama-server.ps1'),
        (Join-Path $usbRuntime 'verify-functions.ps1'),
        (Join-Path $usbRuntime $TemplateName),
        (Join-Path $usbModels 'LICENSE'),
        (Join-Path $usbModels 'SHA256SUMS')
    )
    foreach ($path in $required) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing from the USB kit: $path" }
    }

    $binaryHash = Read-BuildRecordHash -Path (Join-Path $usbRuntime 'BUILD-RECORD.txt')
    $usbTemplateHash = Get-Sha256 -Path (Join-Path $usbRuntime $TemplateName)
    if ($usbTemplateHash -ne $TemplateSha256) {
        throw "runtime\$TemplateName does not match the chat-template register (LLAMA-CPP-RUNTIME.md section 3.4). Expected $TemplateSha256, got $usbTemplateHash."
    }
    $sums       = Read-ChecksumFile -Path (Join-Path $usbModels 'SHA256SUMS')
    $ggufs      = @(Get-ChildItem -LiteralPath $usbModels -Filter '*.gguf' -File)
    if ($ggufs.Count -eq 0) { throw "No .gguf file in $usbModels." }
    foreach ($gguf in $ggufs) {
        $name = $gguf.Name
        if (-not $sums.ContainsKey($name)) { throw "$name is on the USB but not in models\SHA256SUMS." }
        if (-not $Register.ContainsKey($name)) {
            throw "$name is not in the model register (LLAMA-CPP-RUNTIME.md section 3). It does not go on the USB."
        }
        if ($sums[$name] -ne $Register[$name]) {
            throw "models\SHA256SUMS disagrees with the model register for $name."
        }
    }

    # 1. Python
    $pythonVersion = Get-ToolVersion -Name 'python'
    if (Test-PythonOk) {
        Write-AuditLog "Python present, not installed: $pythonVersion"
    } else {
        Write-AuditLog "Python 3.11+ not found (python --version: $pythonVersion). Installing."
        Install-FromUsb -Filter 'python-3.*-amd64.exe' -Arguments @('/quiet', 'InstallAllUsers=1', 'PrependPath=1')
        if (-not (Test-PythonOk)) { throw "After the install, 'python --version' still does not report 3.11 or later." }
        Write-AuditLog "Python installed: $(Get-ToolVersion -Name 'python')"
    }

    # 2. Git
    $gitVersion = Get-ToolVersion -Name 'git'
    if ($gitVersion) {
        Write-AuditLog "Git present, not installed: $gitVersion"
    } else {
        Write-AuditLog 'Git not found. Installing.'
        Install-FromUsb -Filter 'Git-*-64-bit.exe' -Arguments @('/VERYSILENT', '/NORESTART', '/NOCANCEL', '/SP-', '/SUPPRESSMSGBOXES')
        $gitVersion = Get-ToolVersion -Name 'git'
        if (-not $gitVersion) { throw "After the install, 'git --version' still does not answer." }
        Write-AuditLog "Git installed: $gitVersion"
    }

    # 3. Runtime
    New-Item -ItemType Directory -Path $binDir -Force | Out-Null
    Copy-Verified -Source (Join-Path $usbRuntime 'llama-server.exe') -Destination (Join-Path $binDir 'llama-server.exe') -Sha256 $binaryHash
    Copy-Verified -Source (Join-Path $usbRuntime $TemplateName) -Destination (Join-Path $binDir $TemplateName) -Sha256 $TemplateSha256
    foreach ($name in @('BUILD-RECORD.txt', 'LICENSE-llama.cpp', 'start-llama-server.ps1', 'verify-functions.ps1')) {
        Copy-Item -LiteralPath (Join-Path $usbRuntime $name) -Destination (Join-Path $binDir $name) -Force
        Write-AuditLog "Copied $name to $binDir"
    }

    # 4. Models
    New-Item -ItemType Directory -Path $modelDir -Force | Out-Null
    foreach ($gguf in $ggufs) {
        Copy-Verified -Source $gguf.FullName -Destination (Join-Path $modelDir $gguf.Name) -Sha256 $Register[$gguf.Name]
    }
    foreach ($name in @('LICENSE', 'SHA256SUMS')) {
        Copy-Item -LiteralPath (Join-Path $usbModels $name) -Destination (Join-Path $modelDir $name) -Force
        Write-AuditLog "Copied $name to $modelDir"
    }

    Write-AuditLog 'Baseline install complete.'
    Write-Host ''
    Write-Host 'Next (PHASE-0-WINDOWS-BOOTSTRAP.md, Step 2): open a normal PowerShell window and run'
    Write-Host "    $(Join-Path $binDir 'start-llama-server.ps1')"
    Write-Host 'Before the work drive exists, add:  -LogFile <a local path>'
    exit 0
} catch {
    Write-AuditLog "FAILED: $($_.Exception.Message)"
    exit 1
}
