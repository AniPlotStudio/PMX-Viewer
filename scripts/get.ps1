# PMX Viewer for Windows: one-line install, no admin rights needed.
#   irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1 | iex
# Uninstall:
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/AniPlotStudio/PMX-Viewer/main/scripts/get.ps1))) -Uninstall
param(
    [switch]$Uninstall,
    # Install from a local folder or zip instead of the latest GitHub release (used by tests)
    [string]$From = "",
    # Restart Explorer so the new thumbnails show up right away
    [switch]$RestartExplorer,
    # Register for all users (needs admin). Only for build machines: elevated processes ignore per-user COM classes
    [switch]$Machine
)
$ErrorActionPreference = 'Stop'
$Repo = 'AniPlotStudio/PMX-Viewer'
$Clsid = '{6D1F3A52-8B7E-4C1D-9A0F-2E5B7C3D4F61}'
$ThumbIid = '{e357fccd-a995-4576-b01f-234630154e96}'
$PreviewClsid = '{6D1F3A52-8B7E-4C1D-9A0F-2E5B7C3D4F62}'
$PreviewIid = '{8895b1c6-b41f-4c1c-a562-0d564250836f}'
$ProgId = 'PMXViewer.Model'
$Shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'PMX Viewer.lnk'
$Dest = Join-Path $env:LOCALAPPDATA 'Programs\PMX Viewer'
$Classes = if ($Machine) { 'HKLM:\Software\Classes' } else { 'HKCU:\Software\Classes' }

function Remove-Registration {
    foreach ($k in "$Classes\CLSID\$Clsid", "$Classes\CLSID\$PreviewClsid", "$Classes\$ProgId",
                   "$Classes\.pmx\ShellEx\$ThumbIid", "$Classes\SystemFileAssociations\.pmx\ShellEx\$ThumbIid",
                   "$Classes\.pmx\ShellEx\$PreviewIid", "$Classes\SystemFileAssociations\.pmx\ShellEx\$PreviewIid") {
        if (Test-Path $k) { Remove-Item $k -Recurse -Force }
    }
    if (Test-Path "$Classes\.pmx\OpenWithProgids") { Remove-ItemProperty "$Classes\.pmx\OpenWithProgids" -Name $ProgId -ErrorAction SilentlyContinue }
    if ((Get-ItemProperty "$Classes\.pmx" -ErrorAction SilentlyContinue).'(default)' -eq $ProgId) { Set-ItemProperty "$Classes\.pmx" '(default)' '' }
    foreach ($k in "$Classes\.pmx\ShellEx", "$Classes\.pmx\OpenWithProgids", "$Classes\SystemFileAssociations\.pmx\ShellEx", "$Classes\SystemFileAssociations\.pmx") {
        if ((Test-Path $k) -and -not (Get-ChildItem $k) -and -not ((Get-Item $k).Property | Where-Object { $_ -ne '(default)' })) { Remove-Item $k -Force }
    }
    $ap = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved'
    if (Test-Path $ap) { Remove-ItemProperty $ap -Name $Clsid, $PreviewClsid -ErrorAction SilentlyContinue }
    $ph = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PreviewHandlers'
    if (Test-Path $ph) { Remove-ItemProperty $ph -Name $PreviewClsid -ErrorAction SilentlyContinue }
    if (Test-Path $Shortcut) { Remove-Item $Shortcut -Force }
}

function Send-AssocChanged {
    Add-Type -Namespace PmxViewer -Name Shell -MemberDefinition '[DllImport("shell32.dll")] public static extern void SHChangeNotify(int e, uint f, System.IntPtr a, System.IntPtr b);' -ErrorAction SilentlyContinue
    [PmxViewer.Shell]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
}

# COM surrogates (dllhost) that rendered thumbnails keep the DLL loaded; stop only those
function Stop-DllUsers {
    Get-Process dllhost -ErrorAction SilentlyContinue | Where-Object {
        try { $_.Modules.FileName -match 'pmx_shell\.dll' } catch { $false }
    } | Stop-Process -Force -ErrorAction SilentlyContinue
}

function Restart-Explorer {
    Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 800
    if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
}

if ($Uninstall) {
    Remove-Registration
    Send-AssocChanged
    if ($RestartExplorer) { Restart-Explorer }
    Stop-DllUsers
    Start-Sleep -Milliseconds 500
    if (Test-Path $Dest) {
        # Explorer may still hold the DLL: move it aside, Windows deletes the leftovers on the next install
        try { Remove-Item $Dest -Recurse -Force } catch {
            $old = "$Dest.old-$(Get-Random)"; Rename-Item $Dest $old -ErrorAction SilentlyContinue
        }
    }
    Write-Host 'PMX Viewer removed.'
    return
}

$arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } else { 'x64' }
$tmp = Join-Path ([IO.Path]::GetTempPath()) "pmxviewer-$(Get-Random)"
New-Item -ItemType Directory $tmp | Out-Null
try {
    if ($From) {
        $src = $From
    } else {
        Write-Host "Finding the latest PMX Viewer release ($arch)..."
        $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'pmx-viewer-installer' }
        $asset = $rel.assets | Where-Object { $_.name -like "PMX-Viewer-*-windows-$arch.zip" } | Select-Object -First 1
        if (-not $asset) { throw "This release has no Windows $arch build yet." }
        $zip = Join-Path $tmp $asset.name
        Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
        $sum = $rel.assets | Where-Object { $_.name -eq "$($asset.name).sha256" } | Select-Object -First 1
        if ($sum) {
            $want = ((Invoke-RestMethod $sum.browser_download_url) -split '\s+')[0].ToLower()
            $got = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
            if ($want -ne $got) { throw 'Checksum mismatch, download is damaged. Nothing was installed.' }
            Write-Host 'Checksum OK.'
        }
        $src = $zip
    }
    if ((Test-Path $src -PathType Leaf) -and $src -like '*.zip') {
        $unz = Join-Path $tmp 'unz'
        Expand-Archive $src $unz -Force
        $src = $unz
    }
    $dll = Get-ChildItem $src -Recurse -Filter 'pmx_shell.dll' | Select-Object -First 1
    if (-not $dll) { throw "pmx_shell.dll not found in $src" }

    # Fresh copy: a thumbnail process may still hold the old DLL
    Remove-Registration
    Stop-DllUsers
    Get-ChildItem (Split-Path $Dest) -Filter 'PMX Viewer.old-*' -Directory -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $Dest) {
        try { Remove-Item $Dest -Recurse -Force } catch { Rename-Item $Dest "$Dest.old-$(Get-Random)" }
    }
    New-Item -ItemType Directory $Dest -Force | Out-Null
    foreach ($f in 'pmx_shell.dll', 'PMXViewer.exe', 'LICENSE.md') {
        $s = Join-Path $dll.DirectoryName $f
        if (Test-Path $s) { Copy-Item $s $Dest -Force }
    }
    $dllPath = Join-Path $Dest 'pmx_shell.dll'

    $k = "$Classes\CLSID\$Clsid"
    New-Item $k -Force | Out-Null
    Set-ItemProperty $k '(default)' 'PMX Viewer Thumbnail Provider'
    # Run inside Explorer so the provider gets the file path and can find textures next to the model
    New-ItemProperty $k -Name DisableProcessIsolation -PropertyType DWord -Value 1 -Force | Out-Null
    New-Item "$k\InprocServer32" -Force | Out-Null
    Set-ItemProperty "$k\InprocServer32" '(default)' $dllPath
    Set-ItemProperty "$k\InprocServer32" 'ThreadingModel' 'Apartment'
    foreach ($ext in "$Classes\.pmx\ShellEx\$ThumbIid", "$Classes\SystemFileAssociations\.pmx\ShellEx\$ThumbIid") {
        New-Item $ext -Force | Out-Null
        Set-ItemProperty $ext '(default)' $Clsid
    }
    $ap = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved'
    New-Item $ap -Force | Out-Null
    Set-ItemProperty $ap $Clsid 'PMX Viewer Thumbnail Provider'

    # Preview pane: interactive 3D view, hosted by Windows' own preview host (prevhost.exe)
    $k = "$Classes\CLSID\$PreviewClsid"
    New-Item $k -Force | Out-Null
    Set-ItemProperty $k '(default)' 'PMX Viewer Preview'
    Set-ItemProperty $k 'DisplayName' 'PMX Viewer Preview'
    Set-ItemProperty $k 'AppID' '{6d2b5079-2f0b-48dd-ab7f-97cec514d30b}'
    New-Item "$k\InprocServer32" -Force | Out-Null
    Set-ItemProperty "$k\InprocServer32" '(default)' $dllPath
    Set-ItemProperty "$k\InprocServer32" 'ThreadingModel' 'Apartment'
    foreach ($ext in "$Classes\.pmx\ShellEx\$PreviewIid", "$Classes\SystemFileAssociations\.pmx\ShellEx\$PreviewIid") {
        New-Item $ext -Force | Out-Null
        Set-ItemProperty $ext '(default)' $PreviewClsid
    }
    Set-ItemProperty $ap $PreviewClsid 'PMX Viewer Preview'
    $ph = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PreviewHandlers'
    New-Item $ph -Force | Out-Null
    Set-ItemProperty $ph $PreviewClsid 'PMX Viewer Preview'

    # Viewer app: double-click a .pmx to open it, unless the user already picked another app for .pmx
    $exe = Join-Path $Dest 'PMXViewer.exe'
    if (Test-Path $exe) {
        New-Item "$Classes\$ProgId\shell\open\command" -Force | Out-Null
        Set-ItemProperty "$Classes\$ProgId" '(default)' 'MMD Model (PMX)'
        New-Item "$Classes\$ProgId\DefaultIcon" -Force | Out-Null
        Set-ItemProperty "$Classes\$ProgId\DefaultIcon" '(default)' "`"$exe`",0"
        Set-ItemProperty "$Classes\$ProgId\shell\open\command" '(default)' "`"$exe`" `"%1`""
        New-Item "$Classes\.pmx\OpenWithProgids" -Force | Out-Null
        New-ItemProperty "$Classes\.pmx\OpenWithProgids" -Name $ProgId -Value '' -PropertyType String -Force | Out-Null
        $choice = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.pmx\UserChoice'
        $current = (Get-ItemProperty "Registry::HKEY_CLASSES_ROOT\.pmx" -ErrorAction SilentlyContinue).'(default)'
        if (-not (Test-Path $choice) -and (-not $current -or $current -eq $ProgId)) {
            Set-ItemProperty "$Classes\.pmx" '(default)' $ProgId
        }
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut($Shortcut)
        $lnk.TargetPath = $exe
        $lnk.Save()
    }

    Send-AssocChanged
    if ($RestartExplorer) { Restart-Explorer }
    Write-Host "PMX Viewer installed to $Dest"
    Write-Host 'Open a folder with .pmx files in Explorer and switch to Large icons to see 3D thumbnails.'
} finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
