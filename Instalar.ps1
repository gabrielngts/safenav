#requires -Version 5.1
<#
  SafeNav - instalador.
  Sem parametro: instala tudo o que falta (motor WebView2, listas, extensao, VPN se ligada no config).
    -Listas     so baixa/atualiza as listas de bloqueio
    -Vpn        so baixa a VPN (wgcf + wireproxy, Cloudflare WARP gratis)
    -Extensoes  so baixa o uBlock Origin Lite
    -Silencioso nao espera tecla no final
#>
param(
  [switch]$Listas,
  [switch]$Vpn,
  [switch]$Extensoes,
  [switch]$Silencioso
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

$Raiz = $PSScriptRoot
$Lib = Join-Path $Raiz 'lib'
$Tmp = Join-Path ([IO.Path]::GetTempPath()) ('SafeNav-instalar-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

# Versao fixa do SDK do WebView2 + hash conferido. Trocar os dois juntos.
$VersaoSdk = '1.0.4370.26'
$HashSdk = '1C0DACAC84B70109B3FD42F90C53A0BA942ABC3A87590D7A4E0CCD86E4A06CF4'

$FontesListas = @(
  @{ Nome = 'HaGeZi Pro';               Url = 'https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro-onlydomains.txt' },
  @{ Nome = 'HaGeZi Pop-Up Ads';        Url = 'https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/popupads-onlydomains.txt' },
  @{ Nome = 'HaGeZi Threat Intel mini'; Url = 'https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/tif.mini-onlydomains.txt' }
)

function Passo([string]$t) { Write-Host ''; Write-Host "  $t" -ForegroundColor White }
function Ok([string]$t)    { Write-Host "    ok  $t" -ForegroundColor Gray }
function Aviso([string]$t) { Write-Host "    !!  $t" -ForegroundColor Yellow }
function Falha([string]$t) { Write-Host "    XX  $t" -ForegroundColor Red }

function Baixar([string]$url, [string]$destino) {
  Invoke-WebRequest -Uri $url -OutFile $destino -UseBasicParsing -Headers @{ 'User-Agent' = 'SafeNav-Instalador' }
  Unblock-File -Path $destino -ErrorAction SilentlyContinue
}

function Arquitetura {
  switch ($env:PROCESSOR_ARCHITECTURE) {
    'ARM64' { 'arm64' }
    'x86'   { if ($env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') { 'arm64' } elseif ($env:PROCESSOR_ARCHITEW6432) { 'amd64' } else { '386' } }
    default { 'amd64' }
  }
}

function Ultima-Versao([string]$repo, [string]$padraoAsset) {
  $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -UseBasicParsing -Headers @{ 'User-Agent' = 'SafeNav-Instalador' }
  $asset = $rel.assets | Where-Object { $_.name -match $padraoAsset } | Select-Object -First 1
  if (-not $asset) { throw "Nenhum arquivo '$padraoAsset' na versao $($rel.tag_name) de $repo." }
  return $asset
}

function Ler-Config {
  $c = Join-Path $Raiz 'config.json'
  if (Test-Path $c) { return (Get-Content $c -Raw -Encoding UTF8 | ConvertFrom-Json) }
  return $null
}

# ---------------------------------------------------------------- runtime
function Versao-Runtime {
  $id = '{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
  $chaves = @(
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\$id",
    "HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\$id",
    "HKCU:\Software\Microsoft\EdgeUpdate\Clients\$id"
  )
  foreach ($k in $chaves) {
    $pv = (Get-ItemProperty -Path $k -Name pv -ErrorAction SilentlyContinue).pv
    if ($pv -and $pv -ne '0.0.0.0') { return $pv }
  }
  return $null
}

function Instalar-Runtime {
  Passo 'Motor do navegador (Microsoft Edge WebView2 Runtime)'
  $v = Versao-Runtime
  if ($v) { Ok "ja instalado ($v)"; return }
  $exe = Join-Path $Tmp 'MicrosoftEdgeWebview2Setup.exe'
  Baixar 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' $exe
  $assin = Get-AuthenticodeSignature -FilePath $exe
  if ($assin.Status -ne 'Valid' -or $assin.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    throw 'O instalador do WebView2 baixado nao tem assinatura valida da Microsoft. Abortado.'
  }
  $p = Start-Process -FilePath $exe -ArgumentList '/silent', '/install' -Wait -PassThru
  if ($p.ExitCode -ne 0 -or -not (Versao-Runtime)) { throw "Falha ao instalar o WebView2 Runtime (codigo $($p.ExitCode))." }
  Ok "instalado ($(Versao-Runtime))"
}

# ---------------------------------------------------------------- sdk
function Instalar-Sdk {
  Passo "Biblioteca WebView2 $VersaoSdk"
  $pronto = (Test-Path (Join-Path $Lib 'Microsoft.Web.WebView2.Core.dll')) -and
            (Test-Path (Join-Path $Lib 'Microsoft.Web.WebView2.WinForms.dll')) -and
            (Test-Path (Join-Path $Lib 'x64\WebView2Loader.dll'))
  if ($pronto) { Ok 'ja instalada'; return }

  $pkg = Join-Path $Tmp 'webview2.zip'
  Baixar "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$VersaoSdk/microsoft.web.webview2.$VersaoSdk.nupkg" $pkg
  $hash = (Get-FileHash -Path $pkg -Algorithm SHA256).Hash
  if ($hash -ne $HashSdk) { throw "Hash do pacote WebView2 nao confere ($hash). Abortado." }
  Ok 'pacote conferido (SHA256)'

  $dest = Join-Path $Tmp 'webview2'
  [IO.Compression.ZipFile]::ExtractToDirectory($pkg, $dest)
  New-Item -ItemType Directory -Force -Path $Lib | Out-Null
  Copy-Item (Join-Path $dest 'lib\net462\Microsoft.Web.WebView2.Core.dll') $Lib -Force
  Copy-Item (Join-Path $dest 'lib\net462\Microsoft.Web.WebView2.WinForms.dll') $Lib -Force
  foreach ($a in 'x64', 'x86', 'arm64') {
    $d = Join-Path $Lib $a
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    Copy-Item (Join-Path $dest "runtimes\win-$a\native\WebView2Loader.dll") $d -Force
  }
  Get-ChildItem $Lib -Recurse -File | Unblock-File -ErrorAction SilentlyContinue
  Ok 'instalada em lib\'
}

# ---------------------------------------------------------------- listas
function Atualizar-Listas {
  Passo 'Listas de bloqueio (anuncio, pop-up, rastreador, malware)'
  $pasta = Join-Path $Raiz 'listas\baixadas'
  New-Item -ItemType Directory -Force -Path $pasta | Out-Null
  $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
  $baixou = 0
  foreach ($f in $FontesListas) {
    try {
      $arq = Join-Path $Tmp ([IO.Path]::GetRandomFileName())
      Baixar $f.Url $arq
      $antes = $set.Count
      foreach ($linha in [IO.File]::ReadAllLines($arq)) {
        $t = $linha.Trim()
        if ($t.Length -eq 0 -or $t[0] -eq '#' -or $t[0] -eq '!') { continue }
        $i = $t.IndexOfAny([char[]]@(' ', "`t"))
        if ($i -gt 0) { $t = $t.Substring($i).Trim() }   # formato hosts: "0.0.0.0 dominio"
        if ($t.StartsWith('*.')) { $t = $t.Substring(2) }
        [void]$set.Add($t.ToLowerInvariant())
      }
      $baixou++
      Ok ("{0}: {1:N0} dominios" -f $f.Nome, ($set.Count - $antes))
    } catch {
      Aviso "$($f.Nome): falhou ($($_.Exception.Message))"
    }
  }
  if ($baixou -eq 0) {
    Aviso 'Nenhuma lista baixou. O SafeNav segue com a lista base e a anterior (se houver).'
    return
  }
  $final = Join-Path $pasta 'combinado.txt'
  $novo = "$final.novo"
  $arr = New-Object string[] $set.Count
  $set.CopyTo($arr)
  [IO.File]::WriteAllLines($novo, $arr)
  Move-Item -Path $novo -Destination $final -Force
  Ok ("total: {0:N0} dominios em listas\baixadas\combinado.txt" -f $set.Count)
}

# ---------------------------------------------------------------- extensao
function Instalar-Extensoes {
  Passo 'uBlock Origin Lite (filtro cosmetico extra)'
  $dest = Join-Path $Raiz 'extensoes\ublock-lite'
  if (Test-Path (Join-Path $dest 'manifest.json')) { Ok 'ja instalada'; return }
  try {
    $asset = Ultima-Versao 'uBlockOrigin/uBOL-home' 'chromium.*\.zip$'
    $zip = Join-Path $Tmp $asset.name
    Baixar $asset.browser_download_url $zip
    $ext = Join-Path $Tmp 'ubol'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $ext)
    $manifesto = Get-ChildItem $ext -Recurse -Filter manifest.json | Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if (-not $manifesto) { throw 'manifest.json nao encontrado no pacote.' }
    if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Copy-Item $manifesto.Directory.FullName $dest -Recurse -Force
    Ok "instalada ($($asset.name))"
  } catch {
    Aviso "uBlock Lite nao instalou: $($_.Exception.Message). O bloqueio nativo do SafeNav continua funcionando."
  }
}

# ---------------------------------------------------------------- vpn
function Instalar-Vpn {
  Passo 'VPN gratis (Cloudflare WARP via wgcf + wireproxy, so para o SafeNav)'
  $dir = Join-Path $Raiz 'vpn'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $arq = Arquitetura
  if ($arq -eq '386') { $arq = 'amd64' }

  $wgcf = Join-Path $dir 'wgcf.exe'
  if (-not (Test-Path $wgcf)) {
    $a = Ultima-Versao 'ViRb3/wgcf' "windows_$arq\.exe$"
    Baixar $a.browser_download_url $wgcf
    Ok "wgcf ($($a.name))"
  } else { Ok 'wgcf ja instalado' }

  $wp = Join-Path $dir 'wireproxy.exe'
  if (-not (Test-Path $wp)) {
    $a = Ultima-Versao 'whyvl/wireproxy' "windows_$arq\.tar\.gz$"
    $tgz = Join-Path $Tmp $a.name
    Baixar $a.browser_download_url $tgz
    $x = Join-Path $Tmp 'wireproxy'
    New-Item -ItemType Directory -Force -Path $x | Out-Null
    & tar.exe -xzf $tgz -C $x
    if ($LASTEXITCODE -ne 0) { throw 'tar.exe falhou ao extrair o wireproxy.' }
    $exe = Get-ChildItem $x -Recurse -Filter 'wireproxy.exe' | Select-Object -First 1
    if (-not $exe) { throw 'wireproxy.exe nao encontrado no pacote.' }
    Copy-Item $exe.FullName $wp -Force
    Unblock-File $wp -ErrorAction SilentlyContinue
    Ok "wireproxy ($($a.name))"
  } else { Ok 'wireproxy ja instalado' }

  $perfil = Join-Path $dir 'wgcf-profile.conf'
  if (-not (Test-Path $perfil)) {
    Push-Location $dir
    try {
      if (-not (Test-Path 'wgcf-account.toml')) {
        & $wgcf register --accept-tos | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'wgcf register falhou (a Cloudflare pode estar limitando cadastros; tente mais tarde).' }
      }
      & $wgcf generate | Out-Host
      if ($LASTEXITCODE -ne 0 -or -not (Test-Path $perfil)) { throw 'wgcf generate falhou.' }
    } finally { Pop-Location }
    Ok 'conta WARP gratis criada e perfil gerado'
  } else { Ok 'perfil WARP ja existe' }
}

# ---------------------------------------------------------------- execucao
$codigo = 0
try {
  Write-Host ''
  Write-Host '  SafeNav - instalacao' -ForegroundColor Red
  $tudo = -not ($Listas -or $Vpn -or $Extensoes)
  $cfg = Ler-Config

  if ($tudo) {
    Instalar-Runtime
    Instalar-Sdk
    Atualizar-Listas
    if (-not $cfg -or $cfg.extensoes) { Instalar-Extensoes }
    if ($cfg -and $cfg.vpn.ativo -and "$($cfg.vpn.modo)" -eq 'warp') { Instalar-Vpn }
  } else {
    if ($Listas)    { Atualizar-Listas }
    if ($Extensoes) { Instalar-Extensoes }
    if ($Vpn)       { Instalar-Vpn }
  }
  Write-Host ''
  Write-Host '  Pronto.' -ForegroundColor Green
} catch {
  Falha $_.Exception.Message
  $codigo = 1
} finally {
  Remove-Item $Tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if (-not $Silencioso) {
  Write-Host ''
  Write-Host '  Aperte uma tecla para fechar.' -ForegroundColor DarkGray
  [void][Console]::ReadKey($true)
}
exit $codigo
