# Builds, tests and flashes Rust programs for the ESP32 with the tools in a Podman container.
#   esp32.ps1 test      run the tests of the libraries on this computer, no board needed
#   esp32.ps1 build     compile the firmware
#   esp32.ps1 flash     compile the firmware and write it to the board
#   esp32.ps1 monitor   show the board's output and send it the keys you press (Ctrl+C stops)
#   esp32.ps1 shell     open a shell in the container
# Podman cannot see Windows COM ports, so "flash" passes the serial data through this script.
# After changing the Containerfile or bin/, run: podman rmi esp32-rust-dev
param(
    [Parameter(Mandatory)][ValidateSet('test', 'build', 'flash', 'monitor', 'shell')][string]$Command,
    [string]$Project = '.',
    [string]$Port = 'COM3'
)
$ErrorActionPreference = 'Stop'
$Project = (Resolve-Path $Project).Path
$name = Split-Path $Project -Leaf
# The container sees only the project folder. Downloads and builds live in the volume.
$run = @('run', '--rm', '-v', "${Project}:/project", '-v', 'esp32-rust-cache:/cache')
$firmware = @('-w', '/project/firmware', '-e', "CARGO_TARGET_DIR=/cache/target/$name/firmware", '-e', 'CARGO_WORKSPACE_DIR=/project/firmware')

function Open-Board {
    $p = [System.IO.Ports.SerialPort]::new($Port, 115200)
    $p.ReadBufferSize = 65536
    $p.Open()
    $p
}

# On ESP32 boards RTS holds the chip in reset and DTR pulls GPIO 0 low, which selects upload mode.
function Restart-Board($p, [bool]$UploadMode) {
    $p.DtrEnable = $false
    $p.RtsEnable = $true
    Start-Sleep -Milliseconds 100
    $p.DtrEnable = $UploadMode
    $p.RtsEnable = $false
    Start-Sleep -Milliseconds 100
    $p.DtrEnable = $false
}

if ($Command -ne 'monitor') {
    podman image exists esp32-rust-dev
    if ($LASTEXITCODE -ne 0) {
        podman build -t esp32-rust-dev $PSScriptRoot
        if ($LASTEXITCODE -ne 0) { throw 'Image build failed.' }
    }
}

if ($Command -eq 'shell') {
    podman @run -it esp32-rust-dev
}

if ($Command -eq 'test') {
    # Every folder with a library. The firmware and the web page only run on their own machines.
    foreach ($library in Get-ChildItem "$Project/*/Cargo.toml" | ForEach-Object { $_.Directory.Name } | Where-Object { $_ -notin 'firmware', 'page' }) {
        podman @run -w "/project/$library" -e "CARGO_TARGET_DIR=/cache/target/$name/effects" esp32-rust-dev cargo test
        if ($LASTEXITCODE -ne 0) { throw "Tests of $library failed." }
    }
}

if ($Command -in 'build', 'flash') {
    podman @run @firmware esp32-rust-dev cargo build --release
    if ($LASTEXITCODE -ne 0) { throw 'Compiling failed.' }
}

if ($Command -eq 'flash') {
    $start = [System.Diagnostics.ProcessStartInfo]::new('podman')
    $run + $firmware + @('-i', 'esp32-rust-dev', 'cargo', 'run', '--release') | ForEach-Object { $start.ArgumentList.Add($_) }
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true

    $board = Open-Board
    try {
        Restart-Board $board $true
        $board.DiscardInBuffer()
        $tool = [System.Diagnostics.Process]::Start($start)
        $toTool = $tool.StandardInput.BaseStream
        $fromTool = $tool.StandardOutput.BaseStream
        $up = [byte[]]::new(4096)
        $down = [byte[]]::new(4096)
        $read = $fromTool.ReadAsync($down, 0, $down.Length)
        while (-not $tool.HasExited) {
            $idle = $true
            if ($board.BytesToRead -gt 0) {
                $n = $board.Read($up, 0, $up.Length)
                try { $toTool.Write($up, 0, $n); $toTool.Flush() } catch [System.IO.IOException] { }  # esptool has ended
                $idle = $false
            }
            if ($read.IsCompleted -and $read.Result -gt 0) {
                $board.Write($down, 0, $read.Result)
                $read = $fromTool.ReadAsync($down, 0, $down.Length)
                $idle = $false
            }
            if ($idle) { Start-Sleep -Milliseconds 1 }
        }
        if ($tool.ExitCode -ne 0) { throw 'Writing to the board failed. Unplug the wire on GPIO 0, or hold BOOT while it starts.' }
        Restart-Board $board $false
        'Done. The board is running the new program.'
    } finally {
        if ($tool -and -not $tool.HasExited) { $tool.Kill() }
        $board.Dispose()
    }
}

if ($Command -eq 'monitor') {
    $board = Open-Board
    try {
        Restart-Board $board $false
        while ($true) {
            Write-Host -NoNewline $board.ReadExisting()
            if ([Console]::KeyAvailable) { $board.Write([string][Console]::ReadKey($true).KeyChar) }
            Start-Sleep -Milliseconds 20
        }
    } finally { $board.Dispose() }
}
