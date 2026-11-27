#Requires -RunAsAdministrator
#Requires -Modules Hyper-V

<#
Creates the ai-sandbox VM: Generation 2, Secure Boot, 8 vCPU, 16GB fixed
RAM, no automatic checkpoints, no time-sync integration service, external
vSwitch with no VLAN tag, fixed static MAC (see $Mac below) so the UniFi
DHCP reservation survives delete/recreate cycles.

The VM gets the RHEL 10.2 ISO as its boot DVD, plus a second small virtual
disk labeled OEMDRV containing lime.taco.moe.ks. Anaconda
auto-detects any attached volume labeled OEMDRV with /ks.cfg at its root
and uses it - no kernel boot args, no network, no manual console step.

Errors if the VM already exists - run Delete-AiSandboxVM.ps1 first to tear
down before recreating.

Edit the variables below, then run: .\Create-AiSandboxVM.ps1
Expects lime.taco.moe.ks sitting next to this script (same dir) -
copied there by `make sandbox-create`.
#>

$ErrorActionPreference = "Stop"

$IsoPath      = 'V:\ISOs\rhel-10.2-x86_64-dvd.iso'
$VhdRoot      = 'V:\Hyper-V'
$SwitchName   = 'Lab'
$DiskSizeGB   = 100
$KickstartDir = $PSScriptRoot

$Name = "lime.taco.moe"

# Fixed MAC (Hyper-V's own OUI), so the UniFi DHCP reservation survives
# delete/recreate cycles instead of needing to be redone every time.
$Mac = "00155D7AC32E"

if (Get-VM -Name $Name -ErrorAction SilentlyContinue) {
    throw "VM already exists: $Name - run Delete-AiSandboxVM.ps1 first"
}

function New-OemdrvDisk {
    param(
        [Parameter(Mandatory)][string]$KickstartPath,
        [Parameter(Mandatory)][string]$VhdPath
    )

    if (-not (Test-Path $KickstartPath)) {
        throw "Kickstart file not found: $KickstartPath"
    }

    New-VHD -Path $VhdPath -SizeBytes 128MB -Dynamic | Out-Null
    $disk = Mount-VHD -Path $VhdPath -Passthru | Get-Disk
    Initialize-Disk -Number $disk.Number -PartitionStyle MBR
    $partition = New-Partition -DiskNumber $disk.Number -UseMaximumSize -AssignDriveLetter
    Format-Volume -DriveLetter $partition.DriveLetter -FileSystem FAT -NewFileSystemLabel "OEMDRV" -Confirm:$false | Out-Null
    Copy-Item -Path $KickstartPath -Destination "$($partition.DriveLetter):\ks.cfg"
    Dismount-VHD -Path $VhdPath
}

if (-not (Test-Path $VhdRoot)) {
    New-Item -Path $VhdRoot -ItemType Directory | Out-Null
}

Write-Host "[$Name] creating VM" -ForegroundColor Cyan

$osVhd     = Join-Path $VhdRoot "$Name.vhdx"
$oemdrvVhd = Join-Path $VhdRoot "$Name-oemdrv.vhdx"
$ksFile    = Join-Path $KickstartDir "$Name.ks"

New-VHD -Path $osVhd -SizeBytes ($DiskSizeGB * 1GB) -Dynamic | Out-Null
New-OemdrvDisk -KickstartPath $ksFile -VhdPath $oemdrvVhd

New-VM -Name $Name -Generation 2 -MemoryStartupBytes 16GB -VHDPath $osVhd -SwitchName $SwitchName | Out-Null

Set-VMProcessor -VMName $Name -Count 8
Set-VMMemory -VMName $Name -DynamicMemoryEnabled $false -StartupBytes 16GB
Set-VM -VMName $Name -AutomaticCheckpointsEnabled $false
Disable-VMIntegrationService -VMName $Name -Name "Time Synchronization"
Set-VMFirmware -VMName $Name -SecureBootTemplate MicrosoftUEFICertificateAuthority

Add-VMDvdDrive -VMName $Name -Path $IsoPath
Add-VMHardDiskDrive -VMName $Name -Path $oemdrvVhd

# No explicit boot order needed: Hyper-V's default order is OS disk, then
# DVD, then OEMDRV disk (attach order). The OS disk is empty on first boot,
# so firmware falls through to the DVD to run the installer; once kickstart
# writes a bootloader to the OS disk, every later boot finds it bootable and
# skips the DVD. Pinning the DVD first here would break that - every reboot
# would hit the installer again instead of the OS.

Set-VMNetworkAdapter -VMName $Name -StaticMacAddress $Mac

Start-VM -Name $Name

Write-Host "[$Name] created and started. Static MAC: $Mac" -ForegroundColor Green
Write-Host "`nDone. Add the UniFi DHCP reservation for $Mac once it shows up in the client list." -ForegroundColor Cyan
