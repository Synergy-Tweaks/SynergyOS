# Disabling printing has to reach every PrintWorkflowUserSvc instance, not just
# the template: Windows keeps one PrintWorkflowUserSvc_<suffix> key per user and
# each instance stores its own Start value.
param(
	[Parameter(Mandatory)]
	[ValidateSet('Disable', 'Enable')]
	[string]$Mode
)

$ErrorActionPreference = 'Stop'
$services = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$state = 'HKLM:\SOFTWARE\SynergyOS\PrintState'
$fixed = 'Spooler', 'PrintNotify', 'Fax', 'PrintWorkflowUserSvc'
# What a stock Windows 11 uses when the original value was never saved.
$defaultStart = @{ Spooler = 2; PrintNotify = 3; Fax = 3; PrintWorkflowUserSvc = 3 }

function Get-PrintService {
	$names = @($fixed) + @(Get-ChildItem -ErrorAction SilentlyContinue $services |
		Where-Object { $_.PSChildName -like 'PrintWorkflowUserSvc_*' } |
		ForEach-Object { $_.PSChildName })
	$names | Sort-Object -Unique | ForEach-Object {
		$key = Join-Path $services $_
		if (Test-Path -LiteralPath $key) { [pscustomobject]@{ Name = $_; Key = $key } }
	}
}

if ($Mode -eq 'Disable' -and -not (Test-Path -LiteralPath $state)) {
	New-Item -Path $state -Force | Out-Null
}

$changed = 0
foreach ($service in Get-PrintService) {
	$saved = (Get-ItemProperty -LiteralPath $state -Name $service.Name -ErrorAction SilentlyContinue).$($service.Name)
	if ($Mode -eq 'Disable') {
		if ($null -eq $saved) {
			$current = [int](Get-ItemProperty -LiteralPath $service.Key -Name Start).Start
			New-ItemProperty -LiteralPath $state -Name $service.Name -Value $current -PropertyType DWord -Force | Out-Null
		}
		$target = 4
	} else {
		$target = if ($null -ne $saved) { [int]$saved } elseif ($defaultStart.ContainsKey($service.Name)) { $defaultStart[$service.Name] } else { 3 }
		Remove-ItemProperty -LiteralPath $state -Name $service.Name -ErrorAction SilentlyContinue
	}
	Set-ItemProperty -LiteralPath $service.Key -Name Start -Value $target -Type DWord
	# The registry write alone leaves the SCM on its cached start type (error 1058),
	# so tell the SCM as well; the template key is not always a real SCM service.
	$startMode = switch ($target) { 2 { 'auto' } 3 { 'demand' } 4 { 'disabled' } }
	& sc.exe config $service.Name start= $startMode 2>$null | Out-Null
	$changed++
}

if ($Mode -eq 'Enable') {
	Start-Service -Name Spooler -ErrorAction SilentlyContinue
}

Write-Host "[INFO] $Mode applied to $changed service(s)." -ForegroundColor Cyan
