# MapTiler transport diagnostic, Windows PowerShell 5.1 / PowerShell 7.
# Makes three HTTPS GET requests to MapTiler after nonsecret input checks.
# Clipboard mode reads only after the user explicitly copies the current key.
# No key, URL query, response body
# or raw exception is printed or stored. This does not validate flight safety.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http

function Invoke-DemProbe {
    param([string]$Label, [string]$Path, [string]$Accept)
    $request = $null
    $response = $null
    try {
        $uri = 'https://api.maptiler.com' + $Path + '?key=' + [Uri]::EscapeDataString($key)
        $request = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, [Uri]$uri)
        $request.Headers.UserAgent.ParseAdd('BlueSkyPRO-DEM/1.0')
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
                if ($metadata.tiles -and $metadata.tiles.Count -gt 0) {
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
        Write-Host 'MapTiler transport probe - no flight authorization'
        Invoke-DemProbe 'SATELLITE_METADATA' '/tiles/satellite-v2/tiles.json' 'application/json'
        Invoke-DemProbe 'DEM_METADATA' '/tiles/terrain-rgb-v2/tiles.json' 'application/json'
        Invoke-DemProbe 'DEM_TILE_14_8550_5792' '/tiles/terrain-rgb-v2/14/8550/5792.webp' 'image/webp'
        Write-Host 'Share only KEY_LENGTH and the three result lines, never the API key.'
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
