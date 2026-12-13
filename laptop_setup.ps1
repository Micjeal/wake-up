#Requires -RunAsAdministrator
# ============================================================
# WakeUp laptop setup helper - HP + Windows 11
#
# Run as Administrator:
#   powershell -ExecutionPolicy Bypass -File laptop_setup.ps1
#
# Does automatically:
#   [x] Disables Fast Startup (required for WoL from shutdown)
#   [x] Enables wake-on-magic-packet on every physical NIC
#   [x] Prints WiFi MAC + IP ready to paste into the WakeUp app
#
# Cannot do (manual, ~2 min):
#   [ ] BIOS setup - tap F10 at boot, enable Wake on LAN / WoWLAN
# ============================================================

$ErrorActionPreference = 'Continue'
Write-Host ""
Write-Host "=== WakeUp laptop setup ===" -ForegroundColor Cyan
Write-Host ""

# ------------------------------------------------------------
# 1) Disable Fast Startup
# ------------------------------------------------------------
Write-Host "[1/4] Disabling Fast Startup..." -ForegroundColor Yellow
$fsKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
try {
    Set-ItemProperty -Path $fsKey -Name 'HiberbootEnabled' -Value 0 -Type DWord -Force
    Write-Host "      Done - Fast Startup is OFF." -ForegroundColor Green
} catch {
    Write-Host "      FAILED: $_" -ForegroundColor Red
}

# ------------------------------------------------------------
# 2) Enable WoL on all physical network adapters
# ------------------------------------------------------------
Write-Host "[2/4] Configuring network adapters..." -ForegroundColor Yellow
$adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)
if ($adapters.Count -eq 0) {
    $adapters = @(Get-NetAdapter | Where-Object { $_.HardwareInterface -eq $true })
}

# Class key for network adapters in the registry
$classKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'

foreach ($nic in $adapters) {
    Write-Host "      $($nic.Name) - $($nic.InterfaceDescription)" -ForegroundColor Cyan

    # 2a) Try the PowerShell cmdlet first
    $pmDone = $false
    try {
        Set-NetAdapterPowerManagement -Name $nic.Name `
            -AllowComputerToTurnOffDevice Enabled `
            -WakeOnMagicPacket Enabled `
            -WakeOnPattern Enabled `
            -ErrorAction Stop
        Write-Host "        PowerManagement: wake-on-magic-packet ENABLED" -ForegroundColor Green
        $pmDone = $true
    } catch {
        try {
            Set-NetAdapterPowerManagement -Name $nic.Name `
                -AllowComputerToTurnOffDevice Enabled `
                -ErrorAction Stop
            Write-Host "        PowerManagement: partial (turn-off allowed)" -ForegroundColor Green
            $pmDone = $true
        } catch {
            Write-Host "        PowerManagement cmdlet not supported on this driver" -ForegroundColor DarkYellow
        }
    }

    # 2b) Registry fallback / reinforcement:
    # PnPCapabilities bitmask: 0x18 (24) = allow computer to turn off device
    # + only allow magic packet to wake. Applied to the matching class subkey.
    try {
        $nicMac = ($nic.MacAddress -replace '-', '').ToUpper()
        $matched = $false
        Get-ChildItem $classKey -ErrorAction SilentlyContinue | ForEach-Object {
            $sub = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
            if ($sub -and $sub.DriverDesc -eq $nic.InterfaceDescription) {
                # Match by driver description - most reliable link
                $cur = $null
                if ($sub.PSObject.Properties['PnPCapabilities']) { $cur = $sub.PnPCapabilities }
                if ($cur -ne 24) {
                    Set-ItemProperty -Path $_.PSPath -Name 'PnPCapabilities' -Value 24 -Type DWord -Force
                    Write-Host "        Registry PnPCapabilities = 24 (WoL armed)" -ForegroundColor Green
                } else {
                    Write-Host "        Registry PnPCapabilities already = 24" -ForegroundColor Green
                }
                $matched = $true
            }
        }
        if (-not $matched) {
            Write-Host "        Registry: no class subkey matched this adapter" -ForegroundColor DarkYellow
        }
    } catch {
        Write-Host "        Registry WoL step failed: $_" -ForegroundColor DarkYellow
    }

    # 2c) Advanced properties: enable anything WoL-related
    try {
        $props = Get-NetAdapterAdvancedProperty -Name $nic.Name -ErrorAction Stop
        $wolProps = @($props | Where-Object {
            ($_.DisplayName -match 'wake|wol|pme|magic|wireless lan') -or
            ($_.RegistryKeyword -match 'Wake|WOL|PME|WoWLAN')
        })
        foreach ($p in $wolProps) {
            $ok = $false
            try {
                Set-NetAdapterAdvancedProperty -Name $nic.Name `
                    -RegistryKeyword $p.RegistryKeyword -RegistryValue 1 -ErrorAction Stop | Out-Null
                $ok = $true
            } catch {
                try {
                    Set-NetAdapterAdvancedProperty -Name $nic.Name `
                        -RegistryKeyword $p.RegistryKeyword -DisplayValue 'Enabled' -ErrorAction Stop | Out-Null
                    $ok = $true
                } catch { }
            }
            if ($ok) {
                Write-Host "        Advanced '$($p.DisplayName)' -> Enabled" -ForegroundColor Green
            }
        }
        if ($wolProps.Count -eq 0) {
            Write-Host "        No WoL-named advanced properties on this driver" -ForegroundColor DarkYellow
        }
    } catch {
        Write-Host "        Could not read advanced properties" -ForegroundColor DarkYellow
    }
}

