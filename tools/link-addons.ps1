<#
.SYNOPSIS
  Links this repo's addon folders into a WoW retail AddOns folder with directory junctions.

.EXAMPLE
  .\tools\link-addons.ps1 -WowPath "C:\Path\To\World of Warcraft"
  .\tools\link-addons.ps1 -WowPath "C:\Path\To\World of Warcraft" -Unlink
#>
param(
    [Parameter(Mandatory = $true)][string]$WowPath,
    [switch]$Unlink
)

$ErrorActionPreference = 'Stop'

$addOns = Join-Path $WowPath '_retail_\Interface\AddOns'
if (-not (Test-Path $addOns)) {
    throw "AddOns folder not found: $addOns"
}

$repo = Split-Path $PSScriptRoot -Parent
$folders = Get-ChildItem -Path $repo -Directory -Filter 'XpieUI_FishingForFun*'

foreach ($folder in $folders) {
    $link = Join-Path $addOns $folder.Name
    $existing = Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue

    if ($Unlink) {
        if ($existing -and $existing.LinkType -eq 'Junction') {
            # rmdir removes only the junction, never the repo folder it points to.
            cmd /c rmdir "$link"
            Write-Host "Removed junction $link"
        } elseif ($existing) {
            Write-Warning "$link is not a junction. Left it alone."
        }
        continue
    }

    if ($existing) {
        if ($existing.LinkType -eq 'Junction') {
            Write-Host "Already linked: $link"
        } else {
            Write-Warning "$link already exists and is not a junction. Move it out of the way, then run again."
        }
        continue
    }

    New-Item -ItemType Junction -Path $link -Target $folder.FullName | Out-Null
    Write-Host "Linked $link -> $($folder.FullName)"
}
