[CmdletBinding()]
param(
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\work\vm'),
    [string]$VmName = 'zarya-test',
    [string]$DiskName = 'zarya-test-disk.vdi',
    [int]$SshPort = 2223,
    [int]$Cpus = 4,
    [int]$MemoryMB = 8192
)

$ErrorActionPreference = 'Stop'
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
$disk = Join-Path $WorkDir $DiskName
$vmBase = Join-Path $WorkDir 'vbox'
$vbm = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'

if (-not (Test-Path -LiteralPath $disk -PathType Leaf)) { throw "Test disk not found: $disk" }
if ((& $vbm list vms) -match ('"' + [regex]::Escape($VmName) + '"')) {
    throw "VirtualBox VM '$VmName' already exists. Refusing to modify an existing VM."
}

function Invoke-VBox([string[]]$Arguments) {
    & $vbm @Arguments
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage failed with exit code $LASTEXITCODE" }
}

Invoke-VBox @('createvm', '--name', $VmName, '--ostype', 'Fedora_64', '--register', '--basefolder', $vmBase)
Invoke-VBox @('modifyvm', $VmName, '--memory', "$MemoryMB", '--cpus', "$Cpus", '--firmware', 'efi', '--graphicscontroller', 'vmsvga', '--nic1', 'nat', '--natpf1', "ssh,tcp,127.0.0.1,$SshPort,,22")
Invoke-VBox @('storagectl', $VmName, '--name', 'SATA', '--add', 'sata', '--controller', 'IntelAHCI', '--portcount', '1', '--bootable', 'on')
Invoke-VBox @('storageattach', $VmName, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'hdd', '--medium', $disk)

Write-Output "VM=$VmName"
Write-Output "DISK=$disk"
Write-Output "SSH_PORT=$SshPort"
