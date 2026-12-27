# SafeNav: navegador simples para ver vídeo sem anúncio.
# Código aberto (MIT): https://github.com/gabrielngts/safenav
#
# Para abrir: botão direito neste arquivo > "Executar com o PowerShell".
#
# Mapa do arquivo:
#    1. Configuração                   7. Tela inicial
#    2. Base (cores, textos, versões)  8. Proteção dentro da página
#    3. Janela única e sem console     9. Barra e janela
#    4. Downloads da primeira vez     10. Navegação
#    5. Ícone e atalho                11. Ligar o motor e as proteções
#    6. Lista de bloqueio             12. Abrir e, no fim, limpar tudo

# ===== 1. Configuração =======================================================

$PROXY    = ''    # proxy só para o SafeNav. Ex.: 'socks5://127.0.0.1:40000'
$BLOQUEAR = @()   # domínios a mais para bloquear. Ex.: @('anuncio.com')
$PERMITIR = @()   # domínios que nunca bloqueia. Ex.: @('meuplayer.com')

# ===== 2. Base (cores, textos, versões) ======================================

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Cores
function Cor($hex) { [Drawing.ColorTranslator]::FromHtml($hex) }
$Fundo = Cor '#090D12'; $Campo = Cor '#121820'; $Linha = Cor '#1E2731'
$Claro = Cor '#F4F2EE'; $Cinza = Cor '#9AA3AD'; $Verm  = Cor '#E5352B'

# Idioma do Windows. Toda frase da tela vem nos três, nesta ordem: inglês, português, espanhol.
$Idioma = switch ((Get-UICulture).TwoLetterISOLanguageName) { 'pt' { 1 } 'es' { 2 } default { 0 } }
function Frase($en, $pt, $es) { @($en, $pt, $es)[$Idioma] }

# Caixa de mensagem. Devolve $true para Yes/OK. -Detalhe mostra o erro técnico no fim.
function Mensagem($en, $pt, $es, $Detalhe, [switch]$Pergunta) {
  $f = New-Object Windows.Forms.Form
  $f.Text = 'SafeNav'; $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'
  $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.TopMost = $true
  $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
  $f.BackColor = $Fundo; $f.ForeColor = $Claro
  $f.Font = New-Object Drawing.Font('Segoe UI', 10)
  $tudo = New-Object Windows.Forms.FlowLayoutPanel
  $tudo.FlowDirection = 'TopDown'; $tudo.AutoSize = $true; $tudo.Padding = New-Object Windows.Forms.Padding(18)
  $texto = New-Object Windows.Forms.Label
  $texto.AutoSize = $true; $texto.MaximumSize = New-Object Drawing.Size(440, 0)
  $texto.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 16)
  $texto.Text = Frase $en $pt $es
  if ($Detalhe) { $texto.Text += "`n`n$Detalhe" }
  $botoes = New-Object Windows.Forms.FlowLayoutPanel
  $botoes.AutoSize = $true
  $nomes = if ($Pergunta) { 'Yes', 'No' } else { , 'OK' }
  foreach ($n in $nomes) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $n; $b.DialogResult = $n; $b.Size = New-Object Drawing.Size(88, 32)
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.ForeColor = [Drawing.Color]::White
    $b.BackColor = if ($n -eq 'No') { $Linha } else { $Verm }
    $botoes.Controls.Add($b)
  }
  $tudo.Controls.Add($texto); $tudo.Controls.Add($botoes); $f.Controls.Add($tudo)
  $f.AcceptButton = $botoes.Controls[0]
  if ($Pergunta) { $f.CancelButton = $botoes.Controls[1] }
  $r = $f.ShowDialog(); $f.Dispose()
  return ($r -eq 'Yes' -or $r -eq 'OK')
}

# O Windows 7 vem com PowerShell e .NET antigos demais: só dá para avisar
$net = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction SilentlyContinue).Release
if ($PSVersionTable.PSVersion.Major -lt 3 -or $net -lt 378389) {
  if (Mensagem 'This Windows needs two free Microsoft updates: .NET Framework 4.8 and PowerShell 5.1. Open the download pages?' `
               'Este Windows precisa de duas atualizações grátis da Microsoft: .NET Framework 4.8 e PowerShell 5.1. Abrir as páginas de download?' `
               'Este Windows necesita dos actualizaciones gratuitas de Microsoft: .NET Framework 4.8 y PowerShell 5.1. ¿Abrir las páginas de descarga?' -Pergunta) {
    Start-Process 'https://dotnet.microsoft.com/download/dotnet-framework/net48'
    Start-Process 'https://www.microsoft.com/download/details.aspx?id=54616'
  }
  exit
}

# O Windows marca arquivo baixado da internet e pergunta "Executar?" toda vez.
# Você já aceitou uma vez: tira a marca só deste arquivo.
Unblock-File -LiteralPath $PSCommandPath -ErrorAction SilentlyContinue

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

# WebView2: a versão nova no Windows 10/11. No 7/8, a última que funciona com o motor 109 e o .NET 4.5.
if ([Environment]::OSVersion.Version.Major -ge 10 -and $net -ge 394802) {   # 394802 = .NET 4.6.2
  $SdkVersao = '1.0.2903.40'; $SdkNet = 'net462'
  $SdkHash   = 'EF128016DD1E51C59178C827ED5B8AA3322C57AFA8675D930F8109505542AD74'
} else {
  $SdkVersao = '1.0.1518.46'; $SdkNet = 'net45'
  $SdkHash   = '63020B2D569D09A2098AE1CA20DD4CC281885F794AA00FC8812C6AB52DD49618'
}

$Pasta       = Join-Path $PSScriptRoot 'SafeNav-dados'
$PastaListas = Join-Path $Pasta 'listas'
$Lib         = Join-Path $Pasta "webview2-$SdkVersao"
$Sessao      = Join-Path $env:TEMP ('SafeNav-' + [Guid]::NewGuid().ToString('N'))   # cookies e cache; apagado ao fechar

# Listas do HaGeZi. Cada uma se atualiza sozinha: se uma falhar, as outras seguem.
$ListaUrl = 'https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/{0}-onlydomains.txt'
$Listas   = 'pro.plus', 'popupads', 'tif.mini', 'gambling.medium'   # a última é a de casas de aposta
# Bloqueio básico: o que as listas não têm e o mais comum, caso elas não baixem
$Base = 'popads.net popcash.net propellerads.com propu.sh monetag.com onclickads.net adsterra.com exoclick.com ' +
        'juicyads.com hilltopads.net admaven.com onesignal.com doubleclick.net googlesyndication.com taboola.com ' +
        'outbrain.com amazon-adsystem.com google-analytics.com googletagmanager.com imasdk.googleapis.com'
$BasePermitidos = 'duckduckgo.com duck.com challenges.cloudflare.com hcaptcha.com recaptcha.net gstatic.com ' +
                  'jwpcdn.com jwplayer.com cdn.jsdelivr.net cdnjs.cloudflare.com vjs.zencdn.net cdn.plyr.io ' +
                  'bunkrr.su'   # domínio antigo do Bunkr que a lista bloqueia

# ===== 3. Janela única e sem console =========================================

Add-Type -Namespace SafeNav -Name Win -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int modo);
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int valor, int tam);
[DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder nome, int tam);
'@

# Esconde a janela preta do PowerShell. O Terminal do Windows 11 não deixa esconder:
# nesse caso o SafeNav se reabre no console clássico (conhost), já escondido.
$Conhost = "$env:SystemRoot\System32\conhost.exe"
$console = [SafeNav.Win]::GetConsoleWindow()
$classe = New-Object Text.StringBuilder 64
[void][SafeNav.Win]::GetClassName($console, $classe, 64)
if ($console -ne [IntPtr]::Zero -and $classe.ToString() -ne 'ConsoleWindowClass' -and -not $env:SAFENAV_REABERTO -and (Test-Path $Conhost)) {
  $env:SAFENAV_REABERTO = '1'   # evita reabrir de novo
  Start-Process $Conhost -ArgumentList "`"$PSHOME\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
  exit 0
}
[void][SafeNav.Win]::ShowWindow($console, 0)
[void][SafeNav.Win]::SetProcessDPIAware()   # texto nítido em tela de alta resolução
[void][SafeNav.Win]::SetCurrentProcessExplicitAppUserModelID('SafeNav')   # ícone próprio na barra de tarefas
[Windows.Forms.Application]::EnableVisualStyles()

# Tamanhos seguem a escala da tela
$g = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $Escala = $g.DpiX / 96; $g.Dispose()
function px($n) { [int]($n * $Escala) }

# Só uma janela do SafeNav por vez
$primeira = $false
$Mutex = New-Object Threading.Mutex($true, 'Local\SafeNav', [ref]$primeira)
if (-not $primeira) { [void](Mensagem 'SafeNav is already open.' 'O SafeNav já está aberto.' 'SafeNav ya está abierto.'); exit }

# ===== 4. Downloads da primeira vez ==========================================

# Tela de carregamento
$Aviso = New-Object Windows.Forms.Form
$Aviso.FormBorderStyle = 'None'; $Aviso.StartPosition = 'CenterScreen'; $Aviso.BackColor = $Fundo
$Aviso.Size = New-Object Drawing.Size((px 420), (px 110)); $Aviso.Text = 'SafeNav'
$AvisoTxt = New-Object Windows.Forms.Label
$AvisoTxt.Dock = 'Fill'; $AvisoTxt.TextAlign = 'MiddleCenter'; $AvisoTxt.ForeColor = $Claro
$AvisoTxt.Font = New-Object Drawing.Font('Segoe UI', 11)
$Aviso.Controls.Add($AvisoTxt)

