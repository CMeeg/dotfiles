Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for code in tests (see Invoke-FakeTool.ps1).
& "$PSScriptRoot/Invoke-FakeTool.ps1" code $args
exit $LASTEXITCODE
