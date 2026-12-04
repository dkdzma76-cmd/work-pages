# 인산정 계정 163개(교사 1 + 학생 162) 만들기
# 사용법: 이 폴더에서  .\run-provision.ps1
# secret(service_role) 키는 화면에 보이지 않게 입력받고, 이 창이 닫히면 사라집니다. 파일에 저장하지 않습니다.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')

$env:SUPABASE_URL = 'https://vdsdjxzgwxrcwzafpvty.supabase.co'
$sec = Read-Host -AsSecureString 'Supabase service_role(secret) 키를 붙여 넣고 Enter (화면에 보이지 않습니다)'
$env:SUPABASE_SERVICE_ROLE_KEY = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
try {
  node provision.mjs @args
} finally {
  Remove-Item Env:SUPABASE_SERVICE_ROLE_KEY -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host 'passwords.csv 는 이 폴더에 있습니다. 학생에게 나눠 준 뒤 지우세요. (GitHub에는 올라가지 않습니다)'
