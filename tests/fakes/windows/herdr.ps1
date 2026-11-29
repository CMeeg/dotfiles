Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for herdr in tests (see Invoke-FakeTool.ps1).
& "$PSScriptRoot/Invoke-FakeTool.ps1" herdr $args
exit $LASTEXITCODE
