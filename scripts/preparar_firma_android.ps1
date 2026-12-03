param([string]$JavaBin='C:/Program Files/Android/Android Studio/jbr/bin')
$ErrorActionPreference='Stop'
$repoPath=Split-Path -Parent $PSScriptRoot
$androidPath=Join-Path $repoPath 'apps/mobile/android'
$propertiesPath=Join-Path $androidPath 'key.properties'
$signingPath=Join-Path $androidPath 'signing'
$keystorePath=Join-Path $signingPath 'qupawasi-upload.jks'
if((Test-Path -LiteralPath $propertiesPath) -or (Test-Path -LiteralPath $keystorePath)) {
  throw 'Ya existe una configuración de firma. Se conserva; no se genera otra identidad.'
}
if(Test-Path Env:QUPAWASI_SIGNING_PASSWORD){throw 'La variable temporal de firma ya está ocupada.'}
& git -C $repoPath check-ignore --quiet -- apps/mobile/android/key.properties
if($LASTEXITCODE -ne 0){throw 'key.properties debe estar excluido de Git antes de generar la firma.'}
& git -C $repoPath check-ignore --quiet -- apps/mobile/android/signing/qupawasi-upload.jks
if($LASTEXITCODE -ne 0){throw 'El keystore debe estar excluido de Git.'}
New-Item -ItemType Directory -Force -Path $signingPath | Out-Null
$signingPassword=[Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
try {
  $env:QUPAWASI_SIGNING_PASSWORD=$signingPassword
  & "$JavaBin/keytool.exe" -genkeypair -noprompt -keystore $keystorePath -storetype PKCS12 -alias qupawasi-upload -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=QUPAWASI Android, O=QUPAWASI, C=PE' -storepass:env QUPAWASI_SIGNING_PASSWORD -keypass:env QUPAWASI_SIGNING_PASSWORD
  if($LASTEXITCODE -ne 0){throw 'No se pudo generar la firma. No se escribió key.properties.'}
  @("storeFile=$($keystorePath.Replace('\','/'))","storePassword=$signingPassword",'keyAlias=qupawasi-upload',"keyPassword=$signingPassword") | Set-Content -LiteralPath $propertiesPath -Encoding ascii
  Write-Output 'Firma local creada. Conserva una copia privada del keystore y key.properties; no los publiques.'
} finally {
  Remove-Item Env:QUPAWASI_SIGNING_PASSWORD -ErrorAction SilentlyContinue
  $signingPassword=$null
}
