[CmdletBinding()]
param(
    [string]$SeedDir = (Join-Path $PSScriptRoot '..\work\vm\cloud-init'),
    [string]$KeyPath = (Join-Path $PSScriptRoot '..\work\vm\keys\zarya_builder_ed25519'),
    [string]$IsoPath = (Join-Path $PSScriptRoot '..\work\vm\builder-seed.iso'),
    [string]$UserName = 'zarya'
)

$ErrorActionPreference = 'Stop'
$SeedDir = [System.IO.Path]::GetFullPath($SeedDir)
$KeyPath = [System.IO.Path]::GetFullPath($KeyPath)
$IsoPath = [System.IO.Path]::GetFullPath($IsoPath)
New-Item -ItemType Directory -Force -Path $SeedDir, (Split-Path $KeyPath -Parent), (Split-Path $IsoPath -Parent) | Out-Null

if (-not (Test-Path -LiteralPath $KeyPath -PathType Leaf)) {
    $keygen = (Get-Command ssh-keygen.exe -ErrorAction Stop).Source
    $keygenArgs = "-t ed25519 -N `"`" -C zarya-builder -f `"$KeyPath`""
    $keygenProcess = Start-Process -FilePath $keygen -ArgumentList $keygenArgs -Wait -NoNewWindow -PassThru
    if ($keygenProcess.ExitCode -ne 0) { throw "ssh-keygen failed with exit code $($keygenProcess.ExitCode)" }
}

$publicKey = (Get-Content -Raw -Encoding UTF8 -LiteralPath ($KeyPath + '.pub')).Trim()
if (-not $publicKey.StartsWith('ssh-ed25519 ')) { throw 'Unexpected public key format.' }
$utf8 = New-Object System.Text.UTF8Encoding($false)

$userData = @"
#cloud-config
hostname: zarya-builder
users:
  - default
  - name: $UserName
    gecos: Zarya Builder
    groups: wheel, adm
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    lock_passwd: true
    ssh_authorized_keys:
      - $publicKey
ssh_pwauth: false
disable_root: true
timezone: Europe/Moscow
package_update: false
package_upgrade: false
"@

$metaData = @"
instance-id: zarya-builder-001
local-hostname: zarya-builder
"@

[System.IO.File]::WriteAllText((Join-Path $SeedDir 'user-data'), $userData, $utf8)
[System.IO.File]::WriteAllText((Join-Path $SeedDir 'meta-data'), $metaData, $utf8)

Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

public static class ZaryaComStream
{
    public static void Save(object streamObject, string path)
    {
        IStream stream = (IStream)streamObject;
        byte[] buffer = new byte[65536];
        IntPtr bytesRead = Marshal.AllocHGlobal(4);
        try
        {
            using (FileStream fs = new FileStream(path, FileMode.Create, FileAccess.Write))
            {
                while (true)
                {
                    stream.Read(buffer, buffer.Length, bytesRead);
                    int count = Marshal.ReadInt32(bytesRead);
                    if (count <= 0) { break; }
                    fs.Write(buffer, 0, count);
                }
            }
        }
        finally
        {
            Marshal.FreeHGlobal(bytesRead);
        }
    }
}
'@

$fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
$fsi.FileSystemsToCreate = 3
$fsi.VolumeName = 'cidata'
$fsi.Root.AddTree($SeedDir, $false)
$result = $fsi.CreateResultImage()
[ZaryaComStream]::Save($result.ImageStream, $IsoPath)
[void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($fsi)

Write-Output "SEED_DIR=$SeedDir"
Write-Output "PUBLIC_KEY=$KeyPath.pub"
Write-Output "PRIVATE_KEY=$KeyPath"
Write-Output "ISO=$IsoPath"
