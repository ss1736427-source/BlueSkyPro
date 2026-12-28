# MapTiler transport diagnostic, Windows PowerShell 5.1 / PowerShell 7.
# Makes four HTTPS GET requests to MapTiler after nonsecret input checks.
# Also reports fixed diagnostic codes from the most recent local map startup.
# Clipboard mode reads only after the user explicitly copies the current key.
# No key, URL query, response body
# or raw exception is printed or stored. This does not validate flight safety.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

function Invoke-DemProbe {
    param([string]$Label, [string]$Path, [string]$Accept, [string]$UserAgent = 'BlueSkyPRO-DEM/1.0')
    $request = $null
    $response = $null
    try {
        $uri = 'https://api.maptiler.com' + $Path + '?key=' + [Uri]::EscapeDataString($key)
        $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, [Uri]$uri)
        $request.Headers.UserAgent.ParseAdd($UserAgent)
        $request.Headers.Accept.ParseAdd($Accept)
        $response = $client.SendAsync($request).GetAwaiter().GetResult()
        $status = [int]$response.StatusCode
        $media = ''
        if ($null -ne $response.Content.Headers.ContentType) {
            $media = $response.Content.Headers.ContentType.MediaType
        }
        if ($media -notin @('application/json','image/webp','text/plain','text/html')) {
            if ($media) { $media = 'OTHER' } else { $media = 'MISSING' }
        }
        $bytes = $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
        $detail = 'NONE'
        if ($status -eq 200 -and $Accept -eq 'application/json') {
            try {
                $metadata = ConvertFrom-Json -InputObject ([Text.Encoding]::UTF8.GetString($bytes))
                if ($Label -eq 'MAP_STYLE_HYBRID') {
                    if ($metadata.version -eq 8 -and $null -ne $metadata.sources -and $metadata.layers) {
                        $detail = 'STYLE_JSON_OK'
                    } else { $detail = 'STYLE_JSON_INVALID' }
                } elseif ($metadata.tiles -and $metadata.tiles.Count -gt 0) {
                    $detail = 'TILEJSON_OK'
                } else { $detail = 'TILEJSON_NO_TILES' }
            } catch { $detail = 'INVALID_JSON' }
        } elseif ($status -eq 200 -and $Accept -eq 'image/webp') {
            if ($bytes.Length -ge 12 -and
                [Text.Encoding]::ASCII.GetString($bytes,0,4) -eq 'RIFF' -and
                [Text.Encoding]::ASCII.GetString($bytes,8,4) -eq 'WEBP') {
                $detail = 'WEBP_SIGNATURE_OK'
            } else { $detail = 'NOT_WEBP' }
        } elseif ($status -ge 400) {
            # Never print the remote body: it may contain a credential.
            $hint = [Text.Encoding]::UTF8.GetString($bytes,0,[Math]::Min(4096,$bytes.Length))
            if ($hint -match '(quota|rate[\s-]*limit|usage limit|suspend)') {
                $detail = 'POSSIBLE_QUOTA_OR_LIMIT'
            } elseif ($hint -match '(user.agent|origin|referer|referrer|restrict)') {
                $detail = 'POSSIBLE_CLIENT_RESTRICTION'
            } elseif ($hint -match '(invalid[\s-]+(?:api[\s-]+)?key|(?:api[\s-]+)?key\s+(?:is\s+)?invalid)') {
                $detail = 'PROVIDER_INVALID_KEY_TEXT'
            } elseif ($hint -match '(missing[\s-]+(?:api[\s-]+)?key|(?:api[\s-]+)?key\s+(?:is\s+)?missing)') {
                $detail = 'PROVIDER_MISSING_KEY_TEXT'
            } elseif ($hint -match '(expired[\s-]+(?:api[\s-]+)?key|(?:api[\s-]+)?key\s+(?:is\s+)?expired)') {
                $detail = 'PROVIDER_EXPIRED_KEY_TEXT'
            } elseif ($hint -match '(invalid|missing|expired|unauthorized|forbidden|key)') {
                $detail = 'POSSIBLE_AUTHORIZATION'
            } else { $detail = 'PROVIDER_ERROR_UNCLASSIFIED' }
        } elseif ($status -ge 300) { $detail = 'REDIRECT_NOT_FOLLOWED' }

        Write-Host ('{0}: HTTP {1}; TYPE {2}; BYTES {3}; {4}' -f $Label,$status,$media,$bytes.Length,$detail)
    } catch {
        # Exception messages can contain the URL, so report only a fixed code.
        Write-Host ($Label + ': NETWORK_OR_LOCAL_ERROR')
    } finally {
        if ($null -ne $response) { $response.Dispose() }
        if ($null -ne $request) { $request.Dispose() }
    }
}

