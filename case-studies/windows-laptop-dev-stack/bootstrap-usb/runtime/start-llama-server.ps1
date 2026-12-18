#Requires -Version 5.1
<#
.SYNOPSIS
    Start llama-server on loopback with the launch line from LLAMA-CPP-RUNTIME.md section 5.1.

.DESCRIPTION
    Re-checks three SHA-256 values, then runs the server in the foreground:

      1. llama-server.exe against the "llama-server SHA-256" line of the
         BUILD-RECORD.txt beside this script (LLAMA-CPP-RUNTIME.md section 2.4).
      2. The chat template beside this script, qwen2.5-coder-tool-calls.jinja,
         against its register row (section 3.4), copied into $TemplateSha256
         below. The server is started with --chat-template-file naming that
         file. Without it Qwen2.5-Coder returns no tool call the server can
         parse (section 9.9).
      3. The model file against the model register (section 3), copied into
         $Register below. A file that is not in the register is not loaded.

    The hash functions are in verify-functions.ps1, beside this script.

    A mismatch stops the script before the server starts. Hashing the 14B file
    takes on the order of a minute; that is the price of the check.

    The template is not a parameter. It is the one registered file, and it is
    passed for every registered model. It was tested with the 14B and 7B files
    only (section 9.9).

    The bind address and the port are not parameters. They are 127.0.0.1 and 8080.
    This script makes no network request and passes no flag that names a remote
    model (-hf, -mu, -dr).

    Run it in a normal PowerShell console window, without elevation. The server
    stops on Ctrl+C or when the window closes.

.PARAMETER Model
    Path to a registered GGUF file. Default: the primary 14B model.

.PARAMETER CtxSize
    -c. Context size in tokens. Section 5.1 starting point: 8192.

.PARAMETER GpuLayers
    -ngl. A number, 'auto' or 'all'. Section 5.1 starting point: 24. Tune it and
    record the value that was kept.

.PARAMETER Threads
    -t. Physical performance-core count of this CPU. Section 5.1 placeholder: 6.

.PARAMETER LogFile
    --log-file. Default is on the external work drive. For the baseline smoke
    test, before the work drive exists, pass a local path.

.EXAMPLE
    C:\Stack\bin\start-llama-server.ps1

.EXAMPLE
    C:\Stack\bin\start-llama-server.ps1 -GpuLayers 28 -Threads 8 -LogFile C:\Stack\llama-server.log
#>
[CmdletBinding()]
param(
    [string]$Model = 'C:\Stack\models\qwen2.5-coder-14b-instruct-q4_k_m.gguf',

    [ValidateRange(512, 32768)]
    [int]$CtxSize = 8192,

    [ValidatePattern('^(\d+|auto|all)$')]
    [string]$GpuLayers = '24',

    [ValidateRange(1, 256)]
    [int]$Threads = 6,

    [string]$LogFile = 'E:\Work\audit\llama-server.log'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Model register: LLAMA-CPP-RUNTIME.md section 3. Keep in step with that table
# and with the copy in bootstrap.ps1. The 0.5B row is for build-machine smoke
# tests only. Qwen2.5-Coder-3B is excluded on licence (section 3.1).
$Register = @{
    'qwen2.5-coder-14b-instruct-q4_k_m.gguf'  = @{ Alias = 'qwen2.5-coder-14b';  Sha256 = 'c1e659736d89ac1065fb495330fb824d94001974a4bfa78e7270e43476a8d940' }
    'qwen2.5-coder-7b-instruct-q4_k_m.gguf'   = @{ Alias = 'qwen2.5-coder-7b';   Sha256 = '509287f78cb4d4cf6b3843734733b914b2c158e43e22a7f4bf5e963800894d3c' }
    'qwen2.5-coder-1.5b-instruct-q4_k_m.gguf' = @{ Alias = 'qwen2.5-coder-1.5b'; Sha256 = 'cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046' }
    'qwen2.5-coder-0.5b-instruct-q4_k_m.gguf' = @{ Alias = 'qwen2.5-coder-0.5b'; Sha256 = '1d9614638d18024d0fbb36575a15f1302a3adf044df10345688ec4f6e1c4ff32' }
}

# Chat-template register: LLAMA-CPP-RUNTIME.md section 3.4. Keep in step with
# that table and with the copy in bootstrap.ps1. The hash is of the file's exact
# bytes, so a checkout that rewrote its line endings fails the check.
$TemplateName   = 'qwen2.5-coder-tool-calls.jinja'
$TemplateSha256 = 'c47ad7f123f00f1f608884c40ea908ff0d69e402c560676e93e1ee545102ac7a'

# Get-Sha256 and Read-BuildRecordHash: the checks shared with bootstrap.ps1,
# tested by scripts/bootstrap-usb-test.sh.
$shared = Join-Path $PSScriptRoot 'verify-functions.ps1'
if (-not (Test-Path -LiteralPath $shared -PathType Leaf)) { throw "Not found: $shared" }
. $shared

$Binary      = Join-Path $PSScriptRoot 'llama-server.exe'
$BuildRecord = Join-Path $PSScriptRoot 'BUILD-RECORD.txt'
$Template    = Join-Path $PSScriptRoot $TemplateName

foreach ($path in @($Binary, $BuildRecord, $Template, $Model)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Not found: $path" }
}

$logDir = Split-Path -Parent $LogFile
if (-not $logDir -or -not (Test-Path -LiteralPath $logDir -PathType Container)) {
    throw "Log directory not found for '$LogFile'. Attach the work drive, or pass -LogFile with a local path."
}

# 1. Binary against the build record.
$expectedBinary = Read-BuildRecordHash -Path $BuildRecord
$actualBinary   = Get-Sha256 -Path $Binary
if ($actualBinary -ne $expectedBinary) {
    throw "SHA-256 mismatch for $Binary. Expected $expectedBinary, got $actualBinary. Not starting."
}

# 2. Chat template against its register row.
$actualTemplate = Get-Sha256 -Path $Template
if ($actualTemplate -ne $TemplateSha256) {
    throw "SHA-256 mismatch for $Template. Expected $TemplateSha256, got $actualTemplate. Not starting."
}

# 3. Model against the register.
$modelName = Split-Path -Leaf $Model
if (-not $Register.ContainsKey($modelName)) {
    throw "'$modelName' is not in the model register (LLAMA-CPP-RUNTIME.md section 3). Not loading it."
}
$entry = $Register[$modelName]
Write-Host "Checking SHA-256 of $Model ..."
$actualModel = Get-Sha256 -Path $Model
if ($actualModel -ne $entry.Sha256) {
    throw "SHA-256 mismatch for $Model. Expected $($entry.Sha256), got $actualModel. Not loading it."
}

Write-Host "Hashes match. Starting llama-server as '$($entry.Alias)' on 127.0.0.1:8080. Ctrl+C stops it."

# The launch line. LLAMA-CPP-RUNTIME.md section 5.1 gives the basis for each flag.
& $Binary `
    -m $Model `
    --alias $entry.Alias `
    --host 127.0.0.1 --port 8080 `
    -c $CtxSize -b 2048 -ub 512 `
    -ngl $GpuLayers -t $Threads -np 1 `
    -ctk q8_0 -ctv q8_0 -fa on `
    --jinja --chat-template-file $Template `
    --no-webui --offline `
    --log-file $LogFile

exit $LASTEXITCODE