function Status($texto) {
  if (-not $Aviso.Visible) { $Aviso.Show() }
  $AvisoTxt.Text = $texto
  $Aviso.Refresh()
}

function Baixar($url, $arquivo) {
  $web = New-Object Net.WebClient
  $web.Headers['User-Agent'] = 'SafeNav'
  $web.DownloadFile($url, $arquivo)
}

try {
  New-Item -ItemType Directory -Force $Pasta, $PastaListas | Out-Null
  Remove-Item "$env:TEMP\SafeNav-*" -Recurse -Force -ErrorAction SilentlyContinue   # sobra de sessão que caiu
  Remove-Item "$Pasta\webview2", "$Pasta\*.txt", "$Pasta\SafeNav.ico" -Recurse -Force -ErrorAction SilentlyContinue   # sobras de versões antigas

  # DLLs do WebView2: pacote oficial da Microsoft no nuget.org, com o hash conferido
  if (-not (Test-Path "$Lib\Microsoft.Web.WebView2.WinForms.dll")) {
    Status (Frase 'Downloading WebView2 (Microsoft)...' 'Baixando o WebView2 (Microsoft)...' 'Descargando WebView2 (Microsoft)...')
    $zip = "$Pasta\webview2.zip"
    Baixar "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/$SdkVersao/microsoft.web.webview2.$SdkVersao.nupkg" $zip
    $hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($zip))) -replace '-', ''
    if ($hash -ne $SdkHash) { Remove-Item $zip; throw 'The downloaded file failed the hash check. Nothing was used.' }
    $tmp = "$Pasta\webview2-tmp"
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue   # sobra de uma tentativa que falhou
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $tmp)
    New-Item -ItemType Directory -Force $Lib | Out-Null
    Copy-Item "$tmp\lib\$SdkNet\Microsoft.Web.WebView2.Core.dll", "$tmp\lib\$SdkNet\Microsoft.Web.WebView2.WinForms.dll" $Lib
    foreach ($a in 'x64', 'x86', 'arm64') {
      New-Item -ItemType Directory -Force "$Lib\$a" | Out-Null
      Copy-Item "$tmp\runtimes\win-$a\native\WebView2Loader.dll" "$Lib\$a"
    }
    Remove-Item $zip, $tmp -Recurse -Force
    Get-ChildItem $Pasta -Filter 'webview2-*' | Where-Object { $_.FullName -ne $Lib } |   # versão antiga
      Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  }

  # Listas de bloqueio: atualiza a cada 3 dias. Se uma não baixar, fica a cópia anterior.
  foreach ($nome in $Listas) {
    $arquivo = "$PastaListas\$nome.txt"
    if ((Test-Path $arquivo) -and (Get-Item $arquivo).LastWriteTime -gt (Get-Date).AddDays(-3)) { continue }
    Status (Frase 'Updating the block list...' 'Atualizando a lista de bloqueio...' 'Actualizando la lista de bloqueo...')
    try {
      Baixar ($ListaUrl -f $nome) "$PastaListas\lista.tmp"
      if ([IO.File]::ReadAllLines("$PastaListas\lista.tmp").Count -gt 1000) { Move-Item "$PastaListas\lista.tmp" $arquivo -Force }
    } catch {}
  }
  Remove-Item "$PastaListas\lista.tmp" -ErrorAction SilentlyContinue
} catch {
  $Aviso.Close()
  [void](Mensagem 'Could not set up SafeNav.' 'Não foi possível preparar o SafeNav.' 'No se pudo preparar SafeNav.' -Detalhe $_.Exception.Message)
  exit 1
}
$Aviso.Close()

# Carrega as DLLs do WebView2 para o tipo de processador
$Arq = @{ 'ARM64' = 'arm64'; 'x86' = 'x86' }[$env:PROCESSOR_ARCHITECTURE]; if (-not $Arq) { $Arq = 'x64' }
Add-Type -Path "$Lib\Microsoft.Web.WebView2.Core.dll"
Add-Type -Path "$Lib\Microsoft.Web.WebView2.WinForms.dll"
[Microsoft.Web.WebView2.Core.CoreWebView2Environment]::SetLoaderDllFolderPath("$Lib\$Arq")

# O motor já vem no Windows 10/11. Se faltar, pergunta e instala o oficial, com a janela visível.
function Tem-Motor {
  try { [void][Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString(); $true } catch { $false }
}
if (-not (Tem-Motor)) {
  if (-not (Mensagem 'The browser engine (Microsoft WebView2, free) is missing. Install it now?' `
                    'Falta o motor do navegador (Microsoft WebView2, grátis). Instalar agora?' `
                    'Falta el motor del navegador (Microsoft WebView2, gratuito). ¿Instalarlo ahora?' -Pergunta)) { exit }
  try {
    $exe = "$Pasta\MicrosoftEdgeWebview2Setup.exe"
    Baixar 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' $exe
    $assinatura = Get-AuthenticodeSignature $exe
    if ($assinatura.Status -ne 'Valid' -or $assinatura.SignerCertificate.Subject -notmatch 'Microsoft') {
      throw 'The installer is not signed by Microsoft.'
    }
    Start-Process $exe -ArgumentList '/install' -Wait
    Remove-Item $exe -ErrorAction SilentlyContinue
  } catch {
    [void](Mensagem 'Could not install the engine.' 'Não foi possível instalar o motor.' 'No se pudo instalar el motor.' -Detalhe $_.Exception.Message)
  }
  if (-not (Tem-Motor)) {
    [void](Mensagem 'The engine was not installed. Opening the Microsoft page.' `
                    'O motor não foi instalado. Abrindo a página da Microsoft.' `
                    'El motor no se instaló. Abriendo la página de Microsoft.')
    Start-Process 'https://developer.microsoft.com/microsoft-edge/webview2/'
    exit
  }
}

# ===== 5. Ícone e atalho =====================================================

# O ícone é desenhado aqui mesmo: quadrado escuro com a diagonal vermelha
function Desenhar-Icone([int]$t) {
  $bmp = New-Object Drawing.Bitmap($t, $t)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'
  $k = $t / 256.0; $d = [float](104 * $k); $f = [float]($t - 1)
  $borda = New-Object Drawing.Drawing2D.GraphicsPath   # quadrado de cantos redondos
  $borda.AddArc([float]0, [float]0, $d, $d, [float]180, [float]90)
  $borda.AddArc($f - $d, [float]0, $d, $d, [float]270, [float]90)
  $borda.AddArc($f - $d, $f - $d, $d, $d, [float]0, [float]90)
  $borda.AddArc([float]0, $f - $d, $d, $d, [float]90, [float]90)
  $borda.CloseFigure()
  $g.FillPath((New-Object Drawing.SolidBrush $Fundo), $borda)
  $g.SetClip($borda)
  $g.FillPolygon((New-Object Drawing.SolidBrush $Verm), [Drawing.PointF[]]@(
    (New-Object Drawing.PointF((66 * $k), (270 * $k))), (New-Object Drawing.PointF((150 * $k), (-14 * $k))),
    (New-Object Drawing.PointF((200 * $k), (-14 * $k))), (New-Object Drawing.PointF((116 * $k), (270 * $k)))))
  $g.Dispose()
  $bmp
}

# Arquivo .ico: cabeçalho + imagens PNG
function Salvar-Icone($arquivo) {
  $imagens = foreach ($t in 16, 32, 48, 256) {
    $ms = New-Object IO.MemoryStream
    (Desenhar-Icone $t).Save($ms, [Drawing.Imaging.ImageFormat]::Png)
    , @($t, $ms.ToArray())
  }
  $w = New-Object IO.BinaryWriter([IO.File]::Create($arquivo))
  $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$imagens.Count)
  $pos = 6 + 16 * $imagens.Count
  foreach ($i in $imagens) {
    $lado = [byte]($i[0] % 256)   # 0 = 256 px
    $w.Write($lado); $w.Write($lado); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$i[1].Length); $w.Write([uint32]$pos)
    $pos += $i[1].Length
  }
  foreach ($i in $imagens) { $w.Write([byte[]]$i[1]) }
  $w.Close()
}

