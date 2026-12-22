$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$source = Split-Path -Parent $MyInvocation.MyCommand.Path
# Install outside Documents and Desktop, because Windows can block writes there
$target = Join-Path $env:USERPROFILE "Dictation"

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
}

function Find-Python {
    foreach ($cmd in "py", "python") {
        try {
            $p = & $cmd -c "import sys; print(sys.executable if sys.version_info >= (3, 9) else '')" 2>$null
            if ($LASTEXITCODE -eq 0 -and $p) { return $p }
        } catch {}
    }
    return $null
}

function Find-AutoHotkey {
    foreach ($d in "$env:ProgramFiles\AutoHotkey\v2", "$env:LOCALAPPDATA\Programs\AutoHotkey\v2") {
        if (Test-Path "$d\AutoHotkey64.exe") { return "$d\AutoHotkey64.exe" }
    }
    return $null
}

function Install-WithWinget($id, $name) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { throw "Please install $name yourself, then run Setup.bat again." }
    Write-Host "Installing $name..."
    winget install --id $id -e
    Refresh-Path
}

function Download($url, $file) {
    curl.exe -L --fail -o "$file.part" $url
    if ($LASTEXITCODE -ne 0) { throw "Download failed: $url" }
    Move-Item "$file.part" $file -Force
}

try {
    Write-Host "=== Dictation setup ==="
    Write-Host ""
    Write-Host "Which model? Your graphics card:"
    Get-CimInstance Win32_VideoController | ForEach-Object { Write-Host "   $($_.Name)" }
    Write-Host ""
    Write-Host " 1) base            85 MB    Low end: older laptops, no graphics card"
    Write-Host " 2) small           270 MB   Mid to low: built-in graphics"
    Write-Host " 3) medium          832 MB   Mid to high: graphics card with 4 GB+"
    Write-Host " 4) large-v3-turbo  886 MB   High: graphics card with 6 GB+ (recommended)"
    Write-Host ""
    do { $choice = Read-Host "Type 1-4" } until ($choice -match '^[1-4]$')
    $model = @("base", "small", "medium", "large-v3-turbo")[[int]$choice - 1]
    do { $startup = Read-Host "Start Dictation when Windows starts? (y/n)" } until ($startup -match '^[yn]$')

    New-Item -ItemType Directory -Force $target | Out-Null
    if ($source -ne $target) {
        foreach ($f in "Setup.bat", "setup.ps1", "whisper_hotkeys.ahk", "whisper_service.py", "README.md") {
            if (-not (Test-Path "$source\$f")) { throw "$f is missing. Extract the whole zip first, then run Setup.bat." }
            Copy-Item "$source\$f" "$target\$f" -Force
        }
    }
    Set-Location $target

    if (-not (Find-Python)) { Install-WithWinget "Python.Python.3.12" "Python" }
    $python = Find-Python
    if (-not $python) { throw "Python was not found. Restart your PC and run Setup.bat again." }
    if (-not (Find-AutoHotkey)) { Install-WithWinget "AutoHotkey.AutoHotkey" "AutoHotkey v2" }
    $ahk = Find-AutoHotkey
    if (-not $ahk) { throw "AutoHotkey v2 was not found. Install it from autohotkey.com, then run Setup.bat again." }

    if (-not (Test-Path "$env:SystemRoot\System32\msvcp140.dll") -or -not (Test-Path "$env:SystemRoot\System32\vcruntime140_1.dll")) {
        Install-WithWinget "Microsoft.VCRedist.2015+.x64" "Microsoft Visual C++ Runtime"
    }

    Write-Host "Installing Python packages..."
    # Keep the packages in this folder, separate from any other Python tools on the PC
    if (-not (Test-Path ".venv\Scripts\python.exe")) {
        & $python -m venv .venv
        if ($LASTEXITCODE -ne 0) { throw "Could not create the Python environment in $target." }
    }
    $python = Join-Path (Get-Location).Path ".venv\Scripts\python.exe"
    & $python -m pip install sounddevice numpy "transcribe-cpp==0.6.0" "transcribe-cpp-native==0.6.0"
    if ($LASTEXITCODE -ne 0) { throw "Installing the Python packages failed." }

    New-Item -ItemType Directory -Force models | Out-Null
    $file = "whisper-$model-Q8_0.gguf"
    if (-not (Test-Path "models\$file")) {
        Write-Host "Downloading the $model model..."
        Download "https://huggingface.co/handy-computer/whisper-$model-gguf/resolve/main/$file" "models\$file"
    }

    Set-Content config.json "{`"model`": `"$model`"}" -Encoding ASCII
    Set-Content python_path.txt $python -Encoding UTF8
    # Shortcuts: Start menu always, Windows startup if chosen
    $startupLnk = Join-Path ([Environment]::GetFolderPath("Startup")) "Dictation.lnk"
    $links = @(Join-Path ([Environment]::GetFolderPath("Programs")) "Dictation.lnk")
    if ($startup -eq "y") { $links += $startupLnk }
    elseif (Test-Path $startupLnk) { Remove-Item $startupLnk }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($path in $links) {
        $lnk = $shell.CreateShortcut($path)
        $lnk.TargetPath = $ahk
        $lnk.Arguments = "`"$target\whisper_hotkeys.ahk`""
        $lnk.WorkingDirectory = $target
        $lnk.Save()
    }
    Start-Process $ahk -ArgumentList "`"$target\whisper_hotkeys.ahk`""

    Write-Host ""
    Write-Host "Installed in $target"
    Write-Host "All done! Ctrl+Alt+Shift+D starts it, Ctrl+Shift+W listens, Ctrl+Shift+X pastes."
}
catch {
    Write-Host ""
    Write-Host "Setup stopped: $($_.Exception.Message)" -ForegroundColor Red
}
Read-Host "Press Enter to close"
