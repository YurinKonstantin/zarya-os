[CmdletBinding()]
param(
    [string]$BaseImage = (Join-Path $PSScriptRoot '..\work\downloads\Fedora-Cloud-Base-Generic-45-1.4.x86_64.qcow2'),
    [string]$WorkDir = (Join-Path $PSScriptRoot '..\work\vm'),
    [string]$SeedIso = (Join-Path $PSScriptRoot '..\work\vm\builder-seed.iso'),
    [string]$VmName = 'zarya-builder',
    [int]$SshPort = 2222,
    [int]$Cpus = 4,
    [int]$MemoryMB = 8192,
    [int]$DiskGB = 64
)

$ErrorActionPreference = 'Stop'
$BaseImage = [System.IO.Path]::GetFullPath($BaseImage)
$WorkDir = [System.IO.Path]::GetFullPath($WorkDir)
$SeedIso = [System.IO.Path]::GetFullPath($SeedIso)
$vbm = 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'
$qemuImg = 'C:\Program Files\qemu\qemu-img.exe'
$vdi = Join-Path $WorkDir 'builder.vdi'
$vmBase = Join-Path $WorkDir 'vbox'

foreach ($required in @($vbm, $qemuImg, $BaseImage, $SeedIso)) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required file not found: $required" }
}
if ((& $vbm list vms) -match ('"' + [regex]::Escape($VmName) + '"')) {
    throw "VirtualBox VM '$VmName' already exists. Refusing to modify an existing VM."
}
New-Item -ItemType Directory -Force -Path $WorkDir, $vmBase | Out-Null

if (-not (Test-Path -LiteralPath $vdi -PathType Leaf)) {
    & $qemuImg convert -O vdi $BaseImage $vdi
    if ($LASTEXITCODE -ne 0) { throw "qemu-img convert failed with exit code $LASTEXITCODE" }
}
& $vbm modifymedium disk $vdi --resize "$($DiskGB * 1024)" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "VBoxManage modifymedium failed with exit code $LASTEXITCODE" }

function Invoke-VBox([string[]]$Arguments) {
    & $vbm @Arguments
    if ($LASTEXITCODE -ne 0) { throw "VBoxManage failed with exit code $LASTEXITCODE" }
}

Invoke-VBox @('createvm', '--name', $VmName, '--ostype', 'Fedora_64', '--register', '--basefolder', $vmBase)
Invoke-VBox @('modifyvm', $VmName, '--memory', "$MemoryMB", '--cpus', "$Cpus", '--firmware', 'efi', '--graphicscontroller', 'vmsvga', '--nic1', 'nat', '--natpf1', "ssh,tcp,127.0.0.1,$SshPort,,22")
Invoke-VBox @('storagectl', $VmName, '--name', 'SATA', '--add', 'sata', '--controller', 'IntelAHCI', '--portcount', '2', '--bootable', 'on')
Invoke-VBox @('storageattach', $VmName, '--storagectl', 'SATA', '--port', '0', '--device', '0', '--type', 'hdd', '--medium', $vdi)
Invoke-VBox @('storageattach', $VmName, '--storagectl', 'SATA', '--port', '1', '--device', '0', '--type', 'dvddrive', '--medium', $SeedIso)

Write-Output "VM=$VmName"
Write-Output "VDI=$vdi"
Write-Output "SSH_PORT=$SshPort"
Write-Output 'Run Start-BuilderVm.ps1 to start the VM.'
