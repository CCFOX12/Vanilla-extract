#Requires -Version 5.1
<#
.SYNOPSIS
    Install (if needed) and launch the workspace Fabric 1.21.11 test client.
    Bound to Cursor F5 via .vscode/launch.json.
#>
[CmdletBinding()]
param(
    [ValidateSet("launch", "setup")]
    [string]$Action = "launch"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$WorkspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Script = Join-Path $PSScriptRoot "test_client.py"

$py = Get-Command py -ErrorAction SilentlyContinue
if (-not $py) {
    throw "Python launcher 'py' not found. Install Python 3 and retry."
}

Write-Host "irisPJ test client ($Action)"
Write-Host "Workspace: $WorkspaceRoot"
& $py.Source -3 $Script $Action
exit $LASTEXITCODE
