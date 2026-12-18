#!/usr/bin/env bash
# Tests for the PowerShell of the Windows case study, run under PowerShell 7
# (pwsh) on the build machine:
#
#   case-studies/windows-laptop-dev-stack/bootstrap-usb/bootstrap.ps1
#   case-studies/windows-laptop-dev-stack/bootstrap-usb/runtime/start-llama-server.ps1
#   case-studies/windows-laptop-dev-stack/bootstrap-usb/runtime/verify-functions.ps1
#
# Part 1 dot-sources verify-functions.ps1 and calls each function. Part 2
# runs the two scripts against a synthetic kit in a temp directory: a
# stand-in llama-server.exe that prints its arguments, a few bytes under a
# registered model name with that row's hash patched in a copy of each
# script, and stub python and git commands. Nothing is installed and no
# server is started.
#
# NOT tested here, because it exists only on Windows: Windows PowerShell 5.1
# itself, the administrator test, the Authenticode check, running an
# installer, the PATH refresh after an install, drive-letter defaults and the
# execution policy. A pass here says nothing about those.
#
# Usage:  scripts/bootstrap-usb-test.sh        (exit 0 = all passed, or
#                                               skipped: pwsh is not installed)

set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
usb="$repo/case-studies/windows-laptop-dev-stack/bootstrap-usb"

if ! command -v pwsh >/dev/null 2>&1; then
  echo "skipped: pwsh is not installed"
  exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
work="$(cd "$work" && pwd -P)"
cd "$work" || exit 2