# Atalho "SafeNav" ao lado deste arquivo. É refeito a cada abertura, caso você mude a pasta de lugar.
try {
  if (-not (Test-Path "$Pasta\icone.ico")) { Salvar-Icone "$Pasta\icone.ico" }
  $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $PSScriptRoot 'SafeNav.lnk'))
  # Bypass só para este processo, igual ao "Executar com o PowerShell" do Windows
  $comando = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
  if ([Environment]::OSVersion.Version.Major -ge 10) {
    # Pelo console clássico, que fica escondido
    $lnk.TargetPath = $Conhost; $lnk.Arguments = "`"$PSHOME\powershell.exe`" $comando"
  } else {
    $lnk.TargetPath = "$PSHOME\powershell.exe"; $lnk.Arguments = $comando
  }
  $lnk.WorkingDirectory = $PSScriptRoot
  $lnk.IconLocation = "$Pasta\icone.ico"
  $lnk.Description = 'SafeNav - so o video'
  $lnk.Save()
} catch {}   # sem atalho o SafeNav funciona igual

# ===== 6. Lista de bloqueio ==================================================

$Bloqueio   = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$Permitidos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($nome in $Listas) {   # comentários (#...) entram junto, mas nunca batem com um domínio
  if (Test-Path "$PastaListas\$nome.txt") { $Bloqueio.UnionWith([string[]][IO.File]::ReadAllLines("$PastaListas\$nome.txt")) }
}
foreach ($d in ($Base -split ' ') + $BLOQUEAR) { [void]$Bloqueio.Add($d) }
foreach ($d in ($BasePermitidos -split ' ') + $PERMITIR) { [void]$Permitidos.Add($d) }
if ($Bloqueio.Count -lt 1000) {
  [void](Mensagem 'The block list did not download. SafeNav will use basic blocking and try again next time.' `
                  'A lista de bloqueio não baixou. O SafeNav usa o bloqueio básico e tenta de novo na próxima vez.' `
                  'La lista de bloqueo no se descargó. SafeNav usará el bloqueo básico y lo intentará de nuevo la próxima vez.')
}
$Digitados = New-Object 'System.Collections.Generic.HashSet[string]'   # você digitou o endereço: nunca é bloqueado
$Visitados = New-Object 'System.Collections.Generic.HashSet[string]'   # abertos nesta sessão (para o Voltar)
$Clicados  = New-Object 'System.Collections.Generic.HashSet[string]'   # links de verdade que você clicou
$Senha     = [Guid]::NewGuid().ToString('N')   # prova que a mensagem veio da proteção, e não do site

# Buscadores da tela inicial. A troca vale até fechar: nada é gravado.
$Buscas = [ordered]@{
  'DuckDuckGo' = 'https://duckduckgo.com/?kae=d&k1=-1&q='
  'Google'     = 'https://www.google.com/search?q='
  'Bing'       = 'https://www.bing.com/search?q='
  'Brave'      = 'https://search.brave.com/search?q='
}
$Busca = 'DuckDuckGo'
$SitesBusca = 'duckduckgo.com', 'google.com', 'bing.com', 'brave.com'   # resultado de busca pode redirecionar

# "player.site.com.br" -> "site.com.br". $Nivel2 são os finais de duas partes (com.br, co.uk...).
$Nivel2 = 'com|co|net|org|gov|gob|edu|ac|mil|jus|leg|or|ne|go|art|blog|tv|eco|app|dev|ind|inf|nom|adv|eng|med|pro|srv|tur|me|ltd|plc|web'
function Site-De($h) {
  $p = $h.Split('.')
  $n = if ($p.Count -ge 3 -and $p[-1].Length -eq 2 -and $p[-2] -match "^($Nivel2)$") { 3 } else { 2 }
  return ($p | Select-Object -Last $n) -join '.'
}

function Host-De($url) {
  $u = $null
  if ([Uri]::TryCreate($url, 'Absolute', [ref]$u)) { return $u.Host.ToLower() }
  return ''
}

# Confere o domínio e os de cima dele: a.b.anuncio.com -> b.anuncio.com -> anuncio.com.
# O mais específico ganha.
function Bloqueado($h) {
  if (-not $h -or $Digitados.Contains((Site-De $h))) { return $false }
  while ($h.Contains('.')) {
    if ($Permitidos.Contains($h)) { return $false }
    if ($Bloqueio.Contains($h)) { return $true }
    $h = $h.Substring($h.IndexOf('.') + 1)
  }
  return $false
}

# ===== 7. Tela inicial =======================================================

$Inicio = @'
<!DOCTYPE html><html lang="__LANG__"><head><meta charset="utf-8"><title>SafeNav</title><style>
*{box-sizing:border-box;margin:0;padding:0}
html,body{height:100%;overflow:hidden}
body{background:#090D12;color:#F4F2EE;font-family:"Segoe UI Variable Display","Segoe UI",system-ui,sans-serif;font-weight:600}
.facho{position:fixed;top:-40vh;left:58vw;width:15vw;height:190vh;transform:rotate(28deg);transform-origin:top left;filter:blur(18px);
  background:linear-gradient(90deg,rgba(229,53,43,0),rgba(229,53,43,.55) 30%,rgba(229,53,43,.95) 50%,rgba(229,53,43,.55) 70%,rgba(229,53,43,0))}
.queda{position:fixed;inset:0;background:linear-gradient(180deg,rgba(9,13,18,0) 35%,rgba(9,13,18,.85))}
main{position:relative;height:100%;padding:4vw 5vw;display:flex;flex-direction:column}
h1{font-size:clamp(56px,9vw,148px);font-weight:700;line-height:.98;letter-spacing:-.035em}
h1 b{color:#E5352B}
h2{margin-top:18px;font-size:clamp(22px,2.4vw,38px);font-weight:600;line-height:1.15;letter-spacing:-.01em}
p{margin-top:10px;max-width:34em;font-size:clamp(15px,1.25vw,19px);font-weight:500;color:#8C9AA6}
h1,h2,p,label,footer{user-select:none;cursor:default}
form{margin:auto 0 7vh;width:min(640px,52vw)}
label{display:block;font-size:13px;color:#6E7F8D;margin-bottom:10px}
.campo{display:flex;align-items:center;height:58px;background:#121820;border-bottom:2px solid #1E2731}
.campo:focus-within{border-bottom-color:#E5352B}
.campo i{width:5px;height:24px;margin:0 14px 0 18px;background:#E5352B;transform:skewX(-24deg)}
input{flex:1;height:100%;background:none;border:0;outline:0;color:#F4F2EE;font:600 19px "Segoe UI",sans-serif}
footer{font-size:12px;color:#6E7F8D}
.topo{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:10px}
.topo label{margin:0}
select{height:30px;padding:0 10px;background:#121820;color:#F4F2EE;border:1px solid #1E2731;border-radius:2px;font:600 13px "Segoe UI",sans-serif;cursor:pointer;outline:0}
select:focus{border-color:#E5352B}
</style></head><body>
<div class="facho"></div><div class="queda"></div>
<main>
  <h1>SafeNav<b>.</b></h1>
  <h2>__TITULO__</h2>
  <p>__TEXTO__</p>
  <form id="f" autocomplete="off">
    <div class="topo">
      <label for="q">__CAMPO__</label>
      <select id="b" title="__BUSCADOR__"><option>DuckDuckGo</option><option>Google</option><option>Bing</option><option>Brave</option></select>
    </div>
    <div class="campo"><i></i><input id="q" autofocus spellcheck="false"></div>
  </form>
  <footer>__RODAPE__</footer>
</main>
<script>
// A tela só avisa o app. Quem monta o endereço é o Ir-Para.
var b = document.getElementById('b');
b.value = '__BUSCA__';
b.onchange = function () { chrome.webview.postMessage('busca:' + b.value); document.getElementById('q').focus(); };
document.getElementById('f').onsubmit = function (e) {
  e.preventDefault();
  var t = document.getElementById('q').value.trim();
  if (t) chrome.webview.postMessage('ir:' + t);
};
</script></body></html>
'@
# Textos no idioma do Windows
$Inicio = $Inicio.Replace('__LANG__', (Frase 'en' 'pt-BR' 'es')).
  Replace('__TITULO__', (Frase 'Watch videos without ads.' 'Veja vídeos sem anúncios.' 'Mira videos sin anuncios.')).
  Replace('__TEXTO__', (Frase "No pop-ups, no betting sites, no downloads, no history. Close it and it's gone." `
                              'Sem pop-up, sem casa de aposta, sem download e sem histórico. Fechou, sumiu.' `
                              'Sin pop-ups, sin casas de apuestas, sin descargas y sin historial. Lo cierras y desaparece.')).
  Replace('__CAMPO__', (Frase 'Search or type an address' 'Pesquisar ou digitar endereço' 'Buscar o escribir una dirección')).
  Replace('__BUSCADOR__', (Frase 'Search engine' 'Buscador' 'Buscador')).
  Replace('__RODAPE__', (Frase 'Free and open source &nbsp;/&nbsp; Nothing is saved on your PC' `
                               'Grátis e código aberto &nbsp;/&nbsp; Nada fica salvo no seu PC' `
                               'Gratis y de código abierto &nbsp;/&nbsp; Nada se guarda en tu PC'))

# ===== 8. Proteção dentro da página ==========================================

# JavaScript que roda em toda página e iframe, antes do código do site.
$Protecao = @'
(function () {
  'use strict';   // impede o site de ler este código (e a senha) por funcao.caller
  if (window.__safenav) return;
  window.__safenav = true;

  // Cópias das funções do navegador, guardadas antes que o site possa trocá-las
  var chamar = Reflect.apply, acharPai = Element.prototype.closest;
  var caminho = Event.prototype.composedPath, segurar = Event.prototype.preventDefault, parar = Event.prototype.stopImmediatePropagation;
  var lerHref = Object.getOwnPropertyDescriptor(HTMLAnchorElement.prototype, 'href').get;
  var lerTipo = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'type').get;

  // Mesma regra do Site-De
  function siteDe(h) {
    var p = h.split('.');
    return p.slice(p.length >= 3 && p[p.length - 1].length === 2 && /^(__NIVEL2__)$/.test(p[p.length - 2]) ? -3 : -2).join('.');
  }
  var meuSite = siteDe(location.hostname);
  var ehYouTube = /(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname);

  // ----- Privacidade -----------------------------------------------------------

  // Notificação: sempre negada
  try {
    Object.defineProperty(Notification, 'permission', { get: function () { return 'denied'; } });
    Notification.requestPermission = function () { return Promise.resolve('denied'); };
  } catch (e) {}

  // Pede para não rastrear
  try {
    Object.defineProperty(Navigator.prototype, 'doNotTrack', { get: function () { return '1'; } });
    Object.defineProperty(Navigator.prototype, 'globalPrivacyControl', { get: function () { return true; } });
  } catch (e) {}

  // ----- Pop-up e banner -------------------------------------------------------

  // Some no instante em que o site cria ou mostra:
  //  - janela flutuante com botão de fechar
  //  - fundo escuro e vazio que cobre a tela
  //  - camada fixa com iframe ou link de outro site, e link invisível por cima do vídeo
  // O player e o captcha ficam.
  var confiaveis = /(^|\.)(cloudflare\.com|hcaptcha\.com|recaptcha\.net|google\.com|gstatic\.com)$/;
  var fecharTexto = /^(x|\u00d7|\u2715|\u2716|\u2a2f|fechar|close|pular|skip|skip ad|fechar an\u00fancio)$/i;
  function deFora(url) {
    try {
      var h = new URL(url, location.href).hostname;
      return !!h && siteDe(h) !== meuSite && !confiaveis.test(h);
    } catch (e) { return false; }
  }
  function ehFechar(x) {
    var t = (x.textContent || '').trim();
    var nome = (x.getAttribute('class') || '') + ' ' + (x.id || '') + ' ' + (x.getAttribute('aria-label') || '');
    return (t.length <= 12 && fecharTexto.test(t)) || /(?<!en)close(?!d|st|ness)|fechar|dismiss/i.test(nome);
  }
  function temFechar(el) {
    var itens = el.querySelectorAll('button, a, span, div, i, svg, img');
    for (var i = 0; i < itens.length && i < 80; i++) { if (ehFechar(itens[i])) return true; }
    return false;
  }
  // Janela do próprio site (escolher servidor, controles do player): sem link de fora.
  // Se for fixa na tela, também precisa ter vários botões e nenhuma imagem.
  function ehDoSite(el, fixo) {
    var fora = el.querySelectorAll('a[href], iframe');
    for (var i = 0; i < fora.length; i++) { if (deFora(fora[i].href || fora[i].src)) return false; }
    if (!fixo) return true;
    return !el.querySelector('img, picture, video, canvas') && el.querySelectorAll('button, select, [role=button], [role=slider], [role=tab]').length >= 3;
  }
  // Player que abre por cima da página: aceita tela cheia ou apareceu logo depois do seu clique
  var ultimoClique = -9999;
  function quadroDePlayer(f) { return f.allowFullscreen || /fullscreen/.test(f.allow) || performance.now() - ultimoClique < 3000; }
  function temCaptcha(el) {
    var f = el.tagName === 'IFRAME' ? [el] : el.querySelectorAll('iframe');
    for (var i = 0; i < f.length; i++) { try { if (confiaveis.test(new URL(f[i].src, location.href).hostname)) return true; } catch (e) {} }
    return false;
  }
  // Vídeo mudo em loop é um "GIF", não o player
  function videoMudo(v) { return v.loop && v.muted; }
  // Banner solto na página: GIF, vídeo mudo ou imagem em tamanho de anúncio com link para outro site.
  // Devolve o que esconder.
  var tamanhos = /^(728x90|970x90|970x250|468x60|320x50|320x100|300x50|300x100|300x250|336x280|250x250|300x600|160x600|120x600)$/;
  function banner(x) {
    if (x.tagName === 'IFRAME') {   // player aceita tela cheia, anúncio não
      return tamanhos.test(x.offsetWidth + 'x' + x.offsetHeight) && !x.allowFullscreen && !/fullscreen/.test(x.allow) && deFora(x.src) ? x : null;
    }
    var a = x.closest('a[href]');
    if (!a || !deFora(a.href)) return null;
    if (x.tagName === 'VIDEO') return x.muted ? a : null;
    var gif = /\.gif($|[?#])/i.test(x.currentSrc || x.src) && x.offsetWidth >= 120 && x.offsetHeight >= 40;
    return gif || tamanhos.test(x.naturalWidth + 'x' + x.naturalHeight) ? a : null;
  }
  function temPlayer(el) {
    var vs = el.tagName === 'VIDEO' ? [el] : el.querySelectorAll('video');
    for (var i = 0; i < vs.length; i++) { if (!videoMudo(vs[i])) return true; }
    return false;
  }
  // Menu, cabeçalho ou busca do site nunca é anúncio
  function temNavegacao(el) {
    if (/^(NAV|FORM|HEADER)$/.test(el.tagName) || el.querySelector('nav, form, input, [role=navigation], [role=menu]')) return true;
    var links = el.querySelectorAll('a[href]'), meus = 0;
    for (var i = 0; i < links.length; i++) { if (!deFora(links[i].href) && ++meus >= 3) return true; }
    return false;
  }
  var nomeAnuncio = /(^|[\s_-])(ad|ads|advert|advertisement|preroll|vast|sponsor|sponsored|publicidade|anuncio)([\s_-]|$)/i;
  function ehAnuncio(el) {
    if (el.nodeType !== 1 || el === document.body || el === document.documentElement || !el.querySelector) return false;
    var st = getComputedStyle(el);
    if (st.position !== 'fixed' && st.position !== 'absolute') return false;
    if (st.display === 'none' || st.visibility === 'hidden') return false;
    var r = el.getBoundingClientRect();
    var parte = (r.width * r.height) / (innerWidth * innerHeight);
    // Vídeo flutuante no canto: pequeno, com fechar e link para outro site
    if (st.position === 'fixed' && parte < 0.3 && el.querySelector('video') && temFechar(el) &&
      [].some.call(el.querySelectorAll('a[href]'), function (a) { return deFora(a.href); })) return true;
    if (temPlayer(el) || temCaptcha(el) || temNavegacao(el)) return false;
    var z = parseInt(st.zIndex, 10) || 0;
    if (el.tagName === 'A' && deFora(el.href) && (parte > 0.25 || +st.opacity < 0.1)) return true;
    if (parte > 0.01 && nomeAnuncio.test((el.getAttribute('class') || '') + ' ' + el.id)) return true;   // caixa de anúncio do player
    // Dentro de iframe para aqui: esconder caixas quebraria o menu de servidores e o vídeo
    if (window.top !== window || z < 10 || parte < 0.03) return false;
    if (temFechar(el)) return !ehDoSite(el, st.position === 'fixed');
    if (st.position !== 'fixed') return false;
    var f = el.tagName === 'IFRAME' ? el : el.querySelector('iframe');
    if (f && quadroDePlayer(f)) return false;
    if (parte > 0.5 && (el.innerText || '').trim().length < 3) return true;   // fundo vazio cobrindo a tela
    if (parte > 0.25) {
      var a = el.tagName === 'A' ? el : el.querySelector('a[href]');
      if ((f && deFora(f.src)) || (a && deFora(a.href))) return true;
    }
    return false;
  }
  // Esconde em vez de apagar: há sites que param se a caixa sumir do código
  function tirar(el) {
    var st = getComputedStyle(el), fixo = st.position === 'fixed';
    if (st.display === 'none') return;
    el.style.setProperty('display', 'none', 'important');
    // Pop-up costuma travar a rolagem: destrava
    if (fixo) [document.documentElement, document.body].forEach(function (x) {
      if (x && getComputedStyle(x).overflow === 'hidden') x.style.setProperty('overflow', 'auto', 'important');
    });
    try { chrome.webview.postMessage('contar'); } catch (e) {}
  }
  function verificar(el) {
    if (ehYouTube || !el.isConnected) return;   // o YouTube tem bloqueio próprio, abaixo
    if (ehAnuncio(el)) { tirar(el); return; }
    var itens = /^(VIDEO|IMG|IFRAME)$/.test(el.tagName) ? [el] : el.querySelectorAll('video, a[href] img, iframe');
    for (var i = 0; i < itens.length; i++) { var b = banner(itens[i]); if (b) tirar(b); }
  }
  // Confere de novo quando a imagem carrega (só aí se sabe o tamanho) e quando o vídeo começa
  function chegou(e) { if (/^(VIDEO|IMG|IFRAME)$/.test(e.target.tagName)) verificar(e.target); }
  document.addEventListener('play', chegou, true);
  document.addEventListener('load', chegou, true);
  // Achou um botão de fechar: sobe pelas caixas acima dele procurando o pop-up
  function subir(x) {
    if (ehYouTube) return;
    for (var n = 0; x && n < 8; n++, x = x.parentElement) { if (ehAnuncio(x)) { verificar(x); return; } }
  }
  function varrer() {
    if (!document.body) return;
    var todos = document.body.querySelectorAll('*');
    for (var i = 0; i < todos.length; i++) {
      var x = todos[i];
      if (x.offsetParent === null || x.tagName === 'A' || x.tagName === 'VIDEO') verificar(x);
      else if (x.childElementCount === 0 && ehFechar(x)) subir(x);
    }
  }
  new MutationObserver(function (lista) {
    for (var i = 0; i < lista.length; i++) {
      var m = lista[i];
      if (m.type === 'childList') {
        for (var j = 0; j < m.addedNodes.length; j++) {
          var n = m.addedNodes[j];
          if (n.nodeType === 1) { verificar(n); if (n.isConnected && ehFechar(n)) subir(n); }
          else if (n.nodeType === 3 && n.parentElement && ehFechar(n.parentElement)) subir(n.parentElement);   // o texto "x" chegou depois
        }
      }
      // Pop-up que estava escondido e apareceu
      else if (m.target.offsetParent === null || m.target.tagName === 'A' || m.target.tagName === 'IFRAME') verificar(m.target);
    }
  }).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['style', 'class', 'hidden'] });
  document.addEventListener('DOMContentLoaded', varrer);
  window.addEventListener('load', function () { varrer(); setTimeout(varrer, 1000); setTimeout(varrer, 3000); });

  // Desligados: WebRTC (mostra seu IP mesmo com VPN) e acesso a arquivos e pastas
  ['RTCPeerConnection', 'webkitRTCPeerConnection', 'showSaveFilePicker', 'showOpenFilePicker', 'showDirectoryPicker'].forEach(function (n) {
    try { Object.defineProperty(window, n, { value: undefined }); } catch (e) {}
  });

  // ----- YouTube ---------------------------------------------------------------

  // O anúncio vem do mesmo servidor do vídeo, então a lista não pega.
  // Aqui ele sai dos dados do player antes de serem lidos, como faz o uBlock Origin.
  if (ehYouTube) {
    var limpar = function (o) {
      if (o && typeof o === 'object') {
        ['adPlacements', 'playerAds', 'adSlots'].forEach(function (k) { delete o[k]; });
        if (o.playerResponse) limpar(o.playerResponse);
      }
      return o;
    };
    var parse = JSON.parse;
    JSON.parse = function () { return limpar(parse.apply(this, arguments)); };
    var json = Response.prototype.json;
    Response.prototype.json = function () { return json.apply(this, arguments).then(limpar); };
    var inicial;
    try {
      Object.defineProperty(window, 'ytInitialPlayerResponse', {
        configurable: true, get: function () { return inicial; }, set: function (v) { inicial = limpar(v); }
      });
    } catch (e) {}
    // Se algum passar: pula para o fim e clica em "Pular"
    setInterval(function () {
      var p = document.querySelector('.html5-video-player.ad-showing');
      if (!p) return;
      var v = p.querySelector('video');
      if (v && isFinite(v.duration)) v.currentTime = v.duration;
      var pular = p.querySelector('.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern');
      if (pular) pular.click();
    }, 250);
  }

  // ----- Anúncio em vídeo antes do filme ---------------------------------------

  // Os players buscam o anúncio num formato padrão (VAST). O endereço muda sempre e a lista não pega,
  // então aqui o player recebe a resposta "não há anúncio" e vai direto para o filme.
  var semAnuncio = '<VAST version="3.0"></VAST>', ultimoVast = '';
  function semVast(t) {
    if (typeof t !== 'string' || t === semAnuncio) return t;
    if (!/^\s*(<\?xml[^>]*>\s*)?(<!--[\s\S]*?-->\s*)*<(VAST|(vmap:)?VMAP)[\s>]/i.test(t.slice(0, 3000))) return t;
    if (t !== ultimoVast && app) app('contar');   // o player lê a mesma resposta várias vezes: conta uma só
    ultimoVast = t;
    return semAnuncio;
  }
  var lerXml = DOMParser.prototype.parseFromString;
  DOMParser.prototype.parseFromString = function (t, tipo) { return chamar(lerXml, this, [semVast(t), tipo]); };
  var lerResposta = Response.prototype.text;
  Response.prototype.text = function () { return chamar(lerResposta, this, []).then(semVast); };
  ['response', 'responseText', 'responseXML'].forEach(function (n) {
    var ler = Object.getOwnPropertyDescriptor(XMLHttpRequest.prototype, n).get;
    Object.defineProperty(XMLHttpRequest.prototype, n, { configurable: true, enumerable: true, get: function () {
      var r = chamar(ler, this, []);
      if (!(r instanceof Document)) return semVast(r);
      var texto = r.documentElement ? r.documentElement.outerHTML : '';
      return semVast(texto) === texto ? r : chamar(lerXml, new DOMParser(), [semAnuncio, 'text/xml']);
    } });
  });
  // Se algum passar: vídeo curto com "Anúncio" e "Pular" escritos por cima vai para o fim
  var textoAnuncio = /^(ad|ads|an[u\u00fa]ncio|publicidade?|publicidad|advertisement)\b.{0,15}$/i, textoPular = /^(skip|pular|saltar|omitir)\b.{0,20}$/i;
  function textoSobre(v, regra) {
    var r = v.getBoundingClientRect(), textos = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT), n;
    while ((n = textos.nextNode())) {
      if (n.data.length > 60 || !regra.test(n.data.trim())) continue;
      var c = n.parentElement.getBoundingClientRect();
      if (c.width && c.left >= r.left && c.right <= r.right && c.top >= r.top && c.bottom <= r.bottom) return n.parentElement;
    }
    return null;
  }
  if (!ehYouTube) setInterval(function () {
    var vs = document.getElementsByTagName('video');
    for (var i = 0; i < vs.length; i++) {
      var v = vs[i];
      if (v.paused || !(v.duration <= 180) || !textoSobre(v, textoAnuncio)) continue;
      var pular = textoSobre(v, textoPular);
      if (!pular) continue;
      v.currentTime = v.duration;
      pular.click();
      if (app) app('contar');
    }
  }, 500);

  // ----- Arquivos do PC --------------------------------------------------------

  // Sem imprimir, sem PDF e sem envio de arquivo
  window.print = function () {};
  // O clique abre a escolha de arquivo? Vale o campo de arquivo e o rótulo (label) dele.
  function abreArquivo(el) {
    try { if (chamar(lerTipo, el, []) === 'file') return true; } catch (e) {}   // não é <input>: vê se está num rótulo
    try { return chamar(lerTipo, chamar(acharPai, el, ['label']).control, []) === 'file'; } catch (e) { return false; }
  }
  [[HTMLElement.prototype, 'click'], [EventTarget.prototype, 'dispatchEvent']].forEach(function (par) {
    var original = par[0][par[1]];
    var novo = function (ev) { if ((ev && ev.type !== 'click') || !abreArquivo(this)) return chamar(original, this, arguments); };
    par[0][par[1]] = novo;   // o site não tem como chamar a original
  });
  function barrarArquivo(e) { if (abreArquivo(chamar(caminho, e, [])[0])) chamar(segurar, e, []); }
  var criarSombra = Element.prototype.attachShadow;   // dentro de componente fechado o clique só é visto lá dentro
  Element.prototype.attachShadow = function () {
    var raiz = chamar(criarSombra, this, arguments);
    raiz.addEventListener('click', barrarArquivo, true);
    return raiz;
  };
  try { HTMLInputElement.prototype.showPicker = function () {}; } catch (e) {}
  ['dragover', 'drop', 'paste'].forEach(function (n) {
    window.addEventListener(n, function (e) {
      var d = e.dataTransfer || e.clipboardData;
      if (d && d.types.indexOf('Files') >= 0) { chamar(segurar, e, []); chamar(parar, e, []); }
    }, true);
  });

  // ----- Links e janelas novas -------------------------------------------------

  // Só vai para outro site o link de verdade que você clicou. Quem navega é o app, com a senha da sessão,
  // e vale o endereço que o link tinha quando você apertou o botão: trocar durante o clique não adianta.
  // Link do próprio site que abriria outra janela abre aqui mesmo.
  var app = null, apertado = null, apertadoHref = '';
  try { app = chrome.webview.postMessage.bind(chrome.webview); } catch (e) {}   // guardado antes do site mexer
  function linkDe(e) { try { return chamar(acharPai, chamar(caminho, e, [])[0], ['a[href]']); } catch (x) { return null; } }
  function hrefDe(a) { try { return chamar(lerHref, a, []); } catch (x) { return ''; } }
  function outroSite(url) { return /^https?:/i.test(url) && siteDe(new URL(url).hostname) !== meuSite; }
  // O pop-up recebe uma janela de mentira e acha que abriu. Sem isso, a camada invisível que muitos sites
  // põem sobre o vídeo nunca sairia, e todo clique cairia nela.
  var abrirJanela = window.open;
  var falsa = new Proxy(function () {}, {
    get: function (t, nome) {
      if (nome === Symbol.toPrimitive) return function () { return 1; };   // o anúncio confere o tamanho da janela
      return nome === 'closed' ? false : (nome === 'then' || typeof nome === 'symbol') ? undefined : falsa;
    },
    set: function () { return true; }, apply: function () { return falsa; }
  });
  window.open = function (url) {
    try {
      var destino = new URL(url, location.href);
      if (url && /^https?:$/.test(destino.protocol) && siteDe(destino.hostname) === meuSite) return chamar(abrirJanela, window, arguments);
    } catch (e) {}
    if (app) app('contar');
    return falsa;
  };
  function apertar(e) {
    if (!e.isTrusted) return;
    ultimoClique = performance.now();
    apertado = linkDe(e); apertadoHref = apertado ? hrefDe(apertado) : '';
  }
  function clicar(e) {
    if (!e.isTrusted || e.button !== 0) return;
    var a = linkDe(e), agora = a ? hrefDe(a) : '';
    if (!agora) return;
    var antes = e.detail === 0 ? agora : (a === apertado ? apertadoHref : '');   // detail 0 = Enter no teclado
    var r = a.getBoundingClientRect();
    if (r.width * r.height > innerWidth * innerHeight * 0.4 || getComputedStyle(a).opacity === '0') return;   // o app barra se for para fora
    if (app && window.top === window && (outroSite(antes) || outroSite(agora))) {
      chamar(segurar, e, []); chamar(parar, e, []);
      if (antes) app('link:__SENHA__:' + antes);
      return;
    }
    if (a.target && !/^_(self|parent|top)$/i.test(a.target)) a.target = window.top === window ? '_self' : '_top';
  }
  // O document.write() do site desliga tudo: liga de novo (repetir não duplica)
  function vigiar() {
    window.addEventListener('pointerdown', apertar, true);
    window.addEventListener('click', barrarArquivo, true);
    window.addEventListener('click', clicar, true);
  }
  vigiar();
  new MutationObserver(vigiar).observe(document, { childList: true });

  // ----- Botão "Isolar vídeo" --------------------------------------------------

  // Botão que põe só o vídeo em tela cheia. O que o site pôs por cima fica para trás.
  var botao = null, alvo = null, timer = 0;
  function criarBotao() {
    botao = document.createElement('button');
    botao.textContent = '__ISOLAR__';
    botao.style.cssText = 'all:initial;position:fixed;z-index:2147483647;display:none;cursor:pointer;padding:8px 14px;' +
      'background:#090D12;color:#F4F2EE;font:600 13px "Segoe UI",sans-serif;border-left:4px solid #E5352B';
    botao.onclick = function (e) {
      e.stopPropagation();
      botao.style.display = 'none';
      alvo.controls = true;
      alvo.requestFullscreen();
    };
    document.documentElement.appendChild(botao);
  }
  window.addEventListener('pointermove', function (e) {
    var videos = document.getElementsByTagName('video');
    for (var i = 0; i < videos.length; i++) {
      var r = videos[i].getBoundingClientRect();
      if (r.width < 200 || videoMudo(videos[i])) continue;   // pequeno ou de anúncio: sem botão
      if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) continue;
      if (!botao) criarBotao();
      alvo = videos[i];
      botao.style.left = Math.max(4, r.right - 140) + 'px';
      botao.style.top = Math.max(4, r.top + 10) + 'px';
      botao.style.display = 'block';
      clearTimeout(timer);
      timer = setTimeout(function () { botao.style.display = 'none'; }, 2500);
      return;
    }
  }, true);
})();
'@

# ===== 9. Barra e janela =====================================================

$Form = New-Object Windows.Forms.Form
$Form.Text = 'SafeNav'
$Form.Icon = [Drawing.Icon]::FromHandle((Desenhar-Icone (px 48)).GetHicon())
$Form.BackColor = $Fundo
$Form.StartPosition = 'CenterScreen'
$Form.Size = New-Object Drawing.Size((px 1280), (px 800))
$Form.add_HandleCreated({
  $sim = 1; [void][SafeNav.Win]::DwmSetWindowAttribute($Form.Handle, 20, [ref]$sim, 4)   # barra de título escura
})

$Barra = New-Object Windows.Forms.Panel
$Barra.Dock = 'Top'; $Barra.Height = px 54; $Barra.BackColor = $Fundo
$Barra.Padding = New-Object Windows.Forms.Padding((px 12), (px 9), (px 12), (px 9))

# Logo: diagonal vermelha + "SafeNav."
$Logo = New-Object Windows.Forms.Panel
$Logo.Dock = 'Left'; $Logo.Width = px 132; $Logo.Cursor = 'Hand'
$FonteLogo = New-Object Drawing.Font('Segoe UI', 13, [Drawing.FontStyle]::Bold)
$Logo.add_Paint({
  param($s, $e)
  $h = $s.Height
  $e.Graphics.SmoothingMode = 'AntiAlias'
  $e.Graphics.FillPolygon((New-Object Drawing.SolidBrush $Verm), [Drawing.Point[]]@(
    (New-Object Drawing.Point((px 2), [int]($h * .8))), (New-Object Drawing.Point((px 10), [int]($h * .2))),
    (New-Object Drawing.Point((px 15), [int]($h * .2))), (New-Object Drawing.Point((px 7), [int]($h * .8)))))
  $y = [int](($h - $FonteLogo.Height) / 2)
  $w = [Windows.Forms.TextRenderer]::MeasureText('SafeNav', $FonteLogo).Width
  [Windows.Forms.TextRenderer]::DrawText($e.Graphics, 'SafeNav', $FonteLogo, (New-Object Drawing.Point((px 20), $y)), $Claro)
  [Windows.Forms.TextRenderer]::DrawText($e.Graphics, '.', $FonteLogo, (New-Object Drawing.Point(((px 20) + $w - (px 8)), $y)), $Verm)
})

function Botao-Barra($texto, $largura) {
  $b = New-Object Windows.Forms.Label
  $b.Dock = 'Left'; $b.Width = px $largura; $b.TextAlign = 'MiddleCenter'; $b.Cursor = 'Hand'
  $b.Font = New-Object Drawing.Font('Segoe UI Semibold', 10); $b.ForeColor = $Claro; $b.Text = $texto
  $b.add_MouseEnter({ $this.ForeColor = $Verm })
  $b.add_MouseLeave({ $this.ForeColor = $Claro })
  $b
}
$BtnVoltar = Botao-Barra (Frase 'Back' 'Voltar' 'Volver') 64
$BtnInicio = Botao-Barra (Frase 'Home' 'Início' 'Inicio') 70

# Campo de endereço, com linha vermelha quando está em foco
$Caixa = New-Object Windows.Forms.Panel
$Caixa.Dock = 'Fill'; $Caixa.BackColor = $Campo
$Txt = New-Object Windows.Forms.TextBox
$Txt.BorderStyle = 'None'; $Txt.BackColor = $Campo; $Txt.ForeColor = $Claro
$Txt.Font = New-Object Drawing.Font('Segoe UI', 11)
$Caixa.Controls.Add($Txt)
$Caixa.add_Resize({ $Txt.Left = px 14; $Txt.Width = $Caixa.Width - (px 28); $Txt.Top = [int](($Caixa.Height - $Txt.Height) / 2) })
$Caixa.add_Paint({
  param($s, $e)
  $cor = if ($Txt.Focused) { $Verm } else { $Linha }
  $e.Graphics.FillRectangle((New-Object Drawing.SolidBrush $cor), 0, $s.Height - (px 2), $s.Width, (px 2))
})
$Txt.add_GotFocus({ $Caixa.Invalidate() })
$Txt.add_LostFocus({ $Caixa.Invalidate() })

# Escudo: quantas coisas foram bloqueadas nesta página
$Bloqueados = 0
$Escudo = New-Object Windows.Forms.Panel
$Escudo.Dock = 'Right'; $Escudo.Width = px 150
$FonteEscudo = New-Object Drawing.Font('Segoe UI Semibold', 10)
$Escudo.add_Paint({
  param($s, $e)
  $g = $e.Graphics; $g.SmoothingMode = 'AntiAlias'
  $h = $s.Height; $x = px 16; $l = px 16; $y = [int](($h - (px 19)) / 2)
  $cor = if ($Bloqueados) { $Verm } else { $Linha }
  $g.FillPolygon((New-Object Drawing.SolidBrush $cor), [Drawing.Point[]]@(
    (New-Object Drawing.Point($x, $y)), (New-Object Drawing.Point(($x + $l), $y)),
    (New-Object Drawing.Point(($x + $l), ($y + (px 9)))), (New-Object Drawing.Point(($x + $l / 2), ($y + (px 19)))),
    (New-Object Drawing.Point($x, ($y + (px 9))))))
  $texto = "$Bloqueados " + $(if ($Bloqueados -eq 1) { Frase 'blocked' 'bloqueado' 'bloqueado' } else { Frase 'blocked' 'bloqueados' 'bloqueados' })
  [Windows.Forms.TextRenderer]::DrawText($g, $texto, $FonteEscudo, (New-Object Drawing.Point(($x + $l + (px 9)), [int](($h - $FonteEscudo.Height) / 2))), $Claro)
})
# Passar o mouse no escudo mostra os últimos sites barrados
$Barrados = New-Object Collections.ArrayList
$DicaEscudo = New-Object Windows.Forms.ToolTip
$DicaEscudo.AutoPopDelay = 30000
$Escudo.add_MouseEnter({
  $titulo = Frase 'Blocked on this page:' 'Bloqueados nesta página:' 'Bloqueados en esta página:'
  $DicaEscudo.SetToolTip($Escudo, (@($titulo) + @($Barrados | Select-Object -Last 15)) -join "`n")
})
function Contar($site) {
  $script:Bloqueados++; $Escudo.Invalidate()
  if ($site -and -not $Barrados.Contains($site)) { [void]$Barrados.Add($site) }
}

