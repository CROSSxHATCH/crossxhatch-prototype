# Windows x64 bootstrap / launcher. Uses Windows PowerShell and curl.exe.
$ErrorActionPreference = 'Stop'
$setupOnly = $false
$engineArgs = @()
if ($args.Count -gt 0) {
    if ($args.Count -eq 1 -and $args[0] -ieq '-SetupOnly') {
        $setupOnly = $true
    } elseif ($args[0] -ceq '--') {
        $engineArgs = @($args | Select-Object -Skip 1)
    } else {
        [Console]::Error.WriteLine('Usage: bootstrap.ps1 [-SetupOnly | -- <engine arguments>]')
        exit 2
    }
}

$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$game = Join-Path $root 'game'
$version = (Get-Content (Join-Path $root 'engine-version.txt') -Raw).Trim()
if ($version -notmatch '^v\d+\.\d+\.\d+(-rc\.\d+)?$') { throw 'Invalid engine-version.txt' }
$arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
if ($arch -ne 'X64') { throw "The published Windows release needs x64 Windows (found $arch)." }
$target = 'windows'
$filename = "Ikemen_GO-$version-$target.zip"
$url = "https://github.com/ikemen-engine/Ikemen-GO/releases/download/$version/$filename"
$cache = Join-Path $root ".cache\$filename"
$base = Join-Path $root ".engine\$version\$target"
$runtime = Join-Path $root ".runtime\$version\$target"
$manifest = Join-Path $runtime '.game-overlay-manifest'
if (!(Test-Path -LiteralPath $game -PathType Container)) { throw 'Missing game/ directory.' }

@((Split-Path $cache), (Split-Path $base), (Split-Path $runtime)) | ForEach-Object {
    New-Item -ItemType Directory -Force -Path $_ | Out-Null
}
if (!(Test-Path -LiteralPath $cache -PathType Leaf)) {
    Write-Host "Downloading IKEMEN-GO $version ($target)..."
    $partial = "$cache.part"
    try {
        & curl.exe --fail --location --show-error --progress-bar --connect-timeout 15 --max-time 120 `
            --speed-limit 1024 --speed-time 30 --retry 3 --retry-max-time 360 --output $partial $url
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to download $filename from $url (curl exit code $LASTEXITCODE)."
        }
        Move-Item -LiteralPath $partial -Destination $cache -Force
    } finally {
        if (Test-Path -LiteralPath $partial -PathType Leaf) {
            Remove-Item -LiteralPath $partial -Force
        }
    }
}
# Optional checksums: lines are "<sha256>  <archive_filename>".
$checksumFile = Join-Path $root 'engine-checksums.txt'
if (Test-Path -LiteralPath $checksumFile) {
    foreach ($line in (Get-Content -LiteralPath $checksumFile)) {
        $parts = $line.Trim() -split '\s+', 2
        if ($parts.Count -eq 2 -and $parts[1].Trim() -eq $filename) {
            $actual = (Get-FileHash -LiteralPath $cache -Algorithm SHA256).Hash
            if ($actual -ne $parts[0]) { throw "Checksum mismatch for $filename; remove $cache and investigate." }
        }
    }
}

if (!(Test-Path -LiteralPath $base -PathType Container)) {
    Write-Host 'Extracting complete engine runtime...'
    $temp = "$base.partial"
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
    New-Item -ItemType Directory -Path $temp | Out-Null
    Expand-Archive -LiteralPath $cache -DestinationPath $temp
    if (!(Test-Path -LiteralPath (Join-Path $temp 'data\select.def')) -or
        !(Test-Path -LiteralPath (Join-Path $temp 'external\script\main.lua'))) {
        throw 'Unexpected engine archive layout.'
    }
    Move-Item -LiteralPath $temp -Destination $base
}

if (!(Test-Path -LiteralPath (Join-Path $runtime '.base-ready') -PathType Leaf)) {
    Write-Host 'Creating local playable runtime...'
    if (Test-Path -LiteralPath $runtime) { Remove-Item -LiteralPath $runtime -Recurse -Force }
    New-Item -ItemType Directory -Path $runtime | Out-Null
    Get-ChildItem -LiteralPath $base -Force | Copy-Item -Destination $runtime -Recurse -Force
    New-Item -ItemType File -Path (Join-Path $runtime '.base-ready') | Out-Null
}

# Build current list of game-owned overlay files.
$files = @(Get-ChildItem -LiteralPath $game -Recurse -File -Force | Where-Object {
    $_.Name -ne '.gitkeep' -and $_.Name -ne '.DS_Store'
})
$current = @{}
foreach ($file in $files) {
    $relative = $file.FullName.Substring($game.Length + 1).Replace('\', '/')
    if ($relative -notmatch '^(chars|stages|data|external|font|sound|video)/') {
        throw "Unsupported game/ path: $relative"
    }
    $current[$relative] = $file
}

# Restore original engine files (or remove newly added files) when a game override is deleted.
if (Test-Path -LiteralPath $manifest) {
    foreach ($relative in (Get-Content -LiteralPath $manifest)) {
        if (!$relative -or $current.ContainsKey($relative)) { continue }
        $platformRelative = $relative.Replace('/', '\')
        $original = Join-Path $base $platformRelative
        $destination = Join-Path $runtime $platformRelative
        if (Test-Path -LiteralPath $original -PathType Leaf) {
            Copy-Item -LiteralPath $original -Destination $destination -Force
        } elseif (Test-Path -LiteralPath $destination -PathType Leaf) {
            Remove-Item -LiteralPath $destination -Force
        }
    }
}

# Copy only new/changed files so large graphics aren't recopied every launch.
foreach ($relative in $current.Keys) {
    $file = $current[$relative]
    $destination = Join-Path $runtime ($relative.Replace('/', '\'))
    $directory = Split-Path $destination
    if (!(Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Force -Path $directory | Out-Null }
    $needsCopy = !(Test-Path -LiteralPath $destination -PathType Leaf)
    if (!$needsCopy) {
        $existing = Get-Item -LiteralPath $destination
        $needsCopy = ($file.Length -ne $existing.Length) -or ($file.LastWriteTimeUtc -gt $existing.LastWriteTimeUtc)
    }
    if ($needsCopy) { Copy-Item -LiteralPath $file.FullName -Destination $destination -Force }
}
$current.Keys | Sort-Object | Set-Content -LiteralPath $manifest -Encoding UTF8
Write-Host "Game ready: $runtime"
if ($setupOnly) { exit 0 }

$motifConfig = Join-Path $root 'motif-path.txt'
if (Test-Path -LiteralPath $motifConfig -PathType Leaf) {
    $motif = [string](Get-Content -LiteralPath $motifConfig -Raw)
    $motif = $motif.Replace("`r", '').Replace("`n", '')
    if ($motif) {
        if (!$motif.StartsWith('data/') -or $motif.Contains('..') -or
            !(Test-Path -LiteralPath (Join-Path $runtime $motif) -PathType Leaf)) {
            throw "Invalid motif-path.txt: $motif"
        }
        $engineArgs = @('-r', $motif) + $engineArgs
    }
}

Push-Location $runtime
try {
    $engine = Join-Path $runtime 'Ikemen_GO.exe'
    $relay = Join-Path $runtime 'ikemen-relay.exe'
    if (Test-Path -LiteralPath $relay -PathType Leaf) {
        & $relay $engine @engineArgs
    } else {
        & $engine @engineArgs
    }
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
