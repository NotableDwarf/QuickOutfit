param(
  [string]$Variant = 'standard',
  [switch]$WarningOnly
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$variantRoot = Join-Path $root "variants\$Variant"
$variantConfigPath = Join-Path $variantRoot 'variant.psd1'
if (-not (Test-Path -LiteralPath $variantConfigPath)) {
  throw "Unknown variant: $Variant"
}
$variantConfig = & ([scriptblock]::Create((Get-Content -LiteralPath $variantConfigPath -Raw -Encoding UTF8)))
if ($variantConfig -isnot [hashtable]) {
  throw "Variant metadata must evaluate to a hashtable: $variantConfigPath"
}
$modRoot = Join-Path $root "build\$Variant\zzz_QuickOutfit"
if ($WarningOnly) { $modRoot = Join-Path $root "build\recovery\$Variant\zzz_QuickOutfit" }
$pakPath = Join-Path $modRoot 'Data\QuickOutfit.pak'
$luaSource = Join-Path $root 'src\Scripts\Startup\quick_outfit.lua'
$versionPath = Join-Path $root 'VERSION.txt'
$verifyRoot = Join-Path $env:TEMP ("quick-outfit-verify-" + [guid]::NewGuid().ToString('N'))

$version = (Get-Content -LiteralPath $versionPath -Raw -Encoding UTF8).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
  throw "VERSION must use major.minor.patch format: $version"
}

if (-not (Test-Path -LiteralPath $pakPath)) {
  throw "Build output not found. Run .\build.ps1 first."
}

New-Item -ItemType Directory -Path $verifyRoot | Out-Null
tar -xf $pakPath -C $verifyRoot
if ($LASTEXITCODE -ne 0) {
  throw 'QuickOutfit.pak could not be extracted.'
}

$profilePath = Join-Path $verifyRoot 'Libs\Config\defaultProfile.xml'
$packedLuaPath = Join-Path $verifyRoot 'Scripts\Startup\quick_outfit.lua'
foreach ($requiredPath in @($profilePath, $packedLuaPath, (Join-Path $modRoot 'mod.manifest'))) {
  if (-not (Test-Path -LiteralPath $requiredPath)) {
    throw "Required package file is missing: $requiredPath"
  }
}

$packedOutfitTagsPath = Join-Path $verifyRoot 'Libs\UI\Inventory.gfx'
$packedInventoryXmlPath = Join-Path $verifyRoot 'Libs\UI\UIElements\Inventory.xml'
$packedInventoryActionsPath = Join-Path $verifyRoot 'Libs\UI\UIActions\IGM_Inventory.xml'
if ($WarningOnly) {
  if (Test-Path -LiteralPath (Join-Path $verifyRoot 'Libs\UI')) {
    throw 'Recovery package must not override any Inventory UI resources.'
  }
  if (-not (Test-Path -LiteralPath (Join-Path $modRoot 'UI_RECOVERY.txt'))) {
    throw 'Recovery package instructions are missing.'
  }
} else {
foreach ($requiredUiPath in @($packedOutfitTagsPath, $packedInventoryXmlPath, $packedInventoryActionsPath)) {
  if (-not (Test-Path -LiteralPath $requiredUiPath)) {
    throw "Required outfit-tag UI file is missing: $requiredUiPath"
  }
}
& {
  [xml]$inventoryXml = Get-Content -LiteralPath $packedInventoryXmlPath -Raw
  [xml]$inventoryActions = Get-Content -LiteralPath $packedInventoryActionsPath -Raw
  if ($null -eq $inventoryXml.SelectSingleNode('//array[@name="outfitTags" and @varname="m_FG_OutfitTags"]')) {
    throw 'Inventory outfitTags binding is missing.'
  }
  if ($null -eq $inventoryXml.SelectSingleNode('//variable[@name="qoHookState" and @varname="qoHookState"]')) {
    throw 'GFX execution status variable is missing.'
  }
  if ($null -ne $inventoryXml.SelectSingleNode('//array[@name="outfitWarnings" and @varname="m_FG_OutfitWarnings"]') -or
      $null -ne $inventoryXml.SelectSingleNode('//variable[@name="qoWarningState" and @varname="qoWarningState"]')) {
    throw 'Custom inventory warning bindings must be removed.'
  }
  if ($null -ne $inventoryXml.SelectSingleNode('//variable[@name="qoXmlControl"]')) {
    throw 'QO4 duplicate-member diagnostic alias must not enter renderer candidates.'
  }
  if ($null -eq $inventoryActions.SelectSingleNode('//Inputs[@uiArrays_Array="Inventory:outfitTags"]')) {
    throw 'Inventory outfitTags FlowGraph variable is missing.'
  }
  if ($null -ne $inventoryXml.SelectSingleNode('//function[@name="RefreshOutfitTags"]') -or
      $null -ne $inventoryActions.SelectSingleNode('//Node[@Class="UI:Functions:Inventory:RefreshOutfitTags"]')) {
    throw 'Outfit tag refresh must not depend on an extra UI function binding.'
  }
  foreach ($relativePath in @('Libs/UI/Inventory.gfx', 'Libs/UI/UIElements/Inventory.xml', 'Libs/UI/UIActions/IGM_Inventory.xml')) {
    $sourceHash = (Get-FileHash -LiteralPath (Join-Path $root "src/$relativePath")).Hash
    if ($sourceHash -ne (Get-FileHash -LiteralPath (Join-Path $verifyRoot $relativePath)).Hash) {
      throw "Packaged UI differs from source: $relativePath"
    }
  }
}
}

