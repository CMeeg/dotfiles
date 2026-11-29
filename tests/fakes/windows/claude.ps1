Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for claude in tests (see Invoke-FakeTool.ps1).
& "$PSScriptRoot/Invoke-FakeTool.ps1" claude $args
exit $LASTEXITCODE
