Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for choco in tests. $env:FAKE_CHOCO_STATE is a file of "name|version" lines: what Chocolatey has.
# - list: prints those lines
# - uninstall <name> …: appends its arguments to $env:FAKE_CHOCO_LOG and drops <name> from the state file
# $env:FAKE_CHOCO_EXIT makes one uninstall fail: '<name>=<code>'.

$verb = $args[0]
switch ($verb) {
  'list' {
    if (Test-Path -LiteralPath $env:FAKE_CHOCO_STATE) { Get-Content -LiteralPath $env:FAKE_CHOCO_STATE }
    exit 0
  }
  'uninstall' {
    $name = $args[1]
    if ($env:FAKE_CHOCO_LOG) { Add-Content -LiteralPath $env:FAKE_CHOCO_LOG -Value ($args -join ' ') }
    if ($env:FAKE_CHOCO_EXIT) {
      $failing, $code = $env:FAKE_CHOCO_EXIT -split '=', 2
      if ($failing -eq $name) { exit [int]$code }
    }
    $left = @(Get-Content -LiteralPath $env:FAKE_CHOCO_STATE | Where-Object { ($_ -split '\|')[0] -ne $name })
    Set-Content -LiteralPath $env:FAKE_CHOCO_STATE -Value $left
    exit 0
  }
  default { exit 0 }
}
