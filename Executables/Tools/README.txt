SynergyOS tools

backup.ps1
  Exports the Start value of every Windows service to a .reg file.
  Run elevated:
    powershell -ExecutionPolicy Bypass -File .\backup.ps1 -FilePath "$env:USERPROFILE\Desktop\Services.reg"
  Manual recovery aid. The playbook does not call this script.
