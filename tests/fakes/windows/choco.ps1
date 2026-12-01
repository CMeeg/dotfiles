Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for choco in tests. $env:FAKE_CHOCO_STATE is a file of "name|version" lines: what Chocolatey has.
# - list: prints those lines
# - uninstall <name> …: appends its arguments to $env:FAKE_CHOCO_LOG and drops <name> from the state file
# $env:FAKE_CHOCO_EXIT makes one uninstall fail: '<name>=<code>'.
# $env:FAKE_CHOCO_DEPENDS lists dependencies as '<package>><dependency>;…': uninstalling a dependency fails with
# exit code 1 while a package that depends on it is still in the state file, as choco refuses it.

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
    $installed = @(Get-Content -LiteralPath $env:FAKE_CHOCO_STATE | ForEach-Object { ($_ -split '\|')[0] })
    if ($env:FAKE_CHOCO_DEPENDS) {
      foreach ($pair in $env:FAKE_CHOCO_DEPENDS -split ';') {
        $package, $dependency = $pair -split '>', 2
        if ($dependency -eq $name -and $installed -contains $package) { exit 1 }
      }
    }
    $left = @(Get-Content -LiteralPath $env:FAKE_CHOCO_STATE | Where-Object { ($_ -split '\|')[0] -ne $name })
    Set-Content -LiteralPath $env:FAKE_CHOCO_STATE -Value $left
    exit 0
  }
  default { exit 0 }
}
