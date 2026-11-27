#Requires -RunAsAdministrator
#Requires -Modules Hyper-V

<#
Tears down the ai-sandbox VM: stops it if running, removes the VM, then
deletes its OS and OEMDRV VHDs. A VM that doesn't exist is skipped with a
warning, not an error - safe to run even if creation only got partway
through.

Edit the variable below, then run: .\Delete-AiSandboxVM.ps1
#>

$ErrorActionPreference = "Stop"

$VhdRoot = 'V:\Hyper-V'

$Name = "lime.taco.moe"

$vm = Get-VM -Name $Name -ErrorAction SilentlyContinue
if (-not $vm) {
    Write-Host "[$Name] does not exist, skipping" -ForegroundColor Yellow
} else {
    if ($vm.State -ne 'Off') {
        Write-Host "[$Name] stopping" -ForegroundColor Cyan
        Stop-VM -Name $Name -TurnOff -Force
    }

    Write-Host "[$Name] removing VM" -ForegroundColor Cyan
    Remove-VM -Name $Name -Force

    foreach ($suffix in @("", "-oemdrv")) {
        $vhd = Join-Path $VhdRoot "$Name$suffix.vhdx"
        if (Test-Path $vhd) {
            Remove-Item -Path $vhd -Force
        }
    }

    Write-Host "[$Name] deleted" -ForegroundColor Green
}

Write-Host "`nDone." -ForegroundColor Cyan
