param(
  [Parameter(Position = 0)]
  [string]$Variant = 'standard',
  [switch]$WarningOnly,
  [string]$GamePath = 'D:\Program Files\steam\steamapps\common\KingdomComeDeliverance'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$versionPath = Join-Path $root 'VERSION.txt'
$version = (Get-Content -LiteralPath $versionPath -Raw -Encoding UTF8).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') {
  throw "VERSION must use major.minor.patch format: $version"
}

$variantRoot = Join-Path $root "variants\$Variant"
$variantConfigPath = Join-Path $variantRoot 'variant.psd1'
$actionsPath = Join-Path $variantRoot 'profile-actions.xml'
foreach ($requiredPath in @($variantConfigPath, $actionsPath)) {
  if (-not (Test-Path -LiteralPath $requiredPath)) {
    $available = @(Get-ChildItem -LiteralPath (Join-Path $root 'variants') -Directory -ErrorAction SilentlyContinue |
      Select-Object -ExpandProperty Name)
    throw "Unknown or incomplete variant '$Variant'. Available variants: $($available -join ', '). Usage: .\build.ps1 <variant> [-GamePath <path>]"
  }
}
if (-not (Test-Path -LiteralPath $GamePath -PathType Container)) {
  throw "Game path does not exist: $GamePath. The first positional argument is the variant name; use -GamePath to point at the game install."
}
$variantConfig = & ([scriptblock]::Create((Get-Content -LiteralPath $variantConfigPath -Raw -Encoding UTF8)))
if ($variantConfig -isnot [hashtable]) {
  throw "Variant metadata must evaluate to a hashtable: $variantConfigPath"
}
foreach ($requiredKey in @('Id', 'DisplayNameEn', 'DisplayNameZh', 'HotkeysEn', 'HotkeysZh', 'ExpectedActions')) {
  if (-not $variantConfig.ContainsKey($requiredKey)) {
    throw "Variant metadata is missing '$requiredKey': $variantConfigPath"
  }
}
if ($variantConfig.Id -ne $Variant) {
  throw "Variant id does not match its folder: $variantConfigPath"
}

$sourceProfilePak = Join-Path $GamePath 'Mods\Quicksave\Data\Data.pak'
$buildRoot = Join-Path $root "build\$Variant"
if ($WarningOnly) { $buildRoot = Join-Path $root "build\recovery\$Variant" }
$staging = Join-Path $buildRoot 'zzz_QuickOutfit'
$dataRoot = Join-Path $staging 'Data'
$pakRoot = Join-Path $buildRoot 'pak-root'
$pakPath = Join-Path $dataRoot 'QuickOutfit.pak'
$zipPath = Join-Path $dataRoot 'QuickOutfit.zip'
$releaseZipPath = Join-Path $root "build\Quick Outfit Presets V$version - $($variantConfig.Id).zip"

if ($WarningOnly) {
  $releaseZipPath = Join-Path $buildRoot "Quick Outfit V$version - $Variant - UI Recovery.zip"
}

if (-not (Test-Path -LiteralPath $sourceProfilePak)) {
  throw "A complete defaultProfile.xml source was not found at: $sourceProfilePak"
}

foreach ($target in @($staging, $pakRoot)) {
  $resolvedTarget = [IO.Path]::GetFullPath($target)
  $allowedRoot = [IO.Path]::GetFullPath((Join-Path $root 'build')) + [IO.Path]::DirectorySeparatorChar
  if (-not $resolvedTarget.StartsWith($allowedRoot, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to remove path outside repository build directory: $resolvedTarget"
  }
  Remove-Item -LiteralPath $resolvedTarget -Recurse -Force -ErrorAction SilentlyContinue
}
New-Item -ItemType Directory -Path (Join-Path $pakRoot 'Scripts\Startup') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $pakRoot 'Libs\Config') -Force | Out-Null
New-Item -ItemType Directory -Path $dataRoot -Force | Out-Null

Copy-Item -LiteralPath (Join-Path $root 'src\Scripts\Startup\quick_outfit.lua') -Destination (Join-Path $pakRoot 'Scripts\Startup\quick_outfit.lua')
Copy-Item -LiteralPath (Join-Path $root 'mod.manifest') -Destination (Join-Path $staging 'mod.manifest')
Copy-Item -LiteralPath (Join-Path $root 'README_Nexus.txt') -Destination (Join-Path $staging 'README_Nexus.txt')

if (-not $WarningOnly) {
  foreach ($relativePath in @(
    'Libs\UI\Inventory.gfx',
    'Libs\UI\UIElements\Inventory.xml',
    'Libs\UI\UIActions\IGM_Inventory.xml'
)) {
    $source = Join-Path $root "src\$relativePath"
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
      throw "Outfit-tag UI file missing: $source."
    }
    $destination = Join-Path $pakRoot $relativePath
    New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
    Copy-Item -LiteralPath $source -Destination $destination
  }
}
if ($WarningOnly) {
  [IO.File]::WriteAllText((Join-Path $staging 'UI_RECOVERY.txt'), "UI recovery build: no Inventory.gfx or Inventory UI XML overrides. Outfit switching and bag-presence logs remain available. Visual outfit labels are disabled. Exit the game and replace the existing zzz_QuickOutfit folder with this one; then restart the game.", [Text.UTF8Encoding]::new($false))
}

$replacements = @{
  '@VERSION@' = $version
  '@VARIANT_NAME_EN@' = $variantConfig.DisplayNameEn
  '@VARIANT_NAME_ZH@' = $variantConfig.DisplayNameZh
  '@HOTKEYS_EN@' = ($variantConfig.HotkeysEn -join "`r`n")
  '@HOTKEYS_ZH@' = ($variantConfig.HotkeysZh -join "`r`n")
}
foreach ($templatePath in @(
  (Join-Path $pakRoot 'Scripts\Startup\quick_outfit.lua'),
  (Join-Path $staging 'mod.manifest'),
  (Join-Path $staging 'README_Nexus.txt')
)) {
  $template = Get-Content -LiteralPath $templatePath -Raw -Encoding UTF8
  foreach ($token in $replacements.Keys) {
    $template = $template.Replace($token, $replacements[$token])
  }
  if ($template -match '@[A-Z_]+@') {
    throw "Unexpanded template placeholder in: $templatePath"
  }
  [IO.File]::WriteAllText($templatePath, $template, [Text.UTF8Encoding]::new($false))
}

$profile = (tar -xOf $sourceProfilePak 'Libs/Config/defaultProfile.xml') -join "`r`n"
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($profile)) {
  throw 'Could not extract Libs/Config/defaultProfile.xml from the Quicksave mod.'
}

$actions = Get-Content -LiteralPath $actionsPath -Raw -Encoding UTF8
$marker = '<actionmap name="default" version="22">'
if (-not $profile.Contains($marker)) {
  throw 'The source defaultProfile.xml has an unexpected format.'
}

$profile = $profile.Replace($marker, $marker + "`r`n" + $actions)
[IO.File]::WriteAllText((Join-Path $pakRoot 'Libs\Config\defaultProfile.xml'), $profile, [Text.UTF8Encoding]::new($false))

Compress-Archive -Path (Join-Path $pakRoot '*') -DestinationPath $zipPath -CompressionLevel Optimal
Move-Item -LiteralPath $zipPath -Destination $pakPath
Compress-Archive -Path $staging -DestinationPath $releaseZipPath -CompressionLevel Optimal -Force

Write-Host "Built $($variantConfig.DisplayNameEn) variant: $staging"
