param(
    [string]$FlutterVersion = "3.50.2"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$ToolRoot = Join-Path $PSScriptRoot ".sdk"
$DownloadRoot = Join-Path $PSScriptRoot ".downloads"
$FlutterHome = Join-Path $ToolRoot "flutter-$FlutterVersion"
$FlutterExecutable = Join-Path $FlutterHome "bin\flutter.bat"
$AndroidSdk = Join-Path $ToolRoot "android-sdk"
$SdkManager = Join-Path $AndroidSdk "cmdline-tools\latest\bin\sdkmanager.bat"
$FlutterArchive = Join-Path $DownloadRoot "flutter_windows_$FlutterVersion-stable.zip"
$AndroidArchive = Join-Path $DownloadRoot "commandlinetools-win_latest.zip"
$AndroidPackageFile = Join-Path $DownloadRoot "android-packages.txt"
$AndroidPackages = @(
    "platform-tools",
    "platforms;android-36",
    "build-tools;36.0.0",
    "ndk;28.2.13676358"
)

New-Item -ItemType Directory -Force -Path $ToolRoot, $DownloadRoot | Out-Null
if (-not (Get-Command java.exe -ErrorAction SilentlyContinue)) {
    throw "Java 17 or newer is required. Install a JDK and add java.exe to PATH."
}

if (-not (Test-Path $FlutterExecutable)) {
    if (-not (Test-Path $FlutterArchive)) {
        Invoke-WebRequest `
            -Uri "https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/flutter_windows_$FlutterVersion-stable.zip" `
            -OutFile $FlutterArchive
    }
    $FlutterExtract = Join-Path $DownloadRoot "flutter-extract"
    if (Test-Path $FlutterExtract) {
        Remove-Item -LiteralPath $FlutterExtract -Recurse -Force
    }
    Expand-Archive -LiteralPath $FlutterArchive -DestinationPath $FlutterExtract -Force
    Move-Item -LiteralPath (Join-Path $FlutterExtract "flutter") -Destination $FlutterHome
    Remove-Item -LiteralPath $FlutterExtract -Recurse -Force
}

if (-not (Test-Path $SdkManager)) {
    if (-not (Test-Path $AndroidArchive)) {
        Invoke-WebRequest `
            -Uri "https://dl.google.com/android/repository/commandlinetools-win_latest.zip" `
            -OutFile $AndroidArchive
    }
    $AndroidExtract = Join-Path $DownloadRoot "android-tools-extract"
    if (Test-Path $AndroidExtract) {
        Remove-Item -LiteralPath $AndroidExtract -Recurse -Force
    }
    Expand-Archive -LiteralPath $AndroidArchive -DestinationPath $AndroidExtract -Force
    $AndroidToolsHome = Join-Path $AndroidSdk "cmdline-tools"
    New-Item -ItemType Directory -Force -Path $AndroidToolsHome | Out-Null
    Move-Item `
        -LiteralPath (Join-Path $AndroidExtract "cmdline-tools") `
        -Destination (Join-Path $AndroidToolsHome "latest")
    Remove-Item -LiteralPath $AndroidExtract -Recurse -Force
}

$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
$env:PATH = "$(Join-Path $AndroidSdk 'platform-tools');$(Join-Path $FlutterHome 'bin');$env:PATH"

$LicenseAnswers = Join-Path $DownloadRoot "license-answers.txt"
[System.IO.File]::WriteAllText(
    $LicenseAnswers,
    ("y`n" * 100),
    [System.Text.Encoding]::ASCII
)
$LicenseProcess = Start-Process `
    -FilePath $SdkManager `
    -ArgumentList @("--sdk_root=$AndroidSdk", "--licenses") `
    -RedirectStandardInput $LicenseAnswers `
    -NoNewWindow `
    -Wait `
    -PassThru
if ($LicenseProcess.ExitCode -ne 0) {
    throw "Android SDK license acceptance failed with exit code $($LicenseProcess.ExitCode)."
}

[System.IO.File]::WriteAllLines(
    $AndroidPackageFile,
    $AndroidPackages,
    [System.Text.UTF8Encoding]::new($false)
)
& $SdkManager "--sdk_root=$AndroidSdk" "--package_file=$AndroidPackageFile"
if ($LASTEXITCODE -ne 0) {
    throw "Android SDK package installation failed with exit code $LASTEXITCODE."
}
foreach ($RequiredPath in @(
        "platform-tools",
        "platforms\android-36",
        "build-tools\36.0.0",
        "ndk\28.2.13676358"
    )) {
    if (-not (Test-Path (Join-Path $AndroidSdk $RequiredPath))) {
        throw "Android SDK package was not installed: $RequiredPath"
    }
}

Push-Location $ProjectRoot
try {
    & $FlutterExecutable pub get
    if ($LASTEXITCODE -ne 0) {
        throw "flutter pub get failed with exit code $LASTEXITCODE."
    }

    dart format lib test
    if ($LASTEXITCODE -ne 0) {
        throw "Dart formatting check failed with exit code $LASTEXITCODE."
    }

    & $FlutterExecutable analyze --no-pub --no-fatal-infos
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter analysis failed with exit code $LASTEXITCODE."
    }

    & $FlutterExecutable test --no-pub --concurrency=1 --reporter expanded
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter tests failed with exit code $LASTEXITCODE."
    }

    & $FlutterExecutable build apk --release --split-per-abi --target-platform android-arm64,android-arm --android-skip-build-dependency-validation
    if ($LASTEXITCODE -ne 0) {
        throw "Release APK build failed with exit code $LASTEXITCODE."
    }
}
finally {
    Pop-Location
}

Write-Host "Release APKs:"
Get-ChildItem (Join-Path $ProjectRoot "build\app\outputs\flutter-apk") -Filter "*.apk" |
    ForEach-Object { Write-Host $_.FullName }
