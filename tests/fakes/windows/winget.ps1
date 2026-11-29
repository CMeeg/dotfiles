Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A stand-in for winget, first on PATH in tests. It appends its arguments to $env:FAKE_WINGET_LOG, one call per
# line, and exits as winget would:
# - list: 0 for an id in $env:FAKE_WINGET_INSTALLED (comma-separated), else 0x8A150014 (no packages found)
# - install: 0
# - upgrade: 0x8A15002B (no applicable update)
# - search: prints $env:FAKE_WINGET_SEARCH and exits 0
# $env:FAKE_WINGET_EXIT overrides one call's exit code: '<verb> <id>=<code>;…', e.g. 'install Git.Git=1'.

$verb = $args[0]
$idIndex = [array]::IndexOf($args, '--id')
$id = if ($idIndex -ge 0) { $args[$idIndex + 1] } else { '' }
if ($env:FAKE_WINGET_LOG) { Add-Content -LiteralPath $env:FAKE_WINGET_LOG -Value ($args -join ' ') }

if ($env:FAKE_WINGET_EXIT) {
  foreach ($rule in $env:FAKE_WINGET_EXIT -split ';') {
    $key, $code = $rule -split '=', 2
    if ($key -eq "$verb $id") { exit [int]$code }
  }
}

$installed = @(if ($env:FAKE_WINGET_INSTALLED) { $env:FAKE_WINGET_INSTALLED -split ',' })
switch ($verb) {
  'list' { if ($installed -contains $id) { exit 0 } else { exit 0x8A150014 } }
  'upgrade' { exit 0x8A15002B }
  'search' {
    if ($env:FAKE_WINGET_SEARCH) { $env:FAKE_WINGET_SEARCH -split "`n" }
    exit 0
  }
  default { exit 0 }
}
