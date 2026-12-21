[CmdletBinding()]
param(
    [string]$FlutterCommand = "",
    [switch]$SkipPubGet,
    [switch]$NoSplitPerAbi,
    [switch]$Arm64
)

$ErrorActionPreference = "Stop"

$RepositoryRoot = Split-Path -Parent $PSScriptRoot
$DefaultFlutterCommand = "D:\dsh\tools\bin\flutter.cmd"
$DefaultFlutterRoot = "D:\dsh\tools\flutter"
$DefaultToolRoot = "D:\dsh\tools"
$DefaultPubCache = Join-Path $DefaultToolRoot "pub-cache"
$DefaultTemp = Join-Path $DefaultToolRoot "temp"
$DefaultFlutterAppData = Join-Path $DefaultToolRoot "flutter-user"
$DefaultFlutterLocalData = Join-Path $DefaultToolRoot "flutter-local"
$DefaultGradleHome = Join-Path $DefaultToolRoot "gradle-cache"

function Resolve-FlutterCommand {
    if ($FlutterCommand) {
        if (-not (Test-Path -LiteralPath $FlutterCommand)) {
            throw "Flutter command not found: $FlutterCommand"
        }
        return (Resolve-Path -LiteralPath $FlutterCommand).Path
    }

    if ($env:FLUTTER_ROOT -and (Test-Path (Join-Path $env:FLUTTER_ROOT "bin\flutter.bat"))) {
        return (Join-Path $env:FLUTTER_ROOT "bin\flutter.bat")
    }

    if (Test-Path -LiteralPath $DefaultFlutterCommand) {
        return $DefaultFlutterCommand
    }

    $flutter = Get-Command flutter -ErrorAction SilentlyContinue
    if ($flutter) {
        return $flutter.Source
    }

    throw "Flutter 3.47.9 was not found. Pass -FlutterCommand with the Flutter launcher path."
}

function Get-FlutterVersion {
    param([string]$Command)

    $versionOutput = (& $Command --version 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) {
        throw "Unable to run Flutter: $Command`n$versionOutput"
    }

    $match = [regex]::Match($versionOutput, "Flutter\s+(\d+\.\d+\.\d+)")
    if (-not $match.Success) {
        throw "Unable to determine Flutter version from output:`n$versionOutput"
    }

    return $match.Groups[1].Value
}

function Get-MaterialUiDirectory {
    $config = Join-Path $RepositoryRoot ".dart_tool\package_config.json"
    $package = (Get-Content -LiteralPath $config -Raw | ConvertFrom-Json).packages |
        Where-Object { $_.name -eq "material_ui" }

    if (-not $package) {
        throw "material_ui was not found in Pub cache. Run flutter pub get first."
    }

    return [Uri]::new([Uri]$config, [string]$package.rootUri).LocalPath
}

function Apply-PatchIfNeeded {
    param(
        [string]$PackageDirectory,
        [string]$PatchFile
    )

    Push-Location $PackageDirectory
    try {
        & git apply --check $PatchFile 2>$null
        if ($LASTEXITCODE -eq 0) {
            & git apply $PatchFile
            if ($LASTEXITCODE -ne 0) {
                throw "Failed to apply patch: $PatchFile"
            }
            Write-Host "Applied $([IO.Path]::GetFileName($PatchFile))"
            return
        }

        & git apply --reverse --check $PatchFile 2>$null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Already applied $([IO.Path]::GetFileName($PatchFile))"
            return
        }

        throw "Patch does not apply cleanly and is not already applied: $PatchFile"
    }
    finally {
        Pop-Location
    }
}

$flutter = Resolve-FlutterCommand
$flutterVersion = Get-FlutterVersion $flutter
if ($flutterVersion -ne "3.47.9") {
    throw "This project requires Flutter 3.47.9, but found Flutter $flutterVersion at $flutter"
}

$flutterRoot = if ($env:FLUTTER_ROOT -and (Test-Path (Join-Path $env:FLUTTER_ROOT "bin"))) {
    $env:FLUTTER_ROOT
} elseif (Test-Path -LiteralPath $DefaultFlutterRoot) {
    $DefaultFlutterRoot
} else {
    Split-Path -Parent (Split-Path -Parent $flutter)
}

New-Item -ItemType Directory -Force -Path $DefaultPubCache, $DefaultTemp,
    $DefaultFlutterAppData, $DefaultFlutterLocalData, $DefaultGradleHome | Out-Null

$env:FLUTTER_ROOT = $flutterRoot
$env:GITHUB_WORKSPACE = $RepositoryRoot
$env:APPDATA = $DefaultFlutterAppData
$env:LOCALAPPDATA = $DefaultFlutterLocalData
$env:PUB_CACHE = $DefaultPubCache
$env:TEMP = $DefaultTemp
$env:TMP = $DefaultTemp
$env:GRADLE_USER_HOME = $DefaultGradleHome

Push-Location $RepositoryRoot
try {
    if (-not $SkipPubGet) {
        & $flutter pub get
        if ($LASTEXITCODE -ne 0) {
            throw "flutter pub get failed with exit code $LASTEXITCODE"
        }
    }

    $materialUiDirectory = Get-MaterialUiDirectory
    $materialPatchDirectory = Join-Path $RepositoryRoot "lib\scripts\material"
    $materialPatches = Get-ChildItem -LiteralPath $materialPatchDirectory -Filter "*.patch" |
        Where-Object { $_.Name -notlike "*_ios_*" } |
        Sort-Object Name

    foreach ($patch in $materialPatches) {
        Apply-PatchIfNeeded $materialUiDirectory $patch.FullName
    }

    $buildArguments = @("build", "apk", "--release")
    if (-not $NoSplitPerAbi) {
        $buildArguments += "--split-per-abi"
    }
    if ($Arm64) { $buildArguments += "--target-platform=android-arm64" }
    $buildArguments += if ($SkipPubGet) { "--no-pub" } else { "--pub" }

    & $flutter @buildArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter APK build failed with exit code $LASTEXITCODE"
    }

    $apkDirectory = Join-Path $RepositoryRoot "build\app\outputs\flutter-apk"
    $filter = if ($Arm64 -and !$NoSplitPerAbi) { "*-arm64-v8a-release.apk" } else { "*-release.apk" }
    $apks = Get-ChildItem -LiteralPath $apkDirectory -Filter $filter |
        Sort-Object Name

    if (-not $apks) {
        throw "Build completed but no release APK was found in $apkDirectory"
    }

    Write-Host ""
    Write-Host "Release APKs:"
    foreach ($apk in $apks) {
        Write-Host ("  {0} ({1:N2} MB)" -f $apk.FullName, ($apk.Length / 1MB))
    }
}
finally {
    Pop-Location
}