fails=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fails=$((fails + 1)); }
# expect <description> <expected exit> <command...>; output kept in out.txt
expect() {
  local desc="$1" want="$2" got; shift 2
  "$@" >"$work/out.txt" 2>&1; got=$?
  if [ "$got" -eq "$want" ]; then ok "$desc"; else bad "$desc (exit $got, wanted $want)"; cat "$work/out.txt"; fi
}
has()    { if grep -qF -- "$2" "$work/out.txt"; then ok "$1"; else bad "$1 (missing: $2)"; cat "$work/out.txt"; fi; }
lacks()  { if grep -qF -- "$2" "$work/out.txt"; then bad "$1 (unexpected: $2)"; else ok "$1"; fi; }
exists() { if [ -e "$2" ]; then ok "$1"; else bad "$1 (missing: $2)"; fi; }
absent() { if [ -e "$2" ]; then bad "$1 (present: $2)"; else ok "$1"; fi; }
sha()    { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
run_ps() { pwsh -NoProfile -NonInteractive -File "$@"; }

echo "# part 1: the shared functions, dot-sourced"
cat >functions-test.ps1 <<'PS'
param([string]$Shared, [string]$Work)
$ErrorActionPreference = 'Stop'
. $Shared
$script:Fails = 0
function Check { param([string]$What, [bool]$Condition)
    if ($Condition) { Write-Output "ok   - $What" } else { Write-Output "FAIL - $What"; $script:Fails++ } }
function Throws { param([string]$What, [scriptblock]$Block, [string]$Pattern)
    try { & $Block | Out-Null; Write-Output "FAIL - $What (did not throw)"; $script:Fails++ }
    catch {
        if ($_.Exception.Message -like "*$Pattern*") { Write-Output "ok   - $What" }
        else { Write-Output "FAIL - $What (message: $($_.Exception.Message))"; $script:Fails++ }
    } }
function New-File { param([string]$Name, [string]$Text)
    $path = Join-Path $Work $Name
    [IO.File]::WriteAllText($path, $Text)
    return $path }

$Abc = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'   # SHA-256 of "abc"
$good = New-File 'good.bin' 'abc'
$wrong = New-File 'wrong.bin' 'abd'

# Get-Sha256
Check 'Get-Sha256 gives the SHA-256 of the bytes, in lower case' ((Get-Sha256 -Path $good) -ceq $Abc)

# Read-BuildRecordHash
$record = New-File 'record-ok.txt' "tag : v1`n  llama-server SHA-256 : $($Abc.ToUpper())  `ncompiler : x`n"
Check 'Read-BuildRecordHash reads the one line, lower-cased' ((Read-BuildRecordHash -Path $record) -ceq $Abc)
$record = New-File 'record-none.txt' "tag : v1`n"
Throws 'Read-BuildRecordHash: no such line stops' { Read-BuildRecordHash -Path $record } 'found 0'
$record = New-File 'record-two.txt' "llama-server SHA-256 : $Abc`nllama-server SHA-256 : $Abc`n"
Throws 'Read-BuildRecordHash: two lines stop' { Read-BuildRecordHash -Path $record } 'found 2'
$record = New-File 'record-short.txt' "llama-server SHA-256 : $($Abc.Substring(1))`n"
Throws 'Read-BuildRecordHash: 63 hex digits are not a hash' { Read-BuildRecordHash -Path $record } 'found 0'

# Read-ChecksumFile
$sums = New-File 'sums-ok' "# comment`n`n$($Abc.ToUpper())  a.gguf`n$Abc *b with space.gguf`n"
$read = Read-ChecksumFile -Path $sums
Check 'Read-ChecksumFile reads both rows, skipping the comment and the blank line' ($read.Count -eq 2)
Check 'Read-ChecksumFile lower-cases the hash' ($read['a.gguf'] -ceq $Abc)
Check 'Read-ChecksumFile takes the binary marker (*) and a name with a space' ($read['b with space.gguf'] -ceq $Abc)
$sums = New-File 'sums-path' "$Abc  sub/a.gguf`n"
Throws 'Read-ChecksumFile: a name with a directory stops' { Read-ChecksumFile -Path $sums } 'bare file names'
$sums = New-File 'sums-bad' "not a checksum line`n"
Throws 'Read-ChecksumFile: an unreadable line stops' { Read-ChecksumFile -Path $sums } 'Unreadable line'

# Assert-RegisteredHash (J-04: the installer register)
Check 'Assert-RegisteredHash returns the hash of a registered file' `
    ((Assert-RegisteredHash -Path $good -Register @{ 'good.bin' = $Abc.ToUpper() } -What 'test register') -ceq $Abc)
Throws 'Assert-RegisteredHash: a file that is not in the register stops' `
    { Assert-RegisteredHash -Path $good -Register @{ 'other.bin' = $Abc } -What 'test register' } "'good.bin' is not in the test register"
Throws 'Assert-RegisteredHash: an empty register stops' `
    { Assert-RegisteredHash -Path $good -Register @{} -What 'test register' } 'is not in the test register'
Throws 'Assert-RegisteredHash: a registered name with other bytes stops' `
    { Assert-RegisteredHash -Path $wrong -Register @{ 'wrong.bin' = $Abc } -What 'test register' } 'SHA-256 mismatch'
Throws 'Assert-RegisteredHash: a register entry that is not a hash stops' `
    { Assert-RegisteredHash -Path $good -Register @{ 'good.bin' = 'TODO' } -What 'test register' } 'is not a SHA-256'

# Copy-Verified
$dest = Join-Path $Work 'dest.bin'
Copy-Verified -Source $good -Destination $dest -Sha256 $Abc
Check 'Copy-Verified: a clean copy lands at the destination' ((Get-Sha256 -Path $dest) -ceq $Abc)
Check 'Copy-Verified: no .partial file stays' (-not (Test-Path -LiteralPath "$dest.partial"))
$before = (Get-Item -LiteralPath $dest).LastWriteTimeUtc
Start-Sleep -Milliseconds 50
Remove-Item -LiteralPath $good            # a second copy would now fail
Copy-Verified -Source $good -Destination $dest -Sha256 $Abc
Check 'Copy-Verified: a re-run copies nothing' ((Get-Item -LiteralPath $dest).LastWriteTimeUtc -eq $before)
$good = New-File 'good.bin' 'abc'
[IO.File]::WriteAllText($dest, 'stale')
Copy-Verified -Source $good -Destination $dest -Sha256 $Abc
Check 'Copy-Verified: a wrong file already in place is replaced' ((Get-Sha256 -Path $dest) -ceq $Abc)
$fresh = Join-Path $Work 'fresh.bin'
Throws 'Copy-Verified: a source with the wrong hash stops' `
    { Copy-Verified -Source $wrong -Destination $fresh -Sha256 $Abc } 'SHA-256 mismatch'
Check 'Copy-Verified: and leaves nothing at the destination' (-not (Test-Path -LiteralPath $fresh))
Check 'Copy-Verified: nor a .partial file' (-not (Test-Path -LiteralPath "$fresh.partial"))
# J-05: a wrong file already there, and a copy that also mismatches.
[IO.File]::WriteAllText($fresh, 'stale')
Throws 'Copy-Verified: a wrong file in place and a wrong source stops' `
    { Copy-Verified -Source $wrong -Destination $fresh -Sha256 $Abc } 'Nothing was left at'
Check 'Copy-Verified: and the stale file is gone, as the message says (J-05)' (-not (Test-Path -LiteralPath $fresh))

# Write-AuditLog
$script:LogPath = Join-Path $Work 'audit.log'
Write-AuditLog 'one line'
Check 'Write-AuditLog appends a UTC-stamped line to the log' `
    ((Get-Content -LiteralPath $script:LogPath) -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ  one line$')

if ($script:Fails -gt 0) { exit 1 }
exit 0
PS
mkdir functions
run_ps functions-test.ps1 -Shared "$usb/runtime/verify-functions.ps1" -Work "$work/functions" >functions.out 2>&1
status=$?
grep -E '^(ok  |FAIL) - ' functions.out
part1_fails="$(grep -c '^FAIL - ' functions.out)"
fails=$((fails + part1_fails))
if [ "$status" -ne 0 ] && [ "$part1_fails" -eq 0 ]; then bad "the function tests ran to the end (exit $status)"; cat functions.out; fi
if [ "$(grep -c '^ok   - ' functions.out)" -ge 25 ]; then ok "every function test ran"; else bad "fewer function tests ran than were written"; cat functions.out; fi

echo "# part 2: a synthetic kit"
MODEL=qwen2.5-coder-0.5b-instruct-q4_k_m.gguf
MODEL_ROW=1d9614638d18024d0fbb36575a15f1302a3adf044df10345688ec4f6e1c4ff32
TEMPLATE=qwen2.5-coder-tool-calls.jinja
# new_kit <dir>: the USB layout, with invented contents and copies of the
# scripts in which the 0.5B register row holds the stand-in model's hash.
new_kit() {
  mkdir -p "$1/runtime" "$1/models" "$1/installers"
  printf 'stand-in model, not weights\n' >"$1/models/$MODEL"
  model_sha="$(sha "$1/models/$MODEL")"
  printf '#!/bin/sh\necho "ARGS: $*"\n' >"$1/runtime/llama-server.exe"
  chmod +x "$1/runtime/llama-server.exe"
  printf 'tag : test\nllama-server SHA-256 : %s\n' "$(sha "$1/runtime/llama-server.exe")" >"$1/runtime/BUILD-RECORD.txt"
  echo MIT >"$1/runtime/LICENSE-llama.cpp"
  echo Apache-2.0 >"$1/models/LICENSE"
  printf '%s  %s\n' "$model_sha" "$MODEL" >"$1/models/SHA256SUMS"
  cp "$usb/runtime/$TEMPLATE" "$usb/runtime/verify-functions.ps1" "$1/runtime/"
  sed "s/$MODEL_ROW/$model_sha/" "$usb/runtime/start-llama-server.ps1" >"$1/runtime/start-llama-server.ps1"
  # The administrator test is Windows-only; it is stubbed out here and only here.
  sed -e "s/$MODEL_ROW/$model_sha/" -e 's/if (-not (Test-IsAdministrator))/if ($false)/' \
    "$usb/bootstrap.ps1" >"$1/bootstrap.ps1"
}
# Stub python and git, so that the installer branches are not taken.
mkdir tools
printf '#!/bin/sh\necho "Python 3.12.0"\n' >tools/python
printf '#!/bin/sh\necho "git version 2.0.0"\n' >tools/git
chmod +x tools/python tools/git
with_tools() { PATH="$work/tools:$PATH" "$@"; }
# A PATH that has pwsh and /bin, and so no python and no git.
mkdir nogit
ln -s "$(command -v pwsh)" nogit/pwsh
without_tools() { PATH="$work/nogit:/bin" "$@"; }

echo "# bootstrap.ps1"
new_kit kit
expect "unmodified, where the administrator API does not exist, it stops (exit 1)" 1 \
  with_tools run_ps "$usb/bootstrap.ps1" -UsbRoot "$work/kit" -StackRoot "$work/never" -AuditDir "$work/none"
has "and says it failed" "FAILED"
absent "before changing anything" never
expect "a clean run on the kit" 0 with_tools run_ps kit/bootstrap.ps1 -StackRoot "$work/stack" -AuditDir "$work/none"
has "ends by saying so" "Baseline install complete."
exists "the runtime is staged" stack/bin/llama-server.exe
exists "with the chat template" "stack/bin/$TEMPLATE"
exists "the launch script" stack/bin/start-llama-server.ps1
exists "and the shared functions beside it" stack/bin/verify-functions.ps1
exists "the model is staged" "stack/models/$MODEL"
absent "no .partial file stays" "stack/models/$MODEL.partial"
expect "a re-run" 0 with_tools run_ps kit/bootstrap.ps1 -StackRoot "$work/stack" -AuditDir "$work/none"
has "copies no verified file again" "Already in place with the right hash, not copied: $work/stack/models/$MODEL"
lacks "none at all" "Copying $work/kit/models"
echo stale >"stack/models/$MODEL"
expect "a wrong file already at the destination" 0 with_tools run_ps kit/bootstrap.ps1 -StackRoot "$work/stack" -AuditDir "$work/none"
has "is deleted before the copy" "Present with a wrong hash, deleting before the copy"
if [ "$(sha "stack/models/$MODEL")" = "$(sha "kit/models/$MODEL")" ]; then ok "and replaced by the right one"; else bad "the wrong file was not replaced"; fi
mkdir audit
expect "with an audit directory" 0 with_tools run_ps kit/bootstrap.ps1 -StackRoot "$work/stack" -AuditDir "$work/audit"
if grep -qs "Baseline install complete." audit/bootstrap-*.log; then ok "the log is written there"; else bad "no log in the audit directory"; fi

new_kit kit-sums
printf '%s  %s\n' "$(printf x | sha /dev/stdin)" "$MODEL" >kit-sums/models/SHA256SUMS
expect "SHA256SUMS that disagrees with the register stops" 1 with_tools run_ps kit-sums/bootstrap.ps1 -StackRoot "$work/s1" -AuditDir "$work/none"
has "and says so" "disagrees with the model register"
absent "with nothing staged" s1
new_kit kit-extra
echo other >kit-extra/models/unregistered.gguf
printf '%s  unregistered.gguf\n' "$(sha kit-extra/models/unregistered.gguf)" >>kit-extra/models/SHA256SUMS
expect "a .gguf that is not in the register stops" 1 with_tools run_ps kit-extra/bootstrap.ps1 -StackRoot "$work/s2" -AuditDir "$work/none"
has "and says so" "is not in the model register"
absent "with nothing staged" s2
new_kit kit-binary
echo tampered >>kit-binary/runtime/llama-server.exe
expect "a binary that does not match the build record stops" 1 with_tools run_ps kit-binary/bootstrap.ps1 -StackRoot "$work/s3" -AuditDir "$work/none"
has "and says so" "SHA-256 mismatch"
absent "with no binary at the destination" s3/bin/llama-server.exe
new_kit kit-template
printf 'line\r\n' >>"kit-template/runtime/$TEMPLATE"
expect "a chat template with other bytes stops" 1 with_tools run_ps kit-template/bootstrap.ps1 -StackRoot "$work/s4" -AuditDir "$work/none"
has "and names the register" "does not match the chat-template register"
absent "with nothing staged" s4
new_kit kit-model
echo truncated >"kit-model/models/$MODEL"
expect "other bytes under a registered model name stop" 1 with_tools run_ps kit-model/bootstrap.ps1 -StackRoot "$work/s5" -AuditDir "$work/none"
has "and says so" "SHA-256 mismatch"
absent "with no model at the destination" "s5/models/$MODEL"
new_kit kit-shared
rm kit-shared/runtime/verify-functions.ps1
expect "a kit without the shared functions stops" 1 with_tools run_ps kit-shared/bootstrap.ps1 -StackRoot "$work/s6" -AuditDir "$work/none"
has "and names the file" "verify-functions.ps1"
absent "with nothing staged" s6

echo "# bootstrap.ps1: the installer register (J-04), up to the Windows-only signature check"
new_kit kit-inst
echo "not an installer" >kit-inst/installers/python-3.12.0-amd64.exe
expect "an installer that is not in the register is not run" 1 without_tools run_ps kit-inst/bootstrap.ps1 -StackRoot "$work/s7" -AuditDir "$work/none"
has "and the log says why" "'python-3.12.0-amd64.exe' is not in the installer register"
lacks "before the signature is even looked at" "Authenticode status"
absent "with nothing staged" s7
row="    'python-3.12.0-amd64.exe' = '$(printf wrong | sha /dev/stdin)'"
awk -v row="$row" '{ print } /^\$InstallerRegister = @\{/ { print row }' kit-inst/bootstrap.ps1 >kit-inst/b2.ps1
expect "a registered name with other bytes is not run" 1 without_tools run_ps kit-inst/b2.ps1 -UsbRoot "$work/kit-inst" -StackRoot "$work/s8" -AuditDir "$work/none"
has "and the log says why" "SHA-256 mismatch for $work/kit-inst/installers/python-3.12.0-amd64.exe against the installer register"
lacks "before the signature is even looked at" "Authenticode status"
row="    'python-3.12.0-amd64.exe' = '$(sha kit-inst/installers/python-3.12.0-amd64.exe)'"
awk -v row="$row" '{ print } /^\$InstallerRegister = @\{/ { print row }' kit-inst/bootstrap.ps1 >kit-inst/b3.ps1
expect "a registered installer with the right bytes passes the register (and stops at the Windows-only check)" 1 \
  without_tools run_ps kit-inst/b3.ps1 -UsbRoot "$work/kit-inst" -StackRoot "$work/s9" -AuditDir "$work/none"
has "the log records the match" "matches the installer register"
if grep -q '^\$InstallerRegister = @{$' "$usb/bootstrap.ps1" && [ "$(sed -n '/^\$InstallerRegister = @{$/{n;p;}' "$usb/bootstrap.ps1")" = "}" ]; then
  ok "the committed installer register is empty: no installer runs until the assembler adds a row"
else
  bad "the committed installer register is not the empty one this test expects"
fi

echo "# start-llama-server.ps1"
mkdir log
launch() { run_ps "$1/start-llama-server.ps1" -Model "$2" -LogFile "$work/log/server.log"; }
expect "with matching hashes it runs the launch line" 0 launch stack/bin "$work/stack/models/$MODEL"
has "the binary got the loopback address and port" "--host 127.0.0.1 --port 8080"
has "the chat template staged beside the script" "--jinja --chat-template-file $work/stack/bin/$TEMPLATE"
has "the register alias" "--alias qwen2.5-coder-0.5b"
has "no web UI, offline" "--no-webui --offline"
cp -R stack/bin bin-template && echo altered >>"bin-template/$TEMPLATE"
expect "an altered chat template stops it" 1 launch bin-template "$work/stack/models/$MODEL"
has "with a mismatch" "SHA-256 mismatch"
lacks "before the server starts" "ARGS:"
cp -R stack/bin bin-binary && echo altered >>bin-binary/llama-server.exe
expect "a binary that does not match the build record stops it" 1 launch bin-binary "$work/stack/models/$MODEL"
has "with a mismatch" "SHA-256 mismatch"
lacks "before the server starts" "ARGS:"
mkdir other && echo altered >"other/$MODEL"
expect "a registered model name with other bytes stops it" 1 launch stack/bin "$work/other/$MODEL"
has "with a mismatch" "Not loading it"
lacks "before the server starts" "ARGS:"
echo x >other/unregistered.gguf
expect "a model that is not in the register stops it" 1 launch stack/bin "$work/other/unregistered.gguf"
has "and says so" "is not in the model register"
lacks "before the server starts" "ARGS:"
cp -R stack/bin bin-shared && rm bin-shared/verify-functions.ps1
expect "without the shared functions it stops" 1 launch bin-shared "$work/stack/models/$MODEL"
has "and names the file" "verify-functions.ps1"
expect "a log directory that does not exist stops it" 1 \
  run_ps stack/bin/start-llama-server.ps1 -Model "$work/stack/models/$MODEL" -LogFile "$work/absent/server.log"
has "and says so" "Log directory not found"

echo "# the two registers agree"
reg() { grep -oE "'qwen2\.5-coder-[0-9.]+b-instruct-q4_k_m\.gguf'[^']*('[^']*'[^']*)*'[0-9a-f]{64}'" "$1" \
          | sed -E "s/^'([^']+)'.*'([0-9a-f]{64})'\$/\\1 \\2/" | LC_ALL=C sort; }
if [ -n "$(reg "$usb/bootstrap.ps1")" ] && [ "$(reg "$usb/bootstrap.ps1")" = "$(reg "$usb/runtime/start-llama-server.ps1")" ]; then
  ok "the model register is the same in both scripts"
else
  bad "the model registers of the two scripts differ"
fi
if [ "$(sha "$usb/runtime/$TEMPLATE")" = "$(grep -oE "TemplateSha256 = '[0-9a-f]{64}'" "$usb/bootstrap.ps1" | grep -oE '[0-9a-f]{64}')" ]; then
  ok "the committed chat template hashes to the register value"
else
  bad "the committed chat template does not hash to \$TemplateSha256"
fi

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
