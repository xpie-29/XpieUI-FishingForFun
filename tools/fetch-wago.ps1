<#
.SYNOPSIS
  Downloads the client tables build-pack.lua needs from wago.tools into references/wago/.
.EXAMPLE
  .\tools\fetch-wago.ps1
  .\tools\fetch-wago.ps1 -Build 12.1.7.71586
.NOTES
  Without -Build, wago.tools serves the latest retail build. references/ is gitignored.
#>
param(
    [string]$Build = ''
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$out = Join-Path $repo 'references\wago'
New-Item -ItemType Directory -Force $out | Out-Null

# Item, ItemSparse, UiMap: build-pack.lua. The rest: build-core-data.lua.
$tables = 'Item', 'ItemSparse', 'UiMap', 'ContentTuning', 'SkillLine', 'SpellItemEnchantment', 'SpellEffect',
    'ItemEffect', 'ItemXItemEffect', 'SkillLineAbility', 'SpellReagents'
foreach ($table in $tables) {
    $url = "https://wago.tools/db2/$table/csv"
    if ($Build) { $url += "?build=$Build" }
    $file = Join-Path $out "$table.csv"
    Write-Host "Downloading $table..."
    Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing
}
Write-Host "Saved to $out"
