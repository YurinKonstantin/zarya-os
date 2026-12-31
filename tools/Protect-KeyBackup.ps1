[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Archive,
    [string]$OutputDir = 'C:\ZaryaOS-work\key-backups',
    [string]$PassphraseFile = (Join-Path $env:APPDATA 'ZaryaOS\dev-key-backup.password.dpapi')
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security

$Archive = (Resolve-Path -LiteralPath $Archive).Path
$plain = [System.IO.File]::ReadAllBytes($Archive)
$rng = New-Object System.Security.Cryptography.RNGCryptoServiceProvider
$passBytes = New-Object byte[] 32
$rng.GetBytes($passBytes)
$passText = [Convert]::ToBase64String($passBytes)
$salt = New-Object byte[] 16
$rng.GetBytes($salt)
$iv = New-Object byte[] 16
$rng.GetBytes($iv)
$kdf = New-Object System.Security.Cryptography.Rfc2898DeriveBytes($passText, $salt, 200000, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
$key = $kdf.GetBytes(32)
$aes = [System.Security.Cryptography.Aes]::Create()
$aes.KeySize = 256
$aes.Mode = [System.Security.Cryptography.CipherMode]::CBC
$aes.Padding = [System.Security.Cryptography.PaddingMode]::PKCS7
$aes.Key = $key
$aes.IV = $iv
$encryptor = $aes.CreateEncryptor()
$encrypted = $encryptor.TransformFinalBlock($plain, 0, $plain.Length)
$magic = [System.Text.Encoding]::ASCII.GetBytes('ZARYAKEY1')
$outBytes = New-Object byte[] ($magic.Length + $salt.Length + $iv.Length + $encrypted.Length)
[Array]::Copy($magic, 0, $outBytes, 0, $magic.Length)
[Array]::Copy($salt, 0, $outBytes, $magic.Length, $salt.Length)
[Array]::Copy($iv, 0, $outBytes, $magic.Length + $salt.Length, $iv.Length)
[Array]::Copy($encrypted, 0, $outBytes, $magic.Length + $salt.Length + $iv.Length, $encrypted.Length)

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$outFile = Join-Path $OutputDir ([System.IO.Path]::GetFileName($Archive) + '.enc')
[System.IO.File]::WriteAllBytes($outFile, $outBytes)
$dpapiDir = Split-Path -Parent $PassphraseFile
New-Item -ItemType Directory -Path $dpapiDir -Force | Out-Null
$dpapi = [System.Security.Cryptography.ProtectedData]::Protect([System.Text.Encoding]::UTF8.GetBytes($passText), $null, [System.Security.Cryptography.DataProtectionScope]::CurrentUser)
[System.IO.File]::WriteAllBytes($PassphraseFile, $dpapi)
[System.IO.File]::WriteAllBytes($Archive, (New-Object byte[] 0))
Remove-Item -LiteralPath $Archive -Force
Write-Output "ENCRYPTED_BACKUP=$outFile"
Write-Output "DPAPI_PASSPHRASE_FILE=$PassphraseFile"
Write-Output "ARCHIVE_SHA256=$((Get-FileHash -Algorithm SHA256 -LiteralPath $outFile).Hash)"
