$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$logs = (& docker logs emberbank-tunnel 2>&1) | Out-String
$ErrorActionPreference = $prevEap

$matchesList = [regex]::Matches($logs, "https://[a-zA-Z0-9\-]+\.trycloudflare\.com")
if ($matchesList.Count -gt 0) {
  $url = $matchesList[$matchesList.Count - 1].Value
  Write-Host "ACTIVE_TUNNEL_URL=$url"
  $health = & curl.exe -sS -w " (HTTP %{http_code}, TLS_VERIFY=%{ssl_verify_result})" "$url/health"
  Write-Host "HTTPS_HEALTH_CHECK=$health"
  $ready = & curl.exe -sS -w " (HTTP %{http_code})" "$url/ready"
  Write-Host "HTTPS_READY_CHECK=$ready"
} elseif ($logs -match "Starting named Cloudflare Tunnel") {
  Write-Host "Named Cloudflare Tunnel active (using configured custom domain)."
} else {
  Write-Error "No active Cloudflare Tunnel URL found in emberbank-tunnel logs yet."
}