# Local log can contain URLs: only emit a fixed summary, never raw lines.
function Write-MapStartupSummary {
    try {
        $mapEnv = -not [string]::IsNullOrWhiteSpace($env:BLUESKY_MAPTILER_API_KEY)
        Write-Host ('MAPTILER_ENV_OVERRIDE_PRESENT: {0}' -f $mapEnv)
        $log = Join-Path ([IO.Path]::GetTempPath()) 'BlueSkyPRO-startup-diagnostic.log'
        if (-not (Test-Path -LiteralPath $log -PathType Leaf)) {
            Write-Host 'MAP_LOG: NOT_FOUND'
            return
        }
        $lines = @(Get-Content -LiteralPath $log -Tail 4000)
        $startIndex = -1
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match 'START: main entered') { $startIndex = $i }
        }
        if ($startIndex -lt 0) {
            Write-Host 'MAP_LOG: LATEST_SESSION_NOT_IDENTIFIED'
            return
        }
        $recent = @($lines[$startIndex..($lines.Count - 1)])
        $keySource = 'UNAVAILABLE'
        $keyLength = 'UNAVAILABLE'
        $profileUa = 'UNAVAILABLE'
        $pageUa = 'UNAVAILABLE'
        foreach ($line in $recent) {
            if ($line -match 'MAPTILER_UNIFIED_KEY_SOURCE: (UNIFIED_ENV|UNIFIED_VAULT|MISSING); LENGTH: ([0-9]{1,4})') {
                $keySource = $Matches[1]
                $keyLength = $Matches[2]
            }
            if ($line -match 'BLUESKY_MAP_UA_PROFILE_MATCH=(true|false)') { $profileUa = $Matches[1].ToUpperInvariant() }
            if ($line -match 'BLUESKY_MAP_UA_PAGE_MATCH=(true|false)') { $pageUa = $Matches[1].ToUpperInvariant() }
        }
        Write-Host ('MAP_LOG_KEY: SOURCE={0}; LENGTH={1}' -f $keySource,$keyLength)
        Write-Host ('MAP_LOG_UA: PROFILE_MATCH={0}; PAGE_MATCH={1}' -f $profileUa,$pageUa)
        $errors = @($recent | Where-Object {
            $_ -match 'MapTiler map error:|MapTiler SDK load failed:|Map diagnostic:'
        })
        $uaWarnings = @($recent | Where-Object {
            $_ -match 'httpUserAgent|mapClientUserAgent' -and $_ -match 'Error|WARNING|TypeError'
        })
        $codeList = @()
        foreach ($line in $errors) {
            $detail = ($line -split 'MapTiler map error:|MapTiler SDK load failed:|Map diagnostic:',2)[-1]
            if ($detail -match '403|Forbidden') { $codeList += 'HTTP_403_OR_FORBIDDEN' }
            elseif ($detail -match '401|Unauthorized') { $codeList += 'HTTP_401_OR_UNAUTHORIZED' }
            elseif ($detail -match '429|Too Many Requests') { $codeList += 'HTTP_429_OR_RATE_LIMIT' }
            elseif ($detail -match '404|Not Found') { $codeList += 'HTTP_404_OR_NOT_FOUND' }
            elseif ($detail -match 'CORS|Cross-Origin|Access-Control-Allow-Origin') { $codeList += 'CORS' }
            elseif ($detail -match 'style has not finished loading') { $codeList += 'STYLE_TIMEOUT' }
            elseif ($detail -match 'tiles are still loading') { $codeList += 'TILES_LOADING' }
            elseif ($detail -match 'Failed to fetch|NetworkError|net::ERR_') { $codeList += 'NETWORK_ERROR' }
            else { $codeList += 'UNCLASSIFIED' }
        }
        $started = @($recent | Where-Object { $_ -match 'BLUESKY_WEBENGINE_HTML_LOAD_STARTED' }).Count -gt 0
        Write-Host ('MAP_LOG: HTML_START={0}; ERROR_COUNT={1}; UA_WARNING_COUNT={2}' -f $started,$errors.Count,$uaWarnings.Count)
        if ($codeList.Count -gt 0) {
            Write-Host ('MAP_LOG_CODES: ' + (($codeList | Sort-Object -Unique) -join ','))
        } else { Write-Host 'MAP_LOG_CODES: NONE' }
    } catch { Write-Host 'MAP_LOG: LOCAL_READ_ERROR' }
}