# ------------------------------------------------------------
# 3) Devices currently allowed to wake the PC
# ------------------------------------------------------------
Write-Host "[3/4] Devices allowed to wake this PC:" -ForegroundColor Yellow
powercfg /devicequery wake_armed | ForEach-Object { Write-Host "        $_" -ForegroundColor DarkGray }

# ------------------------------------------------------------
# 4) Print app-ready values
# ------------------------------------------------------------
Write-Host ""
Write-Host "[4/4] === ENTER THESE IN THE WAKEUP APP ===" -ForegroundColor Green
Write-Host ""

$wifi = @($adapters | Where-Object {
    $_.InterfaceDescription -match 'Wi-?Fi|Wireless|WLAN|802\.11|MediaTek|Realtek.*88|Intel.*(Wi-?Fi|Wireless)'
}) | Select-Object -First 1
if (-not $wifi) { $wifi = @($adapters | Select-Object -First 1) }

if ($wifi.Count -gt 0) {
    $nic = $wifi[0]
    $mac = ($nic.MacAddress -replace '-', ':').ToUpper()
    Write-Host "  Name:     My HP Laptop" -ForegroundColor White
    Write-Host "  Mode:     Same WiFi (LAN)" -ForegroundColor White
    Write-Host "  MAC:      $mac    [WiFi adapter]" -ForegroundColor White

    $ip = Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
          Where-Object { $_.IPAddress -notlike '169.254.*' -and $_.IPAddress -ne '127.0.0.1' } |
          Select-Object -First 1
    if ($ip) {
        Write-Host "  IP:       $($ip.IPAddress)    [reserve this in router DHCP]" -ForegroundColor White
    } else {
        Write-Host "  IP:       (adapter has no IPv4 - run ipconfig /all)" -ForegroundColor DarkYellow
    }
    Write-Host "  Port:     9" -ForegroundColor White
} else {
    Write-Host "  No physical adapter found - run 'ipconfig /all' manually." -ForegroundColor Red
}

Write-Host ""
Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host " STILL MANUAL (cannot be scripted):" -ForegroundColor Yellow
Write-Host "  1. REBOOT the laptop."
Write-Host "  2. Tap F10 at HP logo -> BIOS -> Advanced -> Power-On Options"
Write-Host "     -> enable 'Wake on LAN' AND 'Wake on Wireless LAN' (WoWLAN)"
Write-Host "  3. F10 -> save and exit."
Write-Host "  4. Router admin page -> DHCP Address Reservation ->"
Write-Host "     reserve the WiFi MAC above to its IP."
Write-Host "  5. WakeUp app -> Laptops -> + -> enter the values above."
Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host ""
