# Presentia - one-time project setup (Windows PowerShell)
# Run from the project folder:  powershell -ExecutionPolicy Bypass -File .\setup.ps1
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

Write-Host "1/4  Generating Android & iOS platform folders..." -ForegroundColor Cyan
flutter create . --org id.presentia --project-name presentia --platforms android,ios
if (Test-Path "test/widget_test.dart") { Remove-Item "test/widget_test.dart" }

Write-Host "2/4  Installing AndroidManifest (camera, location, portrait)..." -ForegroundColor Cyan
Copy-Item "platform/android/AndroidManifest.xml" "android/app/src/main/AndroidManifest.xml" -Force

Write-Host "3/4  Setting minSdk 26, NDK 28.2 and JVM 17 for ML Kit / TFLite / Firebase..." -ForegroundColor Cyan
$gradle = "android/app/build.gradle.kts"
if (-not (Test-Path $gradle)) { $gradle = "android/app/build.gradle" }
$c = Get-Content $gradle -Raw
$c = $c -replace 'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 26'
$c = $c -replace 'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 26'
$c = $c -replace 'ndkVersion\s*=\s*(flutter\.ndkVersion|"27\.0\.12077973")', 'ndkVersion = "28.2.13676358"'
$c = $c -replace 'ndkVersion\s+(flutter\.ndkVersion|"27\.0\.12077973")', 'ndkVersion "28.2.13676358"'
Set-Content $gradle $c -NoNewline

# Some plugins (e.g. tflite_flutter) compile Java for 1.8 but Kotlin for the
# toolchain default, which Gradle rejects. Pin both to 17 in every plugin.
# Must sit before the evaluationDependsOn(":app") block.
$root = "android/build.gradle.kts"
if (Test-Path $root) {
  $r = Get-Content $root -Raw
  if ($r -notmatch 'JvmTarget\.JVM_17') {
    $jvmFix = @'
// Some plugins (e.g. tflite_flutter) compile Java for 1.8 but Kotlin for the
// toolchain default, which Gradle rejects. Pin both to 17 everywhere.
subprojects {
    afterEvaluate {
        extensions.findByType<com.android.build.gradle.BaseExtension>()?.compileOptions {
            sourceCompatibility = JavaVersion.VERSION_17
            targetCompatibility = JavaVersion.VERSION_17
        }
    }
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

'@
    $dep = $r.IndexOf('project.evaluationDependsOn')
    $at = if ($dep -ge 0) { $r.LastIndexOf('subprojects', $dep) } else { -1 }
    if ($at -ge 0) {
      Set-Content $root $r.Insert($at, $jvmFix) -NoNewline
    } else {
      Write-Warning "Could not find evaluationDependsOn in $root - add the JVM 17 block by hand (see CLAUDE.md)."
    }
  }
} else {
  Write-Warning "$root not found - add the JVM 17 block by hand (see CLAUDE.md)."
}

$plist = "ios/Runner/Info.plist"
if (Test-Path $plist) {
  $p = Get-Content $plist -Raw
  if ($p -notmatch 'NSCameraUsageDescription') {
    $keys = @"
	<key>NSCameraUsageDescription</key>
	<string>Kamera dipakai untuk verifikasi wajah saat presensi.</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>Lokasi dipakai untuk memastikan Anda berada di area proyek.</string>
	<key>NSPhotoLibraryUsageDescription</key>
	<string>Foto dipakai sebagai lampiran pengajuan izin.</string>

"@
    $idx = $p.LastIndexOf('</dict>')
    $p = $p.Insert($idx, $keys)
    Set-Content $plist $p -NoNewline
  }
}

Write-Host "4/4  flutter pub get..." -ForegroundColor Cyan
flutter pub get

Write-Host ""
Write-Host "Done. Demo accounts work right away:  flutter run" -ForegroundColor Green
Write-Host "To use real accounts, connect Firebase:  flutterfire configure   (see README.md)" -ForegroundColor Green
