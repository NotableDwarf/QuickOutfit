param(
  [string]$Variant = 'standard'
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
$pakPath = Join-Path $modRoot 'Data\QuickOutfit.pak'
$luaSource = Join-Path $root 'src\Scripts\Startup\quick_outfit.lua'
$versionPath = Join-Path $root 'VERSION.txt'
$verifyRoot = Join-Path $env:TEMP 'quick-outfit-verify'

$version = (Get-Content -LiteralPath $versionPath -Raw -Encoding UTF8).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
  throw "VERSION must use major.minor.patch format: $version"
}

if (-not (Test-Path -LiteralPath $pakPath)) {
  throw "Build output not found. Run .\build.ps1 first."
}

Remove-Item -LiteralPath $verifyRoot -Recurse -Force -ErrorAction SilentlyContinue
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
  'qo_save_4', 'qo_save_5', 'qo_save_6', 'qo_save_7', 'qo_save_8', 'qo_save_9', 'qo_save_10'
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

if ($manifest.kcd_mod.info.name -ne "Quick Outfit - $($variantConfig.DisplayNameEn)") {
  throw 'Unexpected mod manifest name.'
}

if ($manifest.kcd_mod.info.version -ne $version) {
  throw "Unexpected mod version: $($manifest.kcd_mod.info.version)"
}

foreach ($readmePath in @(
  (Join-Path $modRoot 'README_EN.txt'),
  (Join-Path $modRoot 'README_zh-CN.txt')
)) {
  $readme = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
  if ($readme -notmatch [regex]::Escape("Quick Outfit $version")) {
    throw "README version is missing: $readmePath"
  }
  if ($readme -match [regex]::Escape('@VERSION@')) {
    throw "README version placeholder was not expanded: $readmePath"
  }
}

$releaseZipPath = Join-Path $root "build\Quick Outfit Presets V$version - $Variant.zip"
if (-not (Test-Path -LiteralPath $releaseZipPath)) {
  throw "Versioned release archive is missing: $releaseZipPath"
}

if ($null -ne $manifest.SelectSingleNode('/kcd_mod/supports')) {
  throw 'Manifest version restrictions must remain absent for KCD 1.9.8 compatibility.'
}

Write-Host 'Quick Outfit package verification passed.'
