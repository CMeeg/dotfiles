Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for uv in tests (see Invoke-FakeTool.ps1).
& "$PSScriptRoot/Invoke-FakeTool.ps1" uv $args
exit $LASTEXITCODE
