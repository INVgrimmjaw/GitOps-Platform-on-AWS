<#
  Runs a script of this folder with Git Bash. Plain "bash" in PowerShell often starts WSL instead,
  which has other tools and another Docker context.

    ./scripts/run.ps1 local-up --profile lite
#>
param(
  [Parameter(Mandatory)][string]$Name,
  [Parameter(ValueFromRemainingArguments)][string[]]$Arguments
)
$git = (Get-Command git -ErrorAction Stop).Source
$bash = Join-Path (Split-Path (Split-Path $git)) 'bin\bash.exe'
if (-not (Test-Path $bash)) { throw "Git Bash was not found at $bash" }
$script = (Join-Path $PSScriptRoot "$Name.sh") -replace '\\', '/'
& $bash $script @Arguments
exit $LASTEXITCODE
