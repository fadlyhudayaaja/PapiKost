param([string]$ProviderEnvFile, [switch]$LiveMedia, [switch]$LiveChat)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
$secretOverride = Join-Path (Get-Location) 'functions/.secret.local'
$created = $false
try {
  if (Test-Path -LiteralPath $secretOverride) { throw 'Existing functions/.secret.local: move your override before running this isolated suite.' }
  if ($LiveMedia -or $LiveChat) {
    $env:PAPIKOST_TEST_ENV_FILE = (Resolve-Path -LiteralPath $ProviderEnvFile).Path
  }
  $env:TEST_LIVE_MEDIA = [int]$LiveMedia.IsPresent
  $env:TEST_LIVE_CHAT = [int]$LiveChat.IsPresent
  $env:FUNCTIONS_DISCOVERY_TIMEOUT = '90'
  Set-Content -LiteralPath $secretOverride -Encoding ascii -Value @('CLOUDINARY_API_SECRET=test','CLOUDINARY_API_KEY=test','GEMINI_API_KEY=test')
  $created = $true
  & firebase.cmd emulators:exec --config firebase.test.json --project demo-papikost --only auth,firestore,functions "node --test functions/test-emulator.mjs"
  if ($LASTEXITCODE -ne 0) { throw 'Functions integration suite failed.' }
} finally {
  if ($created) { Remove-Item -LiteralPath $secretOverride }
  Pop-Location
}
