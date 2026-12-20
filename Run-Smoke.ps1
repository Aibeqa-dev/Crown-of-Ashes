[CmdletBinding()]
param(
    [string]$Godot = $env:GODOT_EXE,
    [ValidateRange(0, 65535)]
    [int]$Port = 0,
    [switch]$KeepArtifacts
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($Godot)) {
    $engine = Get-Command godot.exe, godot4.exe -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -eq $engine) {
        throw 'Pass the path to Godot 4 with -Godot or the GODOT_EXE environment variable.'
    }
    $Godot = $engine.Source
}
$godotPath = (Resolve-Path -LiteralPath $Godot).ProviderPath
if ($Port -eq 0) {
    $socket = [Net.Sockets.UdpClient]::new(0)
    try {
        $Port = $socket.Client.LocalEndPoint.Port
    }
    finally {
        $socket.Dispose()
    }
}

$tempRoot = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).ProviderPath
$runDirectory = Join-Path $tempRoot ('crown-ashes-smoke-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $runDirectory | Out-Null
$runDirectory = (Resolve-Path -LiteralPath $runDirectory).ProviderPath
$saveFile = Join-Path $runDirectory 'world.json'
$receiptFile = Join-Path $runDirectory 'receipt.json'
$stopFile = Join-Path $runDirectory 'stop'
$baseArguments = @('--headless', '--path', ('"{0}"' -f $PSScriptRoot))
$server = $null
$client = $null
$passed = $false

function Start-TestGodot {
    param([string]$Name, [string[]]$CommandLine)

    $processArguments = @{
        FilePath = $godotPath
        ArgumentList = $CommandLine
        WindowStyle = 'Hidden'
        PassThru = $true
        RedirectStandardOutput = Join-Path $runDirectory "$Name.log"
        RedirectStandardError = Join-Path $runDirectory "$Name.error.log"
    }
    Start-Process @processArguments
}

function Stop-TestGodot {
    param([System.Diagnostics.Process]$Process)

    if ($null -ne $Process -and -not $Process.HasExited) {
        Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue
    }
}

function Start-TestServer {
    param([string]$Name, [int]$Seed)

    $arguments = $baseArguments + @(
        '--', '--server', "--port=$Port", "--seed=$Seed", '--max-players=4',
        ('"--save={0}"' -f $saveFile), ('"--stop-file={0}"' -f $stopFile), '--run-seconds=260'
    )
    Start-TestGodot -Name $Name -CommandLine $arguments
}

function Wait-TestServer {
    param([System.Diagnostics.Process]$Process, [string]$Name)

    $logFile = Join-Path $runDirectory "$Name.log"
    $watch = [Diagnostics.Stopwatch]::StartNew()
    while ($watch.Elapsed.TotalSeconds -lt 12 -and -not $Process.HasExited) {
        if (Test-Path -LiteralPath $logFile) {
            if (Select-String -LiteralPath $logFile -SimpleMatch 'Crown of Ashes ready' -Quiet) {
                return
            }
        }
        Start-Sleep -Milliseconds 100
    }
    throw "Dedicated server failed to become ready ($Name)."
}

try {
    foreach ($phase in @('populate', 'restore', 'recover')) {
        if ($phase -eq 'recover') {
            if (-not (Test-Path -LiteralPath ($saveFile + '.bak') -PathType Leaf)) {
                throw 'The server did not retain a backup to recover from.'
            }
            Set-Content -LiteralPath $saveFile -Value '{"version":1}' -Encoding ascii
        }
        $serverName = "server-$phase"
        $requestedSeed = if ($phase -eq 'populate') { 1848 } else { 99173 }
        $clientPhase = if ($phase -eq 'populate') { 'populate' } else { 'restore' }
        $server = Start-TestServer -Name $serverName -Seed $requestedSeed
        Wait-TestServer -Process $server -Name $serverName

        $clientName = "client-$phase"
        $arguments = $baseArguments + @(
            '--script', 'res://tests/multiplayer_smoke.gd', '--',
            "--port=$Port", "--phase=$clientPhase", ('"--receipt={0}"' -f $receiptFile)
        )
        $client = Start-TestGodot -Name $clientName -CommandLine $arguments
        if (-not $client.WaitForExit(250000)) {
            throw "Smoke test timed out ($phase)."
        }
        $clientLog = Join-Path $runDirectory "$clientName.log"
        Get-Content -LiteralPath $clientLog | Write-Host
        if ($client.ExitCode -ne 0 -or
            -not (Select-String -LiteralPath $clientLog -SimpleMatch "SMOKE_OK $clientPhase" -Quiet)) {
            throw "Smoke test failed ($phase) with exit code $($client.ExitCode)."
        }
        $client = $null

        New-Item -ItemType File -Path $stopFile | Out-Null
        if (-not $server.WaitForExit(12000) -or $server.ExitCode -ne 0) {
            throw "Graceful save or shutdown failed ($phase)."
        }
        if (-not (Test-Path -LiteralPath $saveFile -PathType Leaf)) {
            throw "Server has no save file after shutdown ($phase)."
        }
        if ($phase -eq 'recover') {
            $recoveryLog = Join-Path $runDirectory "$serverName.error.log"
            $repairedSave = Get-Content -Raw -LiteralPath $saveFile | ConvertFrom-Json
            if (-not (Select-String -LiteralPath $recoveryLog -SimpleMatch 'Recovered world from' -Quiet) -or
                $null -eq $repairedSave.players -or $null -eq $repairedSave.settlements) {
                throw 'Recovery did not load the backup and replace the damaged primary save.'
            }
            Write-Host 'SMOKE_STEP recovered the saved world from backup and repaired the primary save'
        }
        Remove-Item -LiteralPath $stopFile
        $server = $null
    }
    $errors = Get-ChildItem -LiteralPath $runDirectory -Filter '*.error.log' -File |
        Select-String -Pattern '^\s*(?:SCRIPT ERROR|ERROR):'
    if ($errors) {
        throw 'Godot reported runtime errors during the smoke test.'
    }
    $passed = $true
    Write-Host 'Crown of Ashes multiplayer smoke test passed.'
}
finally {
    Stop-TestGodot -Process $client
    if ($null -ne $server -and -not $server.HasExited) {
        New-Item -ItemType File -Force -Path $stopFile | Out-Null
        if (-not $server.WaitForExit(5000)) {
            Stop-TestGodot -Process $server
        }
    }
    if ($passed -and -not $KeepArtifacts) {
        if ((Split-Path -Parent $runDirectory) -eq $tempRoot -and
            (Split-Path -Leaf $runDirectory) -match '^crown-ashes-smoke-[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $runDirectory -Recurse
        }
    }
    else {
        Get-ChildItem -LiteralPath $runDirectory -Filter '*.error.log' -File |
            Where-Object Length -gt 0 |
            ForEach-Object { Get-Content -LiteralPath $_.FullName | Write-Host }
        Write-Host "Smoke test artifacts: $runDirectory"
    }
}