[xml]$profile = Get-Content -LiteralPath $profilePath -Raw -Encoding UTF8
[xml]$manifest = Get-Content -LiteralPath (Join-Path $modRoot 'mod.manifest') -Raw -Encoding UTF8
$luaTemplate = Get-Content -LiteralPath $luaSource -Raw -Encoding UTF8
$packedLua = Get-Content -LiteralPath $packedLuaPath -Raw -Encoding UTF8
$lua = $luaTemplate.Replace('@VERSION@', $version)

if ($lua -cne $packedLua) {
  throw 'Packed Lua does not match the version-expanded source Lua.'
}

if ($luaTemplate -notmatch [regex]::Escape('@VERSION@')) {
  throw 'Lua source must use the version placeholder.'
}

$expectedCommands = @(
  'qo_load_1', 'qo_load_2', 'qo_load_3',
  'qo_load_4', 'qo_load_5', 'qo_load_6', 'qo_load_7', 'qo_load_8', 'qo_load_9', 'qo_load_10',
  'qo_save_1', 'qo_save_2', 'qo_save_3',
  'qo_save_4', 'qo_save_5', 'qo_save_6', 'qo_save_7', 'qo_save_8', 'qo_save_9', 'qo_save_10',
  'qo_clean_1', 'qo_clean_2', 'qo_clean_3', 'qo_clean_4', 'qo_clean_5',
  'qo_clean_6', 'qo_clean_7', 'qo_clean_8', 'qo_clean_9', 'qo_clean_10'
)