# Aviso de VPN: só mostra se há uma conectada. Não liga, não desliga e não instala.
# Ela aparece como placa de rede ligada, do tipo PPP (VPN do Windows) ou com nome conhecido.
$NomesVpn = 'VPN|WireGuard|Wintun|TAP-|OpenVPN|WARP|NordLynx|Proton|Mullvad|Surfshark|ExpressVPN|Windscribe|TunnelBear|AnyConnect|Fortinet|GlobalProtect'
function Vpn-Ligada {
  foreach ($placa in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
    if ($placa.OperationalStatus -ne 'Up') { continue }
    if ($placa.NetworkInterfaceType -eq 'Ppp' -or "$($placa.Name) $($placa.Description)" -match $NomesVpn) { return $true }
  }
  return $false
}
$Vpn = New-Object Windows.Forms.Label
$Vpn.Dock = 'Right'; $Vpn.Width = px 130; $Vpn.TextAlign = 'MiddleCenter'
$Vpn.Font = New-Object Drawing.Font('Segoe UI Semibold', 9.5)
function Mostrar-Vpn {
  $ligada = Vpn-Ligada
  $Vpn.Text = if ($ligada) { Frase 'VPN connected' 'VPN conectada' 'VPN conectada' } else { Frase 'No VPN' 'Sem VPN' 'Sin VPN' }
  $Vpn.ForeColor = if ($ligada) { $Claro } else { (Cor '#6E7F8D') }
}
Mostrar-Vpn
$VpnTimer = New-Object Windows.Forms.Timer   # confere a cada 5 segundos
$VpnTimer.Interval = 5000
$VpnTimer.add_Tick({ Mostrar-Vpn })
$VpnTimer.Start()

