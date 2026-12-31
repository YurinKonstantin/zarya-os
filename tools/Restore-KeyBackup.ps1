[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$EncryptedBackup,
    [Parameter(Mandatory = $true)][string]$OutArchive,
    [string]$PassphraseFile = (Join-Path $env:APPDATA 'ZaryaOS\dev-key-backup.password.dpapi')
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security

$EncryptedBackup = (Resolve-Path -LiteralPath $EncryptedBackup).Path
$blob = [System.IO.File]::ReadAllBytes($EncryptedBackup)
$magic = [System.Text.Encoding]::ASCII.GetBytes('ZARYAKEY1')
if ($blob.Length -lt ($magic.Length + 32) -or -not [System.Linq.Enumerable]::SequenceEqual([byte[]]$blob[0..($magic.Length - 1)], [byte[]]$magic)) {
    throw 'Not a ZARYAKEY1 backup'
}
$offset = $magic.Length
$salt = [byte[]]$blob[$offset..($offset + 15)]
$offset += 16
$iv = [byte[]]$blob[$offset..($offset + 15)]
$offset += 16
$cipher = [byte[]]$blob[$offset..($blob.Length - 1)]
$dpapi = [System.IO.File]::ReadAllBytes($PassphraseFile)
$passText = [System.Text.Encoding]::UTF8.GetString([System.Security.Cryptography.ProtectedData]::Unprotect($dpapi, $null, [System.Security.Cryptography.DataProtectionScope]::CurrentUser))
$kdf = New-Object System.Security.Cryptography.Rfc2898DeriveBytes($passText, $salt, 200000, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
$key = $kdf.GetBytes(32)
$aes = [System.Security.Cryptography.Aes]::Create()
$aes.KeySize = 256
$aes.Mode = [System.Security.Cryptography.CipherMode]::CBC
$aes.Padding = [System.Security.Cryptography.PaddingMode]::PKCS7
$aes.Key = $key
$aes.IV = $iv
$decryptor = $aes.CreateDecryptor()
$plain = $decryptor.TransformFinalBlock($cipher, 0, $cipher.Length)
$outDir = Split-Path -Parent $OutArchive
if ($outDir) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
[System.IO.File]::WriteAllBytes($OutArchive, $plain)
Write-Output "RESTORED_ARCHIVE=$((Resolve-Path -LiteralPath $OutArchive).Path)"
Write-Output "RESTORED_SHA256=$((Get-FileHash -Algorithm SHA256 -LiteralPath $OutArchive).Hash)"
