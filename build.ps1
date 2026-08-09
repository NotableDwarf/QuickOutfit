param(
  [string]$GamePath = 'D:\Program Files\steam\steamapps\common\KingdomComeDeliverance'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$sourceProfilePak = Join-Path $GamePath 'Mods\Quicksave\Data\Data.pak'
$staging = Join-Path $root 'build\zzz_QuickOutfit'
$dataRoot = Join-Path $staging 'Data'
$pakRoot = Join-Path $root 'build\pak-root'
$pakPath = Join-Path $dataRoot 'QuickOutfit.pak'
$zipPath = Join-Path $dataRoot 'QuickOutfit.zip'
$releaseZipPath = Join-Path $root 'build\Quick Outfit Presets V1.1.0.zip'

if (-not (Test-Path -LiteralPath $sourceProfilePak)) {
  throw "A complete defaultProfile.xml source was not found at: $sourceProfilePak"
}

Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $pakRoot -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path (Join-Path $pakRoot 'Scripts\Startup') -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $pakRoot 'Libs\Config') -Force | Out-Null
New-Item -ItemType Directory -Path $dataRoot -Force | Out-Null

Copy-Item -LiteralPath (Join-Path $root 'src\Scripts\Startup\quick_outfit.lua') -Destination (Join-Path $pakRoot 'Scripts\Startup\quick_outfit.lua')
Copy-Item -LiteralPath (Join-Path $root 'mod.manifest') -Destination (Join-Path $staging 'mod.manifest')
Copy-Item -LiteralPath (Join-Path $root 'README_zh-CN.txt') -Destination (Join-Path $staging 'README_zh-CN.txt')
Copy-Item -LiteralPath (Join-Path $root 'README_EN.txt') -Destination (Join-Path $staging 'README_EN.txt')

$profile = (tar -xOf $sourceProfilePak 'Libs/Config/defaultProfile.xml') -join "`r`n"
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($profile)) {
  throw 'Could not extract Libs/Config/defaultProfile.xml from the Quicksave mod.'
}

$actions = Get-Content -LiteralPath (Join-Path $root 'profile-actions.xml') -Raw
$marker = '<actionmap name="default" version="22">'
if (-not $profile.Contains($marker)) {
  throw 'The source defaultProfile.xml has an unexpected format.'
}

$profile = $profile.Replace($marker, $marker + "`r`n" + $actions)
[IO.File]::WriteAllText((Join-Path $pakRoot 'Libs\Config\defaultProfile.xml'), $profile, [Text.UTF8Encoding]::new($false))

Compress-Archive -Path (Join-Path $pakRoot '*') -DestinationPath $zipPath -CompressionLevel Optimal
Move-Item -LiteralPath $zipPath -Destination $pakPath
Compress-Archive -Path $staging -DestinationPath $releaseZipPath -CompressionLevel Optimal -Force

Write-Host "Built mod: $staging"