$secret = $null
$bstr = [IntPtr]::Zero
$key = $null
$handler = $null
$client = $null
try {
    $mode = Read-Host 'Select input: 1 = hidden manual input, 2 = copy API key from MapTiler (recommended)'
    if ($mode -eq '2') {
        Write-Host 'Switch to MapTiler, copy ONLY the current key, then return to this window.'
        $secret = Read-Host 'Press Enter without pasting the key' -AsSecureString
        $key = ([string](Get-Clipboard -Raw)).Trim()
    } elseif ($mode -eq '1') {
        $secret = Read-Host 'Enter your existing MapTiler API key (hidden)' -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
        $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr).Trim()
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        $bstr = [IntPtr]::Zero
    } else {
        Write-Host 'INPUT_CANCELLED'
        return
    }
    # Length and shape are nonsecret sanity checks, not provider validation.
    Write-Host ('KEY_LENGTH: {0}' -f $key.Length)
    if ([string]::IsNullOrWhiteSpace($key)) {
        Write-Host 'NO_KEY_ENTERED'
    } elseif ($key.Length -lt 8 -or $key.Length -gt 256 -or $key -match '\s|https?://') {
        Write-Host 'KEY_INPUT_SUSPECT: copy the API key itself, not a URL or one character. No request sent.'
    } else {
        $handler = [System.Net.Http.HttpClientHandler]::new()
        $handler.AllowAutoRedirect = $false
        $client = [System.Net.Http.HttpClient]::new($handler)
        $client.Timeout = [TimeSpan]::FromSeconds(20)
        $client.MaxResponseContentBufferSize = 2097152
        Write-Host 'MapTiler map + DEM transport probe - no flight authorization'
        Invoke-DemProbe 'MAP_STYLE_HYBRID' '/maps/hybrid-v4/style.json' 'application/json' 'BlueSkyPRO-MAP/1.0'
        Invoke-DemProbe 'SATELLITE_METADATA' '/tiles/satellite-v2/tiles.json' 'application/json'
        Invoke-DemProbe 'DEM_METADATA' '/tiles/terrain-rgb-v2/tiles.json' 'application/json'
        Invoke-DemProbe 'DEM_TILE_14_8550_5792' '/tiles/terrain-rgb-v2/14/8550/5792.webp' 'image/webp'
        Write-MapStartupSummary
        Write-Host 'Share only KEY_LENGTH, the HTTP results and MAP_LOG summary, never the API key or raw log.'
        if ($mode -eq '2') { Write-Host 'Clear your clipboard when finished (clipboard is not modified automatically).' }
    }
} catch {
    Write-Host 'PROBE_SETUP_ERROR'
} finally {
    if ($bstr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
    if ($null -ne $secret) { $secret.Dispose() }
    if ($null -ne $client) { $client.Dispose() }
    elseif ($null -ne $handler) { $handler.Dispose() }
    $key = $null
}
