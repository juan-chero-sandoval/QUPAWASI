param([string]$PostgresBin='C:/Program Files/PostgreSQL/18/bin')
$ErrorActionPreference='Stop'
$repoPath=Split-Path -Parent $PSScriptRoot
$testRoot=Join-Path $repoPath ('artifacts/c06-postgres-'+[guid]::NewGuid().ToString('N'))
$clusterPath=Join-Path $testRoot 'cluster'
New-Item -ItemType Directory -Path $testRoot | Out-Null
$testPort=55439
& (Join-Path $PSScriptRoot 'preparar_sql_mobile.ps1') | Out-Null
function Assert-Step([string]$label) { if($LASTEXITCODE -ne 0){throw "Falló $label"} }
& "$PostgresBin/initdb.exe" -D $clusterPath -U qupawasi_test_owner --encoding=UTF8 --locale=C --auth=trust *> (Join-Path $testRoot 'initdb.log')
Assert-Step 'initdb local'
try {
  # Wait only for pg_ctl, not its long-lived server descendants. Native file
  # redirection also prevents a server from retaining PowerShell output pipes.
  $startArgs=@('-D', $clusterPath, '-l', (Join-Path $testRoot 'postgres.log'), '-o', "`"-h 127.0.0.1 -p $testPort`"", '-w','-t','20','start')
  $starter=Start-Process -FilePath "$PostgresBin/pg_ctl.exe" -ArgumentList $startArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $testRoot 'start.log') -RedirectStandardError (Join-Path $testRoot 'start-error.log')
  if(-not $starter.WaitForExit(30000) -or $starter.ExitCode -ne 0){throw 'Falló arranque local. Revisar artifacts/c06-postgres-*.'}
  foreach($sqlPath in @('supabase/tests/base_fixture.sql','artifacts/c06-despliegue/aplicar-mobile.sql','supabase/tests/mobile_contract_test.sql','supabase/verify_mobile.sql')) {
    & "$PostgresBin/psql.exe" -X -w -h 127.0.0.1 -p $testPort -U qupawasi_test_owner -d postgres -v ON_ERROR_STOP=1 -f (Join-Path $repoPath $sqlPath)
    Assert-Step $sqlPath
  }
  Write-Output 'OK: contratos SQL probados en PostgreSQL local con datos sintéticos; no acredita esquema alojado.'
} finally {
  & "$PostgresBin/pg_ctl.exe" -D $clusterPath -m fast -w -t 20 stop *> (Join-Path $testRoot 'stop.log')
}
