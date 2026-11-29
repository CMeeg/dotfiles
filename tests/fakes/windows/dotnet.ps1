Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for dotnet in tests (see Invoke-FakeTool.ps1).
& "$PSScriptRoot/Invoke-FakeTool.ps1" dotnet $args
exit $LASTEXITCODE
