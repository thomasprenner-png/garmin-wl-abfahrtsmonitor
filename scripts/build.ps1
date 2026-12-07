# Builds the Garmin Connect IQ Watch App for a target device (e.g. fr965, vivoactive5)
# and optionally launches it in the simulator.
param(
    [switch]$Run,
    [switch]$Release,
    [string]$Device = "fr965",
    [string]$OutName = "",
    [string]$DeveloperKey = ""
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot

# Resolve Garmin developer key: -DeveloperKey -> $env:GARMIN_DEV_KEY -> .\developer_key.der
if ([string]::IsNullOrWhiteSpace($DeveloperKey)) {
    if (-not [string]::IsNullOrWhiteSpace($env:GARMIN_DEV_KEY)) {
        $DeveloperKey = $env:GARMIN_DEV_KEY
    } else {
        $DeveloperKey = Join-Path $projectRoot "developer_key.der"
    }
}
if (-not (Test-Path $DeveloperKey)) {
    throw "Garmin Developer Key nicht gefunden ($DeveloperKey). Bitte per -DeveloperKey <Pfad> oder Umgebungsvariable GARMIN_DEV_KEY angeben (oder developer_key.der im Projektordner ablegen)."
}

# Ensure Java is on PATH
if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
    $jreBin = Get-ChildItem "C:\Program Files\Eclipse Adoptium", "C:\Program Files\Java" -Recurse -Depth 3 -Filter "java.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($jreBin) {
        $env:PATH = "$($jreBin.DirectoryName);$env:PATH"
    } else {
        throw "Java (java.exe) wurde nicht gefunden. Bitte JRE/JDK installieren."
    }
}

# Locate active Connect IQ SDK
$cfgPath = "$env:APPDATA\Garmin\ConnectIQ\current-sdk.cfg"
if (Test-Path $cfgPath) {
    $sdkPath = (Get-Content $cfgPath -Raw).Trim()
} else {
    $sdkPath = (Get-ChildItem "$env:APPDATA\Garmin\ConnectIQ\Sdks" -Directory | Sort-Object Name -Descending | Select-Object -First 1).FullName
}

$monkeyc = Join-Path $sdkPath "bin\monkeyc.bat"
$monkeydo = Join-Path $sdkPath "bin\monkeydo.bat"
$simulator = Join-Path $sdkPath "bin\simulator.exe"

if (-not (Test-Path $monkeyc)) {
    throw "Connect IQ SDK nicht gefunden unter: $sdkPath"
}

$outDir = Join-Path $projectRoot "bin"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
if ([string]::IsNullOrWhiteSpace($OutName)) {
    $OutName = "Abfahrtsmonitor_$Device.prg"
}
$prgPath = Join-Path $outDir $OutName
$junglePath = Join-Path $projectRoot "monkey.jungle"

$argsList = @("-d", $Device, "-f", $junglePath, "-o", $prgPath, "-y", $DeveloperKey, "-w", "-l", "2")
if ($Release) {
    $argsList += "-r"
}

Write-Host "Building Abfahrtsmonitor for $Device -> $OutName ..."
& $monkeyc @argsList
if ($LASTEXITCODE -ne 0) {
    throw "Build fehlgeschlagen (Exit Code $LASTEXITCODE)"
}

Write-Host "Build erfolgreich: $prgPath"

if ($Run) {
    if (-not (Get-Process -Name "simulator" -ErrorAction SilentlyContinue)) {
        Write-Host "Starte Connect IQ Simulator..."
        Start-Process -FilePath $simulator
        Start-Sleep -Seconds 3
    }
    Write-Host "Starte App im Simulator ($Device)..."
    & $monkeydo $prgPath $Device
}
