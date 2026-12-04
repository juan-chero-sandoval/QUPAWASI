param(
    [switch]$Connected,
    [switch]$Release,
    [string]$SupabaseUrl,
    [string]$SupabasePublishableKey,
    [string]$GoogleWebClientId
)

$ErrorActionPreference = 'Stop'
if ($Connected) {
    $projectUri = $null
    if (-not [Uri]::TryCreate($SupabaseUrl, [UriKind]::Absolute, [ref]$projectUri) -or
        $projectUri.Scheme -ne 'https' -or [string]::IsNullOrWhiteSpace($projectUri.Host) -or
        -not $SupabasePublishableKey.StartsWith('sb_publishable_')) {
        throw 'Modo conectado: proporciona -SupabaseUrl HTTPS y -SupabasePublishableKey publicable. No usar claves administrativas.'
    }
} elseif ($SupabaseUrl -or $SupabasePublishableKey) {
    throw 'Para compilar con Supabase debes indicar -Connected; se evita generar una app local por error.'
}
$repoPath = Split-Path -Parent $PSScriptRoot
$mobilePath = Join-Path $repoPath 'apps/mobile'
if (-not (Test-Path -LiteralPath (Join-Path $mobilePath 'pubspec.yaml'))) {
    throw 'La app todavia no existe. Ejecutar primero el PRP F01; esta preparacion no contiene un APK.'
}
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter no esta en PATH. Revisar docs/ENTORNO_Y_APK.md.'
}
if (-not (Get-Command dart -ErrorAction SilentlyContinue)) {
    throw 'Dart no esta en PATH. Verificar la instalacion Flutter.'
}

function Assert-Exit([string]$stepName) {
    if ($LASTEXITCODE -ne 0) {
        throw "Fallo en $stepName (codigo $LASTEXITCODE). Corregir antes del relevo."
    }
}

Push-Location -LiteralPath $mobilePath
try {
    & flutter pub get --enforce-lockfile
    Assert-Exit 'flutter pub get'
    & dart run build_runner build
    Assert-Exit 'generacion Drift'
    $formatPaths = @('lib', 'test')
    if (Test-Path -LiteralPath 'integration_test') {
        $formatPaths += 'integration_test'
    }
    & dart format --output=none --set-exit-if-changed @formatPaths
    Assert-Exit 'dart format (comprobacion)'
    & flutter analyze
    Assert-Exit 'flutter analyze'
    & flutter test
    Assert-Exit 'flutter test'
    # Release must regenerate the native plugin registry for its build mode;
    # --no-pub can retain integration_test from the preceding debug tests.
    $buildMode = if ($Release) { 'release' } else { 'debug' }
    $buildArgs = @('build', 'apk', "--$buildMode")
    if (-not $Release) { $buildArgs += '--no-pub' }
    if ($Connected) {
        $buildArgs += @(
            '--dart-define=SUPABASE_TRANSACTIONS=true',
            "--dart-define=SUPABASE_URL=$SupabaseUrl",
            "--dart-define=SUPABASE_PUBLISHABLE_KEY=$SupabasePublishableKey"
        )
        if (-not [string]::IsNullOrWhiteSpace($GoogleWebClientId)) {
            $buildArgs += "--dart-define=GOOGLE_WEB_CLIENT_ID=$GoogleWebClientId"
        }
    }
    & flutter @buildArgs
    Assert-Exit "flutter build apk --$buildMode"
    $variant = if ($Connected) { 'Supabase conectado' } else { 'SQLite local' }
    Write-Output "OK: formato, analisis, tests y APK $buildMode ($variant). Aun falta verificar instalacion/recorrido en Android y servidor si corresponde."
}
finally {
    Pop-Location
}
