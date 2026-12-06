# Android sürüm (release) imza anahtarı üretir ve app/android/key.properties yazar.
# Şifreyi SEN girersin; hiçbir yere gönderilmez. Anahtar ve key.properties repoya girmez
# (.gitignore). Anahtarı kaybedersen aynı uygulamanın güncellemesini imzalayamazsın:
# upload-keystore.jks dosyasını ve şifreyi güvenli bir yerde yedekle.
#
# Kullanım:  powershell -ExecutionPolicy Bypass -File scripts\make-release-key.ps1
$ErrorActionPreference = 'Stop'
$android = Join-Path $PSScriptRoot '..\app\android' | Resolve-Path
$store = Join-Path $android 'upload-keystore.jks'
$props = Join-Path $android 'key.properties'

if (Test-Path $store) {
    Write-Host "Zaten var: $store (silmeden yenisi üretilmez)"
    exit 1
}
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (-not $keytool) { throw 'keytool bulunamadı (JDK 17 kurulu ve PATH''te olmalı)' }

$secure = Read-Host 'Anahtar şifresi (en az 8 karakter)' -AsSecureString
$again = Read-Host 'Şifre (tekrar)' -AsSecureString
$plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
$plain2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($again))
if ($plain -ne $plain2) { throw 'Şifreler aynı değil' }
if ($plain.Length -lt 8) { throw 'Şifre en az 8 karakter olmalı' }

& $keytool -genkeypair -v -keystore $store -storetype JKS -keyalg RSA -keysize 2048 `
    -validity 10000 -alias upload -storepass $plain -keypass $plain `
    -dname 'CN=Ortak Harcama, OU=Bitirme, O=Bitirme, C=TR'
if ($LASTEXITCODE -ne 0) { throw 'keytool başarısız oldu' }

@"
storePassword=$plain
keyPassword=$plain
keyAlias=upload
storeFile=upload-keystore.jks
"@ | Set-Content -Encoding ascii $props

Write-Host "Hazır. Anahtar: $store"
Write-Host 'Sürüm APK: cd app; flutter build apk --release --dart-define=API_BASE_URL=https://<sunucu>'
