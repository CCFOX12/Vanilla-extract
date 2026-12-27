#Requires -Version 5.1
<#
.SYNOPSIS
    Junction / symlink this repo into a Minecraft shaderpacks folder.

.DESCRIPTION
    Iris loads <shaderpacks>/<PackName>/shaders/. Linking the workspace root
    means edits in Cursor hot-reload in-game with R.

    Same-volume -> Junction (no admin). Cross-volume -> Directory symlink
    (Windows Developer Mode or elevation). Never deletes a real folder.

.EXAMPLE
    .\scripts\link_shaderpack.ps1 -ShaderpacksDir "$env:APPDATA\.minecraft\shaderpacks"

.EXAMPLE
    .\scripts\link_shaderpack.ps1 -ShaderpacksDir "D:\Prism\instances\1.21\minecraft\shaderpacks" -PackName "irisPJ"
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $true)]
    [string]$ShaderpacksDir,

    [Parameter()]
    [string]$PackName = "irisPJ",

    [Parameter()]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Get-FullPath([string]$Path) {
    return [System.IO.Path]::GetFullPath($Path)
}

function Normalize-PathKey([string]$Path) {
    return (Get-FullPath $Path).TrimEnd('\', '/').ToLowerInvariant()
}

function Test-ReparsePoint([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }
    $item = Get-Item -LiteralPath $Path -Force
    return [bool]($item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Get-ReparseTarget([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Target) {
        $t = $item.Target
        if ($t -is [array]) {
            $t = $t[0]
        }
        return Get-FullPath ([string]$t)
    }
    return $null
}

function Remove-ReparsePointOnly([string]$Path) {
    if (-not (Test-ReparsePoint $Path)) {
        throw "Refusing to remove a non-link path: $Path"
    }
    # rmdir removes the reparse point, not the target tree.
    $code = 0
    cmd.exe /c "rmdir `"$Path`""
    $code = $LASTEXITCODE
    if ($code -ne 0 -or (Test-Path -LiteralPath $Path)) {
        throw "Failed to remove existing link: $Path (exit $code)"
    }
}

if ($PackName -match '[\\/:]' -or $PackName.Trim() -eq "") {
    throw "Invalid -PackName '$PackName'."
}

$WorkspaceRoot = Get-FullPath (Join-Path $PSScriptRoot "..")
$ShadersProperties = Join-Path $WorkspaceRoot "shaders\shaders.properties"
if (-not (Test-Path -LiteralPath $ShadersProperties)) {
    throw "Not an irisPJ workspace (missing shaders\shaders.properties): $WorkspaceRoot"
}

if (-not (Test-Path -LiteralPath $ShaderpacksDir)) {
    throw "shaderpacks folder does not exist: $ShaderpacksDir"
}

$ShaderpacksDir = Get-FullPath $ShaderpacksDir
$LinkPath = Join-Path $ShaderpacksDir $PackName
$sameVolume = [string]::Equals(
    [System.IO.Path]::GetPathRoot($WorkspaceRoot),
    [System.IO.Path]::GetPathRoot($LinkPath),
    [System.StringComparison]::OrdinalIgnoreCase
)

Write-Host "Workspace : $WorkspaceRoot"
Write-Host "Link      : $LinkPath"
Write-Host "Kind      : $(if ($sameVolume) { 'Junction (same volume)' } else { 'SymbolicLink (cross-volume)' })"

if (Test-Path -LiteralPath $LinkPath) {
    if (Test-ReparsePoint $LinkPath) {
        $existing = Get-ReparseTarget $LinkPath
        if ($existing -and (Normalize-PathKey $existing) -eq (Normalize-PathKey $WorkspaceRoot)) {
            Write-Host "Already linked to this workspace. Nothing to do."
            Write-Host "In-game: select pack '$PackName', then press R to reload."
            exit 0
        }
        Write-Host "A link already exists at this name."
        if ($existing) {
            Write-Host "  current target: $existing"
        }
        if (-not $Force) {
            $answer = Read-Host "Replace it with this workspace? Existing target files are NOT deleted. [y/N]"
            if ($answer -notmatch '^[Yy]') {
                Write-Host "Aborted."
                exit 1
            }
        }
        Remove-ReparsePointOnly $LinkPath
    }
    else {
        Write-Host "A real folder already exists at: $LinkPath"
        Write-Host "Refusing to replace it (no deletes). Rename that folder or pass -PackName."
        exit 1
    }
}

try {
    if ($sameVolume) {
        New-Item -ItemType Junction -Path $LinkPath -Target $WorkspaceRoot | Out-Null
    }
    else {
        New-Item -ItemType SymbolicLink -Path $LinkPath -Target $WorkspaceRoot | Out-Null
    }
}
catch {
    Write-Host "Failed to create the link: $($_.Exception.Message)"
    if (-not $sameVolume) {
        Write-Host "Cross-drive directory symlinks need Windows Developer Mode"
        Write-Host "(Settings -> Privacy & security -> For developers) or an elevated shell."
        Write-Host "Or clone/copy the repo onto the same drive as Minecraft."
    }
    exit 1
}

$verify = Join-Path $LinkPath "shaders\shaders.properties"
if (-not (Test-Path -LiteralPath $verify)) {
    throw "Link was created but shaders\shaders.properties is not visible at: $verify"
}

Write-Host "Done. Iris pack path: $LinkPath"
Write-Host "In-game: Video Settings -> Shader Packs -> '$PackName'. Reload with R."
exit 0
