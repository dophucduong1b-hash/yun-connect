# Đóng gói bản cài đặt Windows (.zip portable và .exe installer nếu có Inno Setup).
$ErrorActionPreference = "Stop"

$RootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $RootDir

$VersionLine = Select-String -Path "pubspec.yaml" -Pattern "^version:\s*([^+\s]+)" | Select-Object -First 1
$Version = if ($VersionLine) { $VersionLine.Matches[0].Groups[1].Value } else { "2.0.0" }

New-Item -ItemType Directory -Force -Path "dist" | Out-Null

cargo build --manifest-path rust\yunconnect_core\Cargo.toml --release
flutter build windows --release

$ReleaseDir = "build\windows\x64\runner\Release"
Copy-Item -Path "rust\yunconnect_core\target\release\yunconnect_core.dll" -Destination "$ReleaseDir\yunconnect_core.dll" -Force
$ZipPath = "dist\YunConnect-$Version-windows.zip"
if (Test-Path $ZipPath) { Remove-Item $ZipPath -Force }
Compress-Archive -Path "$ReleaseDir\*" -DestinationPath $ZipPath
Write-Host "Đã tạo bản portable: $ZipPath"

$IsccCandidates = @(
    (Get-Command "ISCC.exe" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles}\Inno Setup 6\ISCC.exe"
) | Where-Object { $_ -and (Test-Path $_) }

$Iscc = $IsccCandidates | Select-Object -First 1
if ($Iscc) {
    & $Iscc "/DMyAppVersion=$Version" "windows\installer\YunConnect.iss"
    Write-Host "Đã tạo bộ cài đặt Windows: dist\YunConnect-Setup-$Version.exe"
} else {
    Write-Host "Không tìm thấy ISCC.exe (Inno Setup 6). Chỉ xuất file ZIP portable."
}
