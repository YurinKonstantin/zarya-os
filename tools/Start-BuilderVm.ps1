[CmdletBinding()]
param(
    [string]$VmName = 'zarya-builder',
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\work\vm'),
    [int]$SshPort = 2222,
    [int]$WaitSeconds = 180
)

$ErrorActionPreference = 'Stop'
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
$keyPath = Join-Path $WorkDir 'keys\zarya_builder_ed25519'
$knownHosts = Join-Path $WorkDir 'known_hosts_vbox'
$vbm = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$ssh = 'C:\Windows\System32\OpenSSH\ssh.exe'

function Get-VmState {
    $line = & $vbm showvminfo $VmName --machinereadable | Where-Object { $_ -match '^VMState=' } | Select-Object -First 1
    if (-not $line) { throw "Cannot read state of VirtualBox VM '$VmName'." }
    return (($line -split '=', 2)[1]).Trim('"')
}

$state = Get-VmState
if ($state -eq 'poweroff' -or $state -eq 'aborted') {
    & $vbm startvm $VmName --type headless | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage startvm failed with exit code $LASTEXITCODE" }
} elseif ($state -ne 'running' -and $state -ne 'paused') {
    throw "Unexpected VM state '$state' for '$VmName'."
}

$deadline = (Get-Date).AddSeconds($WaitSeconds)
$ready = $false
while ((Get-Date) -lt $deadline) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $output = & $ssh -i $keyPath -p $SshPort -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$knownHosts" -o ConnectTimeout=4 -o ServerAliveInterval=3 -o ServerAliveCountMax=1 -o BatchMode=yes -o LogLevel=ERROR zarya@127.0.0.1 'echo BUILDER_READY; uname -r' 2>$null
    $code = $LASTEXITCODE
    $ErrorActionPreference = $previous
    if ($code -eq 0 -and ($output -join "`n") -match 'BUILDER_READY') {
        $ready = $true
        break
    }
    Start-Sleep -Seconds 3
}

if (-not $ready) {
    throw "Builder VM '$VmName' did not become reachable over SSH on port $SshPort within $WaitSeconds seconds."
}
Write-Output "VM=$VmName"
Write-Output "SSH_PORT=$SshPort"
Write-Output "SSH_KEY=$keyPath"
$output