# Respiro entre os itens da barra
function Espaco($lado, $largura) { New-Object Windows.Forms.Panel -Property @{ Dock = $lado; Width = (px $largura) } }

# O último adicionado fica mais na borda
$Barra.Controls.AddRange(@($Caixa, (Espaco 'Right' 6), $Escudo, (Espaco 'Right' 8), $Vpn, (Espaco 'Left' 10), $BtnInicio, $BtnVoltar, $Logo))

$Web = New-Object Microsoft.Web.WebView2.WinForms.WebView2
$Web.Dock = 'Fill'
$Web.DefaultBackgroundColor = $Fundo
$Form.Controls.AddRange(@($Web, $Barra))

# ===== 10. Navegação =========================================================

$Pronto   = $false   # só navega depois que as proteções estão ligadas
$Pendente = ''   # o que foi digitado antes disso
$Proximo  = ''   # endereço esperando a limpeza terminar
$Limpeza  = $null   # tarefa da limpeza
$Desde    = Get-Date # quando ela comecou
$JaLimpo  = $false   # a próxima navegação já foi precedida de limpeza

function Ir-Inicio {
  if (-not $Pronto) { return }
  $Relogio.Stop()
  $Web.CoreWebView2.NavigateToString($Inicio.Replace('__BUSCA__', $Busca)); $Txt.Text = ''
}

