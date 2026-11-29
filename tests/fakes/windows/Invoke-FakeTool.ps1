# What the tool fakes beside it run: appends "<name> <arguments>" to $env:FAKE_TOOLS_LOG, prints
# $env:FAKE_<NAME>_OUTPUT (e.g. FAKE_CODE_OUTPUT) one line at a time, and exits 0.
param([Parameter(Mandatory)][string]$Name, [object[]]$Arguments = @())

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($env:FAKE_TOOLS_LOG) { Add-Content -LiteralPath $env:FAKE_TOOLS_LOG -Value (@($Name) + $Arguments -join ' ') }
$output = [Environment]::GetEnvironmentVariable("FAKE_$($Name.ToUpperInvariant())_OUTPUT")
if ($output) { $output -split "`n" }
exit 0
