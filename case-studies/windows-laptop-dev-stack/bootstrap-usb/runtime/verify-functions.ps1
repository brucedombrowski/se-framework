#Requires -Version 5.1
<#
.SYNOPSIS
    The hash checks that bootstrap.ps1 and start-llama-server.ps1 share.

.DESCRIPTION
    Dot-sourced by both scripts; it runs nothing by itself:

        . (Join-Path $PSScriptRoot 'verify-functions.ps1')

    It sits beside start-llama-server.ps1, in runtime\ on the bootstrap USB
    and in C:\Stack\bin\ once staged. bootstrap.ps1 loads it from runtime\.

    The functions use nothing that is specific to Windows, so
    scripts/bootstrap-usb-test.sh exercises them under PowerShell 7 on a
    build machine. That is not a test on Windows PowerShell 5.1.

    Write-AuditLog writes to the host, and to $script:LogPath when the
    calling script has set it.
#>

Set-StrictMode -Version Latest

$script:LogPath = $null

function Write-AuditLog {
    param([Parameter(Mandatory = $true)][string]$Message)
    $line = '{0}  {1}' -f (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'), $Message
    Write-Host $line
    if ($script:LogPath) { Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8 }
}

function Get-Sha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLower()
}

function Assert-RegisteredHash {
    # Returns the SHA-256 of $Path when the file's name is in $Register and
    # the file hashes to the registered value. Throws otherwise. $What names
    # the register in the message.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][hashtable]$Register,
        [Parameter(Mandatory = $true)][string]$What
    )
    $name = Split-Path -Leaf $Path
    if (-not $Register.ContainsKey($name)) {
        throw "'$name' is not in the $What. Not using it."
    }
    $expected = ([string]$Register[$name]).ToLower()
    if ($expected -notmatch '^[0-9a-f]{64}$') {
        throw "The $What entry for '$name' is not a SHA-256 (64 hex digits)."
    }
    $actual = Get-Sha256 -Path $Path
    if ($actual -ne $expected) {
        throw "SHA-256 mismatch for $Path against the $What. Expected $expected, got $actual."
    }
    return $actual
}

function Copy-Verified {
    # Puts $Source at $Destination only if the copy hashes to $Sha256. A file
    # already at $Destination with another hash is deleted before the copy,
    # so after a failure nothing is at $Destination.
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination,
        [Parameter(Mandatory = $true)][string]$Sha256
    )
    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        if ((Get-Sha256 -Path $Destination) -eq $Sha256) {
            Write-AuditLog "Already in place with the right hash, not copied: $Destination"
            return
        }
        Write-AuditLog "Present with a wrong hash, deleting before the copy: $Destination"
        Remove-Item -LiteralPath $Destination -Force
    }
    $partial = "$Destination.partial"
    Write-AuditLog "Copying $Source to $Destination (large files take several minutes)"
    Copy-Item -LiteralPath $Source -Destination $partial -Force
    $actual = Get-Sha256 -Path $partial
    if ($actual -ne $Sha256) {
        Remove-Item -LiteralPath $partial -Force
        throw "SHA-256 mismatch for $Source. Expected $Sha256, got $actual. Nothing was left at $Destination."
    }
    Move-Item -LiteralPath $partial -Destination $Destination -Force
    Write-AuditLog "Verified $Destination SHA-256 $actual"
}

function Read-BuildRecordHash {
    param([Parameter(Mandatory = $true)][string]$Path)
    $lines = @(Select-String -LiteralPath $Path -Pattern '^\s*llama-server SHA-256\s*:\s*([0-9a-fA-F]{64})\s*$')
    if ($lines.Count -ne 1) {
        throw "$Path must hold exactly one 'llama-server SHA-256 : <64 hex digits>' line; found $($lines.Count)."
    }
    return $lines[0].Matches[0].Groups[1].Value.ToLower()
}

function Read-ChecksumFile {
    # sha256sum format: '<64 hex digits>  <file name>'. Returns name -> hash.
    param([Parameter(Mandatory = $true)][string]$Path)
    $sums = @{}
    foreach ($line in (Get-Content -LiteralPath $Path)) {
        if (-not $line.Trim() -or $line.TrimStart().StartsWith('#')) { continue }
        if ($line -notmatch '^([0-9a-fA-F]{64})\s+\*?(\S.*?)\s*$') {
            throw "Unreadable line in ${Path}: $line"
        }
        $name = $Matches[2]
        if ($name -ne (Split-Path -Leaf $name)) { throw "${Path} must list bare file names; got '$name'." }
        $sums[$name] = $Matches[1].ToLower()
    }
    return $sums
}
