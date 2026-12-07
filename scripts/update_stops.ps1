# Generates 6x6 grid-partitioned JSON stop resources for Garmin Connect IQ
# from the official Wiener Linien Open Data CSVs, including per-transport-mode
# StopIDs (U-Bahn, Bim, Bus, S-Bahn) and line names for each station.

param(
    [switch]$Download
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$dataDir = Join-Path $projectRoot "data"
$jsonDir = Join-Path $projectRoot "resources\jsonData"

$files = @(
    "wienerlinien-ogd-haltestellen.csv",
    "wienerlinien-ogd-haltepunkte.csv",
    "wienerlinien-ogd-fahrwegverlaeufe.csv",
    "wienerlinien-ogd-linien.csv"
)

New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
foreach ($f in $files) {
    $p = Join-Path $dataDir $f
    if ($Download -or -not (Test-Path $p)) {
        Write-Host "Downloading $f..."
        Invoke-WebRequest -Uri "https://www.wienerlinien.at/ogd_realtime/doku/ogd/$f" -OutFile $p -UseBasicParsing
    }
}

# Remove old tile JSONs
New-Item -ItemType Directory -Force -Path $jsonDir | Out-Null
Get-ChildItem $jsonDir -Filter "stops_*.json" | Remove-Item -Force

# 1. Load lines: LineID -> { Name, Cat, Sort }
$linesMap = @{}
Import-Csv (Join-Path $dataDir "wienerlinien-ogd-linien.csv") -Delimiter ";" -Encoding UTF8 | ForEach-Object {
    $mot = $_.MeansOfTransport
    $cat = if ($mot -eq "ptMetro") { "U" }
           elseif ($mot -like "ptTram*") { "T" }
           elseif ($mot -eq "ptTrainS") { "S" }
           else { "B" }
    $sortVal = 9999
    [void][int]::TryParse($_.SortingHelp, [ref]$sortVal)
    $linesMap[$_.LineID] = @{
        Name = $_.LineText.Trim()
        Cat  = $cat
        Sort = $sortVal
    }
}

# 2. Load haltepunkte: StopID -> DIVA
$stopToDiva = @{}
Import-Csv (Join-Path $dataDir "wienerlinien-ogd-haltepunkte.csv") -Delimiter ";" -Encoding UTF8 | ForEach-Object {
    if ($_.StopID -and $_.DIVA) {
        $stopToDiva[$_.StopID.Trim()] = $_.DIVA.Trim()
    }
}

# 3. Link fahrwegverlaeufe: DIVA -> Cat -> { StopIds (HashSet), Lines (Hashtable Name->Sort) }
$divaModes = @{}
Import-Csv (Join-Path $dataDir "wienerlinien-ogd-fahrwegverlaeufe.csv") -Delimiter ";" -Encoding UTF8 | ForEach-Object {
    $sid = $_.StopID.Trim()
    $lid = $_.LineID.Trim()
    if ($stopToDiva.ContainsKey($sid) -and $linesMap.ContainsKey($lid)) {
        $diva = $stopToDiva[$sid]
        $lineInfo = $linesMap[$lid]
        $cat = $lineInfo.Cat

        if (-not $divaModes.ContainsKey($diva)) { $divaModes[$diva] = @{} }
        if (-not $divaModes[$diva].ContainsKey($cat)) {
            $divaModes[$diva][$cat] = @{
                StopIds = New-Object System.Collections.Generic.HashSet[int]
                Lines   = @{}
            }
        }
        $sidInt = 0
        if ([int]::TryParse($sid, [ref]$sidInt)) {
            [void]$divaModes[$diva][$cat].StopIds.Add($sidInt)
        }
        $divaModes[$diva][$cat].Lines[$lineInfo.Name] = $lineInfo.Sort
    }
}

# 4. Partition stations into 6x6 grid (36 tiles)
$latMin = 48.11
$latMax = 48.32
$lonMin = 16.18
$lonMax = 16.57
$gridSize = 6

$buckets = @{}
for ($r = 0; $r -lt $gridSize; $r++) {
    for ($c = 0; $c -lt $gridSize; $c++) {
        $buckets["${r}_${c}"] = New-Object System.Collections.Generic.List[object]
    }
}

$catOrder = @("U", "T", "B", "S")
$rows = Import-Csv (Join-Path $dataDir "wienerlinien-ogd-haltestellen.csv") -Delimiter ";" -Encoding UTF8
$seenDivas = @{}
$count = 0

foreach ($row in $rows) {
    if (-not $row.DIVA -or -not $row.Latitude -or -not $row.Longitude -or -not $row.PlatformText) {
        continue
    }

    $divaStr = $row.DIVA.Trim()
    $diva = 0
    if (-not [int]::TryParse($divaStr, [ref]$diva)) { continue }
    if ($seenDivas.ContainsKey($diva)) { continue }

    $lat = 0.0
    $lon = 0.0
    if (-not [double]::TryParse($row.Latitude.Trim(), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$lat)) { continue }
    if (-not [double]::TryParse($row.Longitude.Trim(), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$lon)) { continue }

    $name = $row.PlatformText.Trim()
    if ($name.Length -eq 0) { continue }

    $seenDivas[$diva] = $true

    # Build compact modesSpec: "U:U1,U2,U4:4109,4120|T:1,2:1756,2610"
    $modeParts = New-Object System.Collections.Generic.List[string]
    if ($divaModes.ContainsKey($divaStr)) {
        foreach ($cat in $catOrder) {
            if ($divaModes[$divaStr].ContainsKey($cat)) {
                $entry = $divaModes[$divaStr][$cat]
                $stopIdsSorted = ($entry.StopIds | Sort-Object) -join ","
                if ($stopIdsSorted.Length -eq 0) { continue }
                $lineNamesSorted = ($entry.Lines.GetEnumerator() | Sort-Object Value, Key | ForEach-Object { $_.Key } | Select-Object -First 6) -join ","
                $modeParts.Add("${cat}:${lineNamesSorted}:${stopIdsSorted}")
            }
        }
    }
    $modesSpec = $modeParts -join "|"

    $r = [int][Math]::Floor((($lat - $latMin) / ($latMax - $latMin)) * $gridSize)
    $c = [int][Math]::Floor((($lon - $lonMin) / ($lonMax - $lonMin)) * $gridSize)
    if ($r -lt 0) { $r = 0 } elseif ($r -ge $gridSize) { $r = $gridSize - 1 }
    if ($c -lt 0) { $c = 0 } elseif ($c -ge $gridSize) { $c = $gridSize - 1 }

    $latE5 = [int][Math]::Round($lat * 100000.0)
    $lonE5 = [int][Math]::Round($lon * 100000.0)

    $list = $buckets["${r}_${c}"]
    $list.Add($diva)
    $list.Add($latE5)
    $list.Add($lonE5)
    $list.Add($name)
    $list.Add($modesSpec)
    $count++
}

$xmlLines = New-Object System.Collections.Generic.List[string]
$xmlLines.Add("<resources>")
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$maxBytes = 0

for ($r = 0; $r -lt $gridSize; $r++) {
    for ($c = 0; $c -lt $gridSize; $c++) {
        $key = "${r}_${c}"
        $fileName = "stops_${key}.json"
        $filePath = Join-Path $jsonDir $fileName
        $arr = $buckets[$key].ToArray()
        if ($arr.Length -eq 0) {
            $json = "[]"
        } else {
            $json = ConvertTo-Json -InputObject $arr -Compress
        }
        [System.IO.File]::WriteAllText($filePath, $json, $utf8NoBom)
        $xmlLines.Add("    <jsonData id=`"stops_${key}`" filename=`"${fileName}`" />")
        if ($json.Length -gt $maxBytes) { $maxBytes = $json.Length }
    }
}

$xmlLines.Add("</resources>")
$xmlPath = Join-Path $jsonDir "jsonData.xml"
[System.IO.File]::WriteAllText($xmlPath, ($xmlLines -join "`r`n"), $utf8NoBom)

Write-Host "Generated $count stops across 36 tiles (max tile size: $maxBytes bytes)."
