# SPDX-License-Identifier: GPL-2.0-only
$ErrorActionPreference = 'Stop'
$dest = Join-Path (Split-Path $PSScriptRoot) '.local'
New-Item -ItemType Directory -Path $dest -Force | Out-Null
$deb = 'https://packages.denialwm.org/apt/pool/main/d/denial'
$files = @(
    @('base-arm64.tar.gz','https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.5-base-arm64.tar.gz','a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2'),
    @('denial_0.7.14-1_arm64.deb',"$deb/denial_0.7.14-1_arm64.deb",'d59c0efa6c1a758b9e551ea13bece36ad19c77a4d17031bf9fe02980ed4e4418'),
    @('denial-flutter-engine_0.7.14-1_arm64.deb',"$deb/denial-flutter-engine_0.7.14-1_arm64.deb",'702e1243b20844c034a23b5f6285c4acd55f11e0a5827f8446e0516632549bbb')
)
foreach ($item in $files) {
    $file = Join-Path $dest $item[0]
    if (!(Test-Path -LiteralPath $file)) {
        Invoke-WebRequest -Uri $item[1] -OutFile "$file.part"
        if ((Get-FileHash -LiteralPath "$file.part").Hash -ne $item[2]) { throw "Bad hash for $file" }
        Move-Item -LiteralPath "$file.part" -Destination $file
    }
    if ((Get-FileHash -LiteralPath $file).Hash -ne $item[2]) { throw "Bad hash for $file" }
    Write-Output "Verified $file"
}
