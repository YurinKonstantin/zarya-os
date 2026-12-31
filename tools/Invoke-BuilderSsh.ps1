[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RemoteCommand,
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\work\vm'),
    [int]$SshPort = 2222
)

$ErrorActionPreference = 'Stop'
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
$keyPath = Join-Path $WorkDir 'keys\zarya_builder_ed25519'
$knownHosts = Join-Path $WorkDir 'known_hosts_vbox'
$ssh = 'C:\Windows\System32\OpenSSH\ssh.exe'
if (-not (Test-Path -LiteralPath $keyPath -PathType Leaf)) { throw "SSH key not found: $keyPath" }

$sshArguments = @(
    '-i', $keyPath,
    '-p', "$SshPort",
    '-o', 'StrictHostKeyChecking=accept-new',
    '-o', "UserKnownHostsFile=$knownHosts",
    '-o', 'ConnectTimeout=5',
    '-o', 'ServerAliveInterval=5',
    '-o', 'ServerAliveCountMax=2',
    '-o', 'BatchMode=yes',
    '-o', 'LogLevel=ERROR',
    'zarya@127.0.0.1',
    $RemoteCommand
)
& $ssh @sshArguments
exit $LASTEXITCODE
