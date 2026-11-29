Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for fnm in tests (see Invoke-FakeTool.ps1).
& "$PSScriptRoot/Invoke-FakeTool.ps1" fnm $args
exit $LASTEXITCODE
