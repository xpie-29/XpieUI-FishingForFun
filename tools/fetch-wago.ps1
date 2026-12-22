<#
.SYNOPSIS
  Downloads the client tables this repo's data builds read, from wago.tools into references/wago/,
  with XpieUI-Core's shared fetch-wago.ps1. This file only holds the table list.
.EXAMPLE
  .\tools\fetch-wago.ps1
  .\tools\fetch-wago.ps1 -Build 12.1.7.71586
.NOTES
  Without -Build, wago.tools serves the latest retail build. references/ is gitignored.
  XpieUI-Core is found next to this repo (..\XpieUI-Core), or at the XPIEUI_CORE environment variable.
#>
param(
    [string]$Build = ''
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$core = if ($env:XPIEUI_CORE) { $env:XPIEUI_CORE } else { Join-Path $repo '..\XpieUI-Core' }
. (Join-Path $core 'tools\core-path.ps1')
$core = Get-XpieUICore -RepoRoot $repo

# Item, ItemSparse, UiMap: build-pack.lua. AreaTable, UiMapAssignment: atlas-candidates.lua. The rest:
# build-core-data.lua. (Zones are XpieUI: Core's data now.)
$tables = 'Item', 'ItemSparse', 'UiMap', 'SkillLine', 'SpellItemEnchantment', 'SpellEffect',
    'ItemEffect', 'ItemXItemEffect', 'SkillLineAbility', 'SpellReagents', 'AreaTable', 'UiMapAssignment'
& (Join-Path $core 'tools\fetch-wago.ps1') -Repo $repo -Tables $tables -Build $Build