# Abre um endereço. Se for outro site, antes apaga cookies e cache e espera terminar:
# com o site já carregando, apagaria os cookies que ele acabou de criar.
function Abrir($url) {
  $script:Proximo = $url
  $core = $Web.CoreWebView2
  $script:Limpeza = if ((Site-De (Host-De $url)) -ne (Site-De (Host-De $core.Source))) { $core.Profile.ClearBrowsingDataAsync() } else { $null }
  $script:Desde = Get-Date
  $Relogio.Start()
}
$Relogio = New-Object Windows.Forms.Timer
$Relogio.Interval = 15
$Relogio.add_Tick({
  if ($Limpeza -and -not $Limpeza.IsCompleted -and ((Get-Date) - $Desde).TotalSeconds -lt 3) { return }
  $Relogio.Stop()
  $script:JaLimpo = [bool]$Limpeza
  try { $Web.CoreWebView2.Navigate($Proximo) } catch { $script:JaLimpo = $false }   # endereço que o motor recusa: fica onde está
})

# Segundo clique para o mesmo site, entre meio segundo e 10 segundos depois do primeiro
$BarradoSite = ''; $BarradoEm = Get-Date
function Insistiu($h) {
  $agora = Get-Date; $passou = ($agora - $BarradoEm).TotalSeconds; $mesmo = (Site-De $h) -eq $BarradoSite
  if ($mesmo -and $passou -lt 0.5) { return $false }   # o mesmo clique tentando de novo
  $script:BarradoSite = Site-De $h; $script:BarradoEm = $agora
  return ($mesmo -and $passou -le 10)
}