foreach ($command in $expectedCommands) {
  if ($lua -notmatch [regex]::Escape("System.AddCCommand(`"$command`"")) {
    throw "Lua command is not registered: $command"
  }

  $action = $profile.SelectSingleNode("//action[@name='$command']")
  $expectedKey = $variantConfig.ExpectedActions[$command]
  if ($null -eq $expectedKey) {
    if ($null -ne $action) {
      throw "Unexpected hotkey action for variant ${Variant}: $command"
    }
  } elseif ($null -eq $action -or $action.consoleCmd -ne '1' -or $action.keyboard -ne $expectedKey) {
    throw "Hotkey action is missing or invalid for variant ${Variant}: $command"
  } elseif ($action.noModifiers -ne '1') {
    throw "Hotkey action must reject modified key presses: $command"
  }
}

if ($lua -notmatch [regex]::Escape('System.AddCCommand("qo_debug"')) {
  throw 'Lua debug command is not registered.'
}

if ($lua -notmatch [regex]::Escape('QuickOutfit.maxSlots = 10')) {
  throw 'Quick Outfit must expose ten outfit slots.'
}

$profileActions = @($profile.SelectNodes("//action[starts-with(@name, 'qo_')]") | ForEach-Object { $_.name })
if ($profileActions.Count -ne $variantConfig.ExpectedActions.Count) {
  throw "Unexpected number of Quick Outfit hotkey actions for variant $Variant"
}

if ($lua -notmatch [regex]::Escape('local function parseItemInfoArray')) {
  throw 'Inventory item-info parser is missing.'
}

if ($lua -notmatch [regex]::Escape('flags % 2 == 1')) {
  throw 'Equipped flag bit is not parsed.'
}

if ($lua -notmatch [regex]::Escape('if savedClassId == nil then')) {
  throw 'Saved outfit entries without class must not be equipped.'
}

if ($lua -notmatch [regex]::Escape('if savedClassId == liveClassId then')) {
  throw 'Saved item WUID matches must be checked against saved class when available.'
}

if ($lua -match [regex]::Escape('is_equipped')) {
  throw 'Static is_equipped fields must not be used for runtime equipment state.'
}

foreach ($forbiddenCall in @(':AddItem(', ':DeleteItem(', ':RemoveAllItems(')) {
  if ($lua.Contains($forbiddenCall)) {
    throw "Forbidden inventory mutation found: $forbiddenCall"
  }
}

foreach ($safetyNeedle in @(
  'local function countSavedItemsInBag',
  'function QuickOutfit.UpdateBagPresence',
  'function QuickOutfit.List()',
  'QuickOutfit.bagPresenceMax'
)) {
  if ($lua -notmatch [regex]::Escape($safetyNeedle)) {
    throw "Outfit bag-presence safety net is missing: $safetyNeedle"
  }
}

foreach ($expectedCommand in @('qo_list', 'qo_tag')) {
  if ($lua -notmatch [regex]::Escape("System.AddCCommand(`"$expectedCommand`"")) {
    throw "Lua command is not registered: $expectedCommand"
  }
}

if ($lua -notmatch [regex]::Escape('updateBagPresence(inventoryHandles)')) {
  throw 'Bag presence must be refreshed from the player inventory itemInfo event.'
}

if ($lua -notmatch [regex]::Escape('QuickOutfit.bagPresenceMax = nil')) {
  throw 'Bag presence must be re-based after loading a save or saving an outfit.'
}

# Writing the Inventory:itemInfo array back was verified in-game to have no
# effect on the rendered inventory, so the mod must not attempt it.
if ($lua -match 'SetArray\s*\(\s*"Inventory"\s*,\s*-1\s*,\s*"itemInfo"') {
  throw 'Inventory:itemInfo write-back must not be used; it does not affect rendering.'
}

foreach ($tagNeedle in @(
  'QuickOutfit.outfitTagPayload',
  'function QuickOutfit:RefreshOutfitTags(inventoryHandles)',
  'UIAction.SetArray("Inventory", -1, "outfitTags"',
  'table.insert(payload, itemId)',
  'table.insert(payload, tagText)',
  'OnItemBetweenBasket',
  'OnItemMove'
)) {
  if ($lua -notmatch [regex]::Escape($tagNeedle)) {
    throw "Outfit tag implementation is missing: $tagNeedle"
  }
}

if ($manifest.kcd_mod.info.name -ne "Quick Outfit - $($variantConfig.DisplayNameEn)") {
  throw 'Unexpected mod manifest name.'
}

if ($manifest.kcd_mod.info.version -ne $version) {
  throw "Unexpected mod version: $($manifest.kcd_mod.info.version)"
}

$readmePath = Join-Path $modRoot 'README_Nexus.txt'
& {
  $readme = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
  if ($readme -notmatch [regex]::Escape("Quick Outfit Presets $version")) {
    throw "README version is missing: $readmePath"
  }
  if ($readme -match '@[A-Z_]+@') {
    throw "README placeholder was not expanded: $readmePath"
  }
  # The bilingual README lists both layouts; normalize alignment spaces.
  $normalizedReadme = $readme -replace '\s+', ' '
  foreach ($hotkey in $variantConfig.HotkeysEn) {
    if (-not $normalizedReadme.Contains(($hotkey.Trim() -replace '\s+', ' '))) {
      throw "README hotkey is missing: $hotkey"
    }
  }
}

$releaseZipPath = Join-Path $root "build\Quick Outfit Presets V$version - $Variant.zip"
if ($WarningOnly) {
  $releaseZipPath = Join-Path $root "build\recovery\$Variant\Quick Outfit V$version - $Variant - UI Recovery.zip"
}
if (-not (Test-Path -LiteralPath $releaseZipPath)) {
  throw "Versioned release archive is missing: $releaseZipPath"
}

# The release must contain only installation files, never development docs/tools/tests.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$releaseArchive = [IO.Compression.ZipFile]::OpenRead($releaseZipPath)
try {
  $releaseFiles = @($releaseArchive.Entries | Where-Object { $_.Name } |
    ForEach-Object { $_.FullName.Replace('\', '/') })
  $expectedReleaseFiles = @(
    'zzz_QuickOutfit/mod.manifest',
    'zzz_QuickOutfit/Data/QuickOutfit.pak',
    'zzz_QuickOutfit/README_Nexus.txt'
  )
  if ($WarningOnly) { $expectedReleaseFiles += 'zzz_QuickOutfit/UI_RECOVERY.txt' }
  if ($releaseFiles.Count -ne $expectedReleaseFiles.Count -or
      @(Compare-Object $expectedReleaseFiles $releaseFiles).Count -ne 0) {
    throw 'Release ZIP contains missing or unexpected files, including development documents.'
  }
} finally {
  $releaseArchive.Dispose()
}

if ($null -ne $manifest.SelectSingleNode('/kcd_mod/supports')) {
  throw 'Manifest version restrictions must remain absent for KCD 1.9.8 compatibility.'
}

python (Join-Path $root 'tests/run_lua.py') $packedLuaPath
if ($LASTEXITCODE -ne 0) { throw 'Packaged Lua behavior tests failed.' }
if (-not $WarningOnly) {
  node (Join-Path $root 'tests/ui_tags.js')
  if ($LASTEXITCODE -ne 0) { throw 'Renderer behavior tests failed.' }
  python (Join-Path $root 'tests/verify_gfx.py') $packedOutfitTagsPath
  if ($LASTEXITCODE -ne 0) { throw 'GFX binary verification failed.' }
}
Write-Host 'Quick Outfit package verification passed.'
