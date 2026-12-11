param()
$ErrorActionPreference='Stop'
$repoPath=Split-Path -Parent $PSScriptRoot
$outputPath=Join-Path $repoPath 'artifacts/c06-despliegue'
New-Item -ItemType Directory -Force -Path $outputPath | Out-Null
$sqlParts=@('begin;',"select pg_advisory_xact_lock(hashtextextended('qupawasi-mobile-schema',0));",
  (Get-Content -Raw -LiteralPath (Join-Path $repoPath 'supabase/preflight_mobile.sql')))
foreach($source in @('supabase/migrations/20261119000100_mobile_transactions.sql','supabase/migrations/20261203000100_mobile_admin_catalog.sql','supabase/migrations/20261210000100_mobile_qr_hardening.sql','supabase/migrations/20261210000200_mobile_reward_icons.sql')) {
  $body=Get-Content -Raw -LiteralPath (Join-Path $repoPath $source)
  $body=[regex]::Replace($body,'(?m)^begin;\r?$','')
  $body=[regex]::Replace($body,'(?m)^commit;\r?$','')
  $sqlParts += $body
}
$sqlParts += 'commit;'
$targetPath=Join-Path $outputPath 'aplicar-mobile.sql'
$sqlParts -join "`n" | Set-Content -LiteralPath $targetPath -Encoding utf8
Copy-Item -LiteralPath (Join-Path $repoPath 'supabase/verify_mobile.sql') -Destination (Join-Path $outputPath 'verificar-mobile.sql')
Write-Output $targetPath
(Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash
