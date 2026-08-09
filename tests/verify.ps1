$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$modRoot = Join-Path $root 'build\zzz_QuickOutfit'
$pakPath = Join-Path $modRoot 'Data\QuickOutfit.pak'
$luaSource = Join-Path $root 'src\Scripts\Startup\quick_outfit.lua'
$verifyRoot = Join-Path $env:TEMP 'quick-outfit-verify'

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

[xml]$profile = Get-Content -LiteralPath $profilePath -Raw
[xml]$manifest = Get-Content -LiteralPath (Join-Path $modRoot 'mod.manifest') -Raw
$lua = Get-Content -LiteralPath $luaSource -Raw
$packedLua = Get-Content -LiteralPath $packedLuaPath -Raw

if ($lua -cne $packedLua) {
  throw 'Packed Lua does not match the source Lua.'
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

  if ($command -in @('qo_load_1', 'qo_load_2', 'qo_load_3')) {
    $action = $profile.SelectSingleNode("//action[@name='$command']")
    if ($null -eq $action -or $action.consoleCmd -ne '1') {
      throw "Profile action is missing or invalid: $command"
    }

    if ($action.noModifiers -ne '1') {
      throw "Load action must reject modified key presses: $command"
    }
  } elseif ($command -in @('qo_save_1', 'qo_save_2', 'qo_save_3')) {
    $action = $profile.SelectSingleNode("//action[@name='$command']")
    if ($null -eq $action -or $action.consoleCmd -ne '1') {
      throw "Save hotkey action is missing or invalid: $command"
    }
  } else {
    $action = $profile.SelectSingleNode("//action[@name='$command']")
    if ($null -ne $action) {
      throw "Slots 4-10 must not have default hotkeys: $command"
    }
  }
}

if ($lua -notmatch [regex]::Escape('System.AddCCommand("qo_debug"')) {
  throw 'Lua debug command is not registered.'
}

if ($lua -notmatch [regex]::Escape('QuickOutfit.maxSlots = 10')) {
  throw 'Quick Outfit must expose ten outfit slots.'
}

foreach ($hotkey in @('f6', 'f7', 'f8')) {
  if ($profile.SelectSingleNode("//action[@keyboard='$hotkey']") -eq $null) {
    throw "Expected hotkey action is missing: $hotkey"
  }
}

foreach ($slot in 1..3) {
  $action = $profile.SelectSingleNode("//action[@name='qo_save_$slot']")
  if ($action.keyboard -ne "shift f$($slot + 5)") {
    throw "Save hotkey is incorrect for slot $slot"
  }
}

foreach ($slot in 4..10) {
  if ($profile.SelectSingleNode("//action[contains(@name, 'qo_load_$slot')]") -ne $null) {
    throw "Outfit slot $slot must not have a hotkey action."
  }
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

if ($manifest.kcd_mod.info.name -ne 'Quick Outfit') {
  throw 'Unexpected mod manifest name.'
}

if ($manifest.kcd_mod.info.version -ne '1.1.0') {
  throw 'Unexpected mod version.'
}

if ($null -ne $manifest.SelectSingleNode('/kcd_mod/supports')) {
  throw 'Manifest version restrictions must remain absent for KCD 1.9.8 compatibility.'
}

Write-Host 'Quick Outfit package verification passed.'
