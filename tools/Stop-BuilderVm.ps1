[CmdletBinding()]
param(
    [string]$VmName = 'zarya-builder',
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\work\vm'),
    [int]$SshPort = 2222,
    [int]$WaitSeconds = 45
)

$ErrorActionPreference = 'Stop'
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
$keyPath = Join-Path $WorkDir 'keys\zarya_builder_ed25519'
$knownHosts = Join-Path $WorkDir 'known_hosts_vbox'
$vbm = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$ssh = 'C:\Windows\System32\OpenSSH\ssh.exe'

function Get-VmState {
    $line = & $vbm showvminfo $VmName --machinereadable | Where-Object { $_ -match '^VMState=' } | Select-Object -First 1
    if (-not $line) { return 'absent' }
    return (($line -split '=', 2)[1]).Trim('"')
}

$state = Get-VmState
if ($state -eq 'absent') {
    Write-Output "VM '$VmName' is not registered."
    exit 0
}
if ($state -eq 'poweroff' -or $state -eq 'aborted') {
    Write-Output "VM '$VmName' is already stopped."
    exit 0
}

if (Test-Path -LiteralPath $keyPath -PathType Leaf) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $ssh -i $keyPath -p $SshPort -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$knownHosts" -o ConnectTimeout=5 -o ServerAliveInterval=3 -o ServerAliveCountMax=1 -o BatchMode=yes zarya@127.0.0.1 'sudo systemctl poweroff' 2>$null | Out-Null
    $ErrorActionPreference = $previous
}

$deadline = (Get-Date).AddSeconds($WaitSeconds)
while ((Get-Date) -lt $deadline) {
    if ((Get-VmState) -in @('poweroff', 'aborted')) { break }
    Start-Sleep -Seconds 1
}
if ((Get-VmState) -notin @('poweroff', 'aborted')) {
    & $vbm controlvm $VmName acpipowerbutton | Out-Null
    $deadline = (Get-Date).AddSeconds(15)
    while ((Get-Date) -lt $deadline) {
        if ((Get-VmState) -in @('poweroff', 'aborted')) { break }
        Start-Sleep -Seconds 1
    }
}
if ((Get-VmState) -notin @('poweroff', 'aborted')) {
    & $vbm controlvm $VmName poweroff | Out-Null
    Start-Sleep -Seconds 2
}
Write-Output "VM '$VmName' stopped."