# Texto digitado -> endereço. O que não for endereço vira pesquisa.
function Endereco-De($t) {
  $u = $null
  if ($t -match '^https?://') { $url = $t }
  elseif ($t -match '^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?([/?#]\S*)?$') { $url = "http://$t" }
  elseif ($t -match '^[a-z0-9.-]+\.[a-z]{2,}(:\d+)?([/?#]\S*)?$') { $url = "https://$t" }
  if ($url -and [Uri]::TryCreate($url, 'Absolute', [ref]$u) -and $u.Host) { return $u.AbsoluteUri }
  return $Buscas[$Busca] + [Uri]::EscapeDataString($t)
}

function Ir-Para($t) {
  $t = $t.Trim()
  if (-not $Pronto) { $script:Pendente = $t; return }
  if (-not $t) { Ir-Inicio; return }
  $url = Endereco-De $t
  [void]$Digitados.Add((Site-De (Host-De $url)))
  Abrir $url
  [void]$Web.Focus()
}

function Recarregar { if ($Web.CoreWebView2.Source -match '^https?:') { $Web.CoreWebView2.Reload() } else { Ir-Inicio } }
function Voltar { if ($Pronto -and $Web.CoreWebView2.CanGoBack) { $Relogio.Stop(); $Web.CoreWebView2.GoBack() } }

# Atalhos: Alt+Setas, F5 ou Ctrl+R, zoom (Ctrl e + - 0) e Ctrl+L (endereço).
# Os do motor ficam desligados porque incluem salvar e imprimir.
$Atalhos = {
  param($s, $e)
  $tecla = "$(if ($e.Control) { 'Ctrl+' })$(if ($e.Alt) { 'Alt+' })$($e.KeyCode)"   # Shift não conta: em vários teclados o + precisa dele
  $acao = switch ($tecla) {
    'Alt+Left'  { { Voltar } }
    'Alt+Right' { { if ($Web.CoreWebView2.CanGoForward) { $Web.CoreWebView2.GoForward() } } }
    'Ctrl+L'    { { [void]$Txt.Focus(); $Txt.SelectAll() } }
    { $_ -in 'F5', 'Ctrl+R' }                   { { Recarregar } }
    { $_ -in 'Ctrl+Oemplus', 'Ctrl+Add' }       { { $Web.ZoomFactor = [Math]::Min(3.0, $Web.ZoomFactor + 0.1) } }
    { $_ -in 'Ctrl+OemMinus', 'Ctrl+Subtract' } { { $Web.ZoomFactor = [Math]::Max(0.3, $Web.ZoomFactor - 0.1) } }
    { $_ -in 'Ctrl+D0', 'Ctrl+NumPad0' }        { { $Web.ZoomFactor = 1 } }
  }
  if (-not $acao -or -not $Pronto) { return }
  $e.Handled = $true; $e.SuppressKeyPress = $true
  [void]$Form.BeginInvoke([Action]$acao)   # depois do evento: o motor fica parado enquanto ele roda
}
$Web.add_KeyDown($Atalhos)
$Txt.add_KeyDown($Atalhos)
$Txt.add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Enter') { $e.SuppressKeyPress = $true; Ir-Para $Txt.Text } })
$BtnVoltar.add_Click({ Voltar })
$BtnInicio.add_Click({ Ir-Inicio })
$Logo.add_Click({ Ir-Inicio })

# ===== 11. Ligar o motor e as proteções ======================================

# Espera uma tarefa do WebView2 sem travar a janela
function Esperar($tarefa) {
  while (-not $tarefa.IsCompleted) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
  if ($tarefa.IsFaulted) { throw $tarefa.Exception.GetBaseException() }
  if ($tarefa.GetType().IsGenericType) { return $tarefa.Result }
}

# Liga ou desliga a conferência da lista, só nos tipos de pedido que podem ser anúncio.
# 'All' inclui iframe de outro site, onde fica a maioria dos players. O motor antigo (Windows 7/8)
# não tem essa opção e confere só a página e os iframes do próprio site.
$TiposConferidos = 'Document', 'Script', 'Image', 'Media', 'XmlHttpRequest', 'Fetch', 'Ping', 'Other'
$ListaAtiva = $false
$ListaIframes = $SdkNet -eq 'net462'
function Lista-Ligada($ligar) {
  if ($ligar -eq $script:ListaAtiva) { return }
  $core = $Web.CoreWebView2
  foreach ($tipo in $TiposConferidos) {
    if ($ListaIframes) {
      try {
        if ($ligar) { $core.AddWebResourceRequestedFilter('*', $tipo, 'All') }
        else { $core.RemoveWebResourceRequestedFilter('*', $tipo, 'All') }
        continue
      } catch { $script:ListaIframes = $false }   # motor antigo
    }
    if ($ligar) { $core.AddWebResourceRequestedFilter('*', $tipo) } else { $core.RemoveWebResourceRequestedFilter('*', $tipo) }
  }
  $script:ListaAtiva = $ligar
}

