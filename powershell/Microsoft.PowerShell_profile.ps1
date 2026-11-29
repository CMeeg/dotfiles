# Font: https://www.nerdfonts.com/ - JetBrainsMono Nerd Font

# Starship
# https://starship.rs/guide/#%F0%9F%9A%80-installation

Invoke-Expression (&starship init powershell)

# fnm

fnm env --use-on-cd | Out-String | Invoke-Expression
fnm completions --shell power-shell | Out-String | Invoke-Expression

# Terminal icons
# https://github.com/devblackops/Terminal-Icons
# Install-Module -Name Terminal-Icons -Repository PSGallery
if (Get-Module -ListAvailable -Name Terminal-Icons) {
    Import-Module -Name Terminal-Icons
}
else {
    Write-Host "Installing Terminal Icons"
    Install-Module -Name Terminal-Icons -Repository PSGallery -Scope CurrentUser
    Import-Module -Name Terminal-Icons
}

# Private environment variables (lines such as $env:NAME = '...'), kept out of the repo: the counterpart of
# ~/.secrets in bash.
$secrets = Join-Path $HOME '.secrets.ps1'
if (Test-Path $secrets) {
  . $secrets
}

# Aliases
if (!(Test-Path alias:which)) {
  New-Alias which Get-Command
}
