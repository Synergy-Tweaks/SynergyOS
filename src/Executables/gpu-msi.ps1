# Turn on message-signaled interrupts for graphics cards that support them but are not using them.
# The PCI capability is checked first: forcing MSI on a device without it can stop it from working.
# Most current drivers already enable MSI, so this normally changes nothing. -WhatIf only reports.
[CmdletBinding(SupportsShouldProcess)]
param()

$interruptSupport = '{3AB22E31-8264-4B4E-9AF5-A8D2D8E33E62} 14' # DEVPKEY_PciDevice_InterruptSupport
$msiOrMsix = 2 -bor 4

Get-PnpDevice -Class Display -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.InstanceId -like 'PCI\VEN_*' } |
    ForEach-Object {
        $support = (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName $interruptSupport -ErrorAction SilentlyContinue).Data
        if (-not ($support -band $msiOrMsix)) {
            Write-Output "$($_.FriendlyName): MSI not supported, skipped"
            return
        }
        $key = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($_.InstanceId)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
        if ((Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue).MSISupported -eq 1) {
            Write-Output "$($_.FriendlyName): MSI already on"
            return
        }
        if ($PSCmdlet.ShouldProcess($_.FriendlyName, 'Enable MSI')) {
            if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
            Set-ItemProperty -LiteralPath $key -Name 'MSISupported' -Value 1 -Type DWord
            Write-Output "$($_.FriendlyName): MSI enabled"
        }
    }