function Iniciar {
  # Menos tráfego de fundo e WebRTC sem vazar IP
  $argumentos = '--disable-background-networking --disable-sync --no-pings --force-webrtc-ip-handling-policy=disable_non_proxied_udp'
  if ($PROXY) { $argumentos += " --proxy-server=$PROXY" }
  # O construtor muda de uma versão do WebView2 para outra e o New-Object pode escolher errado:
  # chama direto, tudo nulo. O 4º é a entrada automática com a conta do Windows: desligada.
  $ctor = [Microsoft.Web.WebView2.Core.CoreWebView2EnvironmentOptions].GetConstructors() |
    Sort-Object { $_.GetParameters().Count } | Select-Object -First 1
  $padroes = New-Object object[] $ctor.GetParameters().Count; $padroes[3] = $false
  $opcoes = $ctor.Invoke($padroes)
  $opcoes.AdditionalBrowserArguments = $argumentos
  $nulo = [NullString]::Value   # nulo de verdade: o PowerShell trocaria $null por ''
  $script:Ambiente = Esperar ([Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($nulo, $Sessao, $opcoes))
  $controle = $Ambiente.CreateCoreWebView2ControllerOptions()
  $controle.IsInPrivateModeEnabled = $true
  $null = Esperar ($Web.EnsureCoreWebView2Async($Ambiente, $controle))
  $core = $Web.CoreWebView2

  $core.Settings.AreDevToolsEnabled = $false
  $core.Settings.IsStatusBarEnabled = $false
  $core.Settings.IsPasswordAutosaveEnabled = $false
  $core.Settings.IsGeneralAutofillEnabled = $false
  $core.Settings.AreDefaultScriptDialogsEnabled = $false
  $core.Settings.AreBrowserAcceleratorKeysEnabled = $false   # sem Ctrl+S (salvar) e Ctrl+P (imprimir)
  $Web.AllowExternalDrop = $false   # arrastar arquivo para a página não envia nada
  $core.Profile.PreferredColorScheme = 'Dark'
  $codigo = $Protecao.Replace('__SENHA__', $Senha).Replace('__NIVEL2__', $Nivel2).
    Replace('__ISOLAR__', (Frase 'Isolate video' 'Isolar vídeo' 'Aislar video'))
  $null = Esperar ($core.AddScriptToExecuteOnDocumentCreatedAsync($codigo))

  # Anúncio e rastreador: cortados antes de carregar
  Lista-Ligada $true
  $core.add_WebResourceRequested({
    param($s, $e)
    $site = Host-De $e.Request.Uri
    if (Bloqueado $site) {
      $e.Response = $Ambiente.CreateWebResourceResponse($null, 403, 'Bloqueado', '')
      Contar $site
    } elseif ($e.ResourceContext -eq 'Document') {   # não rastreie
      $e.Request.Headers.SetHeader('DNT', '1')
      $e.Request.Headers.SetHeader('Sec-GPC', '1')
    }
  })

  # Nenhuma janela nova abre. Clique em algo do próprio site abre aqui mesmo.
  $core.add_NewWindowRequested({
    param($s, $e)
    $e.Handled = $true
    $atual = Host-De $s.Source
    $novo = Host-De $e.Uri
    if ($e.IsUserInitiated -and $atual -and $novo -and (Site-De $novo) -eq (Site-De $atual) -and -not (Bloqueado $novo)) {
      Abrir $e.Uri
    } else { Contar $novo }
  })

  # Só endereço web, fora da lista. Também barra o site que joga a aba para outro site: só passa o que você
  # digitou, link que você clicou, redirecionamento do servidor, saída de buscador ou site já visitado.
  $core.add_NavigationStarting({
    param($s, $e)
    $limpo = $JaLimpo; $script:JaLimpo = $false
    $novo = Host-De $e.Uri
    $atual = Host-De $s.Source
    $sozinho = -not $e.IsRedirected -and $atual -and $novo -and
               (Site-De $novo) -ne (Site-De $atual) -and $SitesBusca -notcontains (Site-De $atual) -and
               -not $Digitados.Contains((Site-De $novo)) -and -not $Clicados.Contains((Site-De $novo)) -and
               -not $Visitados.Contains((Site-De $novo))
    # Botão do site que leva para outro site: barra no primeiro clique e abre se você insistir
    if ($sozinho -and $e.IsUserInitiated -and (Insistiu $novo)) { $sozinho = $false; [void]$Clicados.Add((Site-De $novo)) }
    if ($e.Uri -notmatch '^(https?|about|data):' -or (Bloqueado $novo) -or $sozinho) { $e.Cancel = $true; Contar $novo; return }
    # No YouTube a lista fica desligada: quem tira o anúncio de lá é a proteção dentro da página
    Lista-Ligada ($novo -notmatch '(^|\.)youtube\.com$')
    # Trocou de site sem passar pelo Abrir (Voltar, tela inicial): limpa cookies e cache.
    # Redirecionamento não limpa: apagaria os cookies que o servidor criou no caminho.
    if (-not $limpo -and -not $e.IsRedirected -and (Site-De $novo) -ne (Site-De $atual)) { [void]$s.Profile.ClearBrowsingDataAsync() }
    $script:Bloqueados = 0; $Barrados.Clear(); $Escudo.Invalidate()   # página nova, contagem nova
  })

  # Nada de download
  $core.add_DownloadStarting({ param($s, $e) $e.Cancel = $true })

  # Notificação, câmera, microfone, localização...: negadas
  $core.add_PermissionRequested({ param($s, $e) $e.State = 'Deny' })

  # Alerta do site ("você ganhou um prêmio!") não aparece. Em "quer sair da página?", sai.
  $core.add_ScriptDialogOpening({ param($s, $e) if ($e.Kind -eq 'Beforeunload') { $e.Accept() } })

  # Botão direito sem "salvar como"
  $core.add_ContextMenuRequested({
    param($s, $e)
    $manter = 'back', 'forward', 'reload', 'cut', 'copy', 'paste', 'selectAll', 'copyLinkLocation'
    for ($i = $e.MenuItems.Count - 1; $i -ge 0; $i--) {
      if ($manter -notcontains $e.MenuItems[$i].Name) { $e.MenuItems.RemoveAt($i) }
    }
  })

  # Vídeo em tela cheia ocupa a janela inteira, sem a barra
  $core.add_ContainsFullScreenElementChanged({
    param($s, $e)
    if ($s.ContainsFullScreenElement) {
      $script:Antes = $Form.WindowState
      $Barra.Visible = $false; $Form.FormBorderStyle = 'None'; $Form.WindowState = 'Normal'; $Form.WindowState = 'Maximized'
    } else {
      $Form.FormBorderStyle = 'Sizable'; $Form.WindowState = $Antes; $Barra.Visible = $true
    }
  })

  # Mensagens para o app. De um site só valem "contar" e o link clicado com a senha da sessão;
  # busca e pesquisa só da tela inicial.
  $core.add_WebMessageReceived({
    param($s, $e)
    try { $m = $e.TryGetWebMessageAsString() } catch { return }   # não é texto: ignora
    if ($m -eq 'contar') { Contar; return }   # a proteção escondeu um anúncio
    if ($m.StartsWith("link:$($Senha):")) {   # link clicado
      $url = $m.Substring($Senha.Length + 6)
      if ($url -match '^https?://') { [void]$Clicados.Add((Site-De (Host-De $url))); Abrir $url }
      return
    }
    if ($e.Source -match '^https?:') { return }
    if ($m -match '^busca:(.+)$' -and $Buscas.Contains($matches[1])) { $script:Busca = $matches[1] }
    elseif ($m -match '^ir:(.+)$') { Ir-Para $matches[1] }
  })

  # Barra de endereço e título acompanham a página
  $core.add_SourceChanged({
    param($s, $e)
    $h = Host-De $s.Source; if ($h) { [void]$Visitados.Add((Site-De $h)) }
    if (-not $Txt.Focused) { $Txt.Text = if ($s.Source -match '^https?://') { $s.Source } else { '' } }
  })
  $core.add_DocumentTitleChanged({
    param($s, $e)
    $Form.Text = if ($s.Source -match '^https?://' -and $s.DocumentTitle) { "$($s.DocumentTitle) - SafeNav" } else { 'SafeNav' }
  })

  # O motor caiu: se foi só a página, volta para a tela inicial; se foi ele inteiro, avisa e fecha
  $core.add_ProcessFailed({
    param($s, $e)
    if ($e.ProcessFailedKind -eq 'RenderProcessExited') { [void]$Form.BeginInvoke([Action]{ Ir-Inicio }) }
    elseif ($e.ProcessFailedKind -eq 'BrowserProcessExited') {
      $script:Pronto = $false; $Relogio.Stop()
      [void]$Form.BeginInvoke([Action]{
        [void](Mensagem 'The browser engine stopped. Open SafeNav again.' `
                        'O motor do navegador parou. Abra o SafeNav de novo.' `
                        'El motor del navegador se detuvo. Abre SafeNav de nuevo.')
        $Form.Close()
      })
    }
  })

  $script:Pronto = $true
  if ($Pendente) { Ir-Para $Pendente } else { Ir-Inicio }
}

# ===== 12. Abrir e, no fim, limpar tudo ======================================

$Form.add_Shown({
  try { Iniciar }
  catch {
    [void](Mensagem 'SafeNav could not start.' 'O SafeNav não abriu.' 'SafeNav no pudo abrir.' -Detalhe $_.Exception.Message)
    $Form.Close()
  }
})
$Form.add_FormClosing({ $script:Pronto = $false; $Relogio.Stop(); $Web.Dispose() })

[Windows.Forms.Application]::Run($Form)

# Solta a trava antes da limpeza: dá para abrir de novo na hora
$Mutex.ReleaseMutex(); $Mutex.Close()

# Apaga tudo da sessão (o motor leva uns segundos para soltar os arquivos)
for ($i = 0; $i -lt 40 -and (Test-Path $Sessao); $i++) {
  Remove-Item $Sessao -Recurse -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 250
}
# O Windows guarda os sites visitados no cache de DNS: limpa
& "$env:SystemRoot\System32\ipconfig.exe" /flushdns | Out-Null
