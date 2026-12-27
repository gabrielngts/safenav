# SafeNav - navegador simples para ver video sem anuncio.
# Codigo aberto (licenca MIT): https://github.com/gabrielngts/safenav
#
# Como abrir: botao direito neste arquivo > "Executar com o PowerShell". Depois, use o atalho SafeNav que aparece ao lado.
# Funciona no Windows 7 SP1, 8, 8.1, 10 e 11 (no 7 e no 8 o motor da Microsoft para na versao 109).
#
# Tudo o que ele grava fica na pasta SafeNav-dados, ao lado deste arquivo:
#   - webview2-*\    DLLs oficiais do WebView2 (Microsoft, via nuget.org, hash conferido)
#   - bloqueio-*.txt lista de bloqueio (texto, HaGeZi no GitHub), atualizada a cada 3 dias
#   - SafeNav.ico    icone do atalho
# Historico, cookies e cache ficam numa pasta temporaria apagada ao fechar.
# Nada e instalado no Windows. Para remover: apague este arquivo, o atalho e a pasta SafeNav-dados.

# ============================== CONFIGURACAO ==============================
$PROXY    = ''    # VPN/proxy que voce ja usa. Ex.: Cloudflare WARP em modo proxy: 'socks5://127.0.0.1:40000'
$BLOQUEAR = @()   # dominios a mais para bloquear. Ex.: @('anuncio.com')
$PERMITIR = @()   # dominios que nunca bloqueia.   Ex.: @('meuplayer.com')
# ==========================================================================

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Emblema em pixel art (16 x 16): escudo vermelho com botao play. Desenhado aqui mesmo, sem arquivo de imagem.
# Cada letra e um pixel:  . vazio   L vermelho claro   M vermelho   D vermelho escuro   K fundo   W branco   G cinza
$Pixel = @(
  '................',
  '.LLLLLLLLLLLLLL.',
  '.LKKKKKKKKKKKKD.',
  '.LKKKKKKKKKKKKD.',
  '.LKKKKWWKKKKKKD.',
  '.LKKKKWWWKKKKKD.',
  '.LKKKKWWWWKKKKD.',
  '.LKKKKWWWWWKKKD.',
  '.LKKKKWWWWGKKKD.',
  '.LKKKKWWWGKKKKD.',
  '..LKKKWWGKKKKD..',
  '..MKKKWGKKKKKD..',
  '...MKKKKKKKKD...',
  '....MMKKKKDD....',
  '......DDDD......',
  '................'
)
$PixelCor = @{ L = '#FF6B5E'; M = '#E5352B'; D = '#A3231B'; K = '#161D26'; W = '#F4F2EE'; G = '#9AA3AD' }

# Desenha o emblema no tamanho pedido (multiplo de 16 fica mais nitido), pixel por pixel
function Desenhar-Icone([int]$t) {
  $base = New-Object Drawing.Bitmap(16, 16)
  for ($y = 0; $y -lt 16; $y++) { for ($x = 0; $x -lt 16; $x++) {
    $c = [string]$Pixel[$y][$x]
    if ($c -ne '.') { $base.SetPixel($x, $y, [Drawing.ColorTranslator]::FromHtml($PixelCor[$c])) }
  } }
  $bmp = New-Object Drawing.Bitmap($t, $t)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.InterpolationMode = 'NearestNeighbor'; $g.PixelOffsetMode = 'Half'
  $g.DrawImage($base, 0, 0, $t, $t)
  $g.Dispose(); $base.Dispose()
  $bmp
}

# Idioma do Windows: portugues, espanhol ou (qualquer outro) ingles.
# Toda frase da tela vem pronta nos tres, nesta ordem: ingles, portugues, espanhol.
$Idioma = switch ((Get-UICulture).TwoLetterISOLanguageName) { 'pt' { 1 } 'es' { 2 } default { 0 } }
function Frase($en, $pt, $es) { @($en, $pt, $es)[$Idioma] }

# Caixa de mensagem do SafeNav: emblema, a frase no idioma do Windows e botoes Yes/No (ou OK).
# Devolve $true para Yes/OK. -Detalhe acrescenta o erro tecnico no fim.
function Mensagem($en, $pt, $es, $Detalhe, [switch]$Pergunta) {
  $escuro = [Drawing.Color]::FromArgb(9, 13, 18); $claro = [Drawing.Color]::FromArgb(244, 242, 238)
  $verm = [Drawing.Color]::FromArgb(229, 53, 43); $cinza = [Drawing.Color]::FromArgb(110, 127, 141)
  $f = New-Object Windows.Forms.Form
  $f.Text = 'SafeNav'; $f.StartPosition = 'CenterScreen'; $f.FormBorderStyle = 'FixedDialog'
  $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.TopMost = $true
  $f.AutoSize = $true; $f.AutoSizeMode = 'GrowAndShrink'
  $f.BackColor = $escuro; $f.ForeColor = $claro; $f.Font = New-Object Drawing.Font('Segoe UI', 10.5)
  $f.Icon = [Drawing.Icon]::FromHandle((Desenhar-Icone 32).GetHicon())

  $tabela = New-Object Windows.Forms.TableLayoutPanel
  $tabela.ColumnCount = 2; $tabela.AutoSize = $true; $tabela.Padding = New-Object Windows.Forms.Padding(20, 18, 28, 20)
  function Texto($t, $cor, $fonte) {
    $l = New-Object Windows.Forms.Label
    $l.Text = $t; $l.AutoSize = $true; $l.ForeColor = $cor; $l.MaximumSize = New-Object Drawing.Size(380, 0)
    if ($fonte) { $l.Font = $fonte }
    $l.Margin = New-Object Windows.Forms.Padding(0, 0, 0, 12)
    $l
  }
  # esquerda: emblema   |   direita: SafeNav., a frase, o detalhe e os botoes
  $img = New-Object Windows.Forms.PictureBox
  $img.Image = Desenhar-Icone 48; $img.Size = New-Object Drawing.Size(48, 48)
  $img.Margin = New-Object Windows.Forms.Padding(0, 2, 16, 0)
  $direita = New-Object Windows.Forms.FlowLayoutPanel
  $direita.FlowDirection = 'TopDown'; $direita.AutoSize = $true; $direita.Margin = New-Object Windows.Forms.Padding(0)
  $direita.Controls.Add((Texto 'SafeNav.' $claro (New-Object Drawing.Font('Segoe UI', 15, [Drawing.FontStyle]::Bold))))
  $direita.Controls.Add((Texto (Frase $en $pt $es) $claro $null))
  if ($Detalhe) { $direita.Controls.Add((Texto $Detalhe $cinza (New-Object Drawing.Font('Consolas', 8.5)))) }
  $botoes = New-Object Windows.Forms.FlowLayoutPanel
  $botoes.AutoSize = $true; $botoes.Margin = New-Object Windows.Forms.Padding(0, 6, 0, 0)
  $nomes = if ($Pergunta) { 'Yes', 'No' } else { , 'OK' }
  foreach ($n in $nomes) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $n; $b.DialogResult = $n; $b.Size = New-Object Drawing.Size(92, 32); $b.Cursor = 'Hand'
    $b.FlatStyle = 'Flat'; $b.FlatAppearance.BorderSize = 0; $b.ForeColor = [Drawing.Color]::White
    $b.Font = New-Object Drawing.Font('Segoe UI', 10, [Drawing.FontStyle]::Bold)
    $b.BackColor = if ($n -eq 'No') { [Drawing.Color]::FromArgb(30, 39, 49) } else { $verm }
    $b.Margin = New-Object Windows.Forms.Padding(0, 0, 8, 0)
    $botoes.Controls.Add($b)
  }
  $direita.Controls.Add($botoes)
  $tabela.Controls.Add($img); $tabela.Controls.Add($direita)
  $f.Controls.Add($tabela)
  $f.AcceptButton = $botoes.Controls[0]
  if ($Pergunta) { $f.CancelButton = $botoes.Controls[1] }
  $r = $f.ShowDialog(); $f.Dispose()
  return ($r -eq 'Yes' -or $r -eq 'OK')
}

# Windows 7 vem com PowerShell 2 e .NET 3.5, que nao carregam o WebView2. Ai so da para avisar.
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

# Arquivo baixado da internet vem marcado pelo Windows, que pergunta "Executar?" toda vez.
# Depois que voce aceitou uma vez, tira a marca so DESTE arquivo para nao perguntar de novo.
Unblock-File -LiteralPath $PSCommandPath -ErrorAction SilentlyContinue

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Drawing, System.IO.Compression.FileSystem

# SDK do WebView2. No Windows 10/11 vai o novo, que confere a lista tambem dentro de iframe de outro site.
# No 7/8 vai o de jan/2023: o mais novo que conversa com o motor 109 (ultimo deles) e roda com .NET 4.5.
if ([Environment]::OSVersion.Version.Major -ge 10 -and $net -ge 394802) {   # 394802 = .NET 4.6.2
  $SdkVersao = '1.0.2903.40'; $SdkNet = 'net462'
  $SdkHash   = 'EF128016DD1E51C59178C827ED5B8AA3322C57AFA8675D930F8109505542AD74'
} else {
  $SdkVersao = '1.0.1518.46'; $SdkNet = 'net45'
  $SdkHash   = '63020B2D569D09A2098AE1CA20DD4CC281885F794AA00FC8812C6AB52DD49618'
}

$Pasta    = Join-Path $PSScriptRoot 'SafeNav-dados'
$Lib      = Join-Path $Pasta "webview2-$SdkVersao"
$Sessao   = Join-Path $env:TEMP ('SafeNav-' + [Guid]::NewGuid().ToString('N'))   # perfil da sessao, apagado ao fechar

# Listas HaGeZi. Cada uma fica no seu arquivo e se atualiza sozinha: se uma falhar, as outras seguem.
$ListaUrl = 'https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/{0}-onlydomains.txt'
$Listas   = 'pro.plus', 'popupads', 'tif.mini', 'gambling.medium'   # a ultima e a de casas de aposta
# Bloqueios que ja vem no arquivo (pop-under, anuncio e rastreador mais comuns)
$Base = 'popads.net popcash.net propellerads.com propu.sh monetag.com onclickads.net onclkds.com adsterra.com ' +
        'a-ads.com adcash.com exoclick.com exosrv.com exdynsrv.com realsrv.com magsrv.com juicyads.com ' +
        'trafficjunky.net trafficstars.com hilltopads.net clickadu.com admaven.com ad-maven.com galaksion.com ' +
        'clickaine.com popmyads.com plugrush.com adtng.com zeropark.com bidvertiser.com adskeeper.com notix.io ' +
        'onesignal.com pushnami.com izooto.com dtscout.com doubleclick.net googlesyndication.com ' +
        'googleadservices.com googletagservices.com amazon-adsystem.com adnxs.com criteo.com pubmatic.com ' +
        'rubiconproject.com openx.net taboola.com outbrain.com mgid.com revcontent.com google-analytics.com ' +
        'googletagmanager.com scorecardresearch.com hotjar.com clarity.ms histats.com improving.duckduckgo.com ' +
        'imasdk.googleapis.com'   # anuncio em video dos players (Google IMA)
$BasePermitidos = 'duckduckgo.com duck.com challenges.cloudflare.com hcaptcha.com recaptcha.net gstatic.com ' +
                  'jwpcdn.com jwplayer.com cdn.jsdelivr.net cdnjs.cloudflare.com vjs.zencdn.net cdn.plyr.io ' +
                  'bunkrr.su'   # dominio antigo do Bunkr que a lista pro.plus marca

# ============================== janela do Windows ==============================
Add-Type -Namespace SafeNav -Name Win -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int modo);
[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int valor, int tam);
[DllImport("shell32.dll")] public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder nome, int tam);
'@

# Esconde a janela preta do PowerShell. No Windows 11 ela abre dentro do Terminal do Windows, que nao deixa esconder:
# nesse caso o SafeNav se reabre num console classico (conhost), ja escondido, e este fecha.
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
[void][SafeNav.Win]::SetProcessDPIAware()                                 # texto nitido em tela de alta resolucao
[void][SafeNav.Win]::SetCurrentProcessExplicitAppUserModelID('SafeNav')   # icone proprio na barra de tarefas
[Windows.Forms.Application]::EnableVisualStyles()

$g = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $Escala = $g.DpiX / 96; $g.Dispose()
function px($n) { [int]($n * $Escala) }

# Cores do newsovie, com destaque vermelho
$Fundo = [Drawing.ColorTranslator]::FromHtml('#090D12')
$Campo = [Drawing.ColorTranslator]::FromHtml('#121820')
$Linha = [Drawing.ColorTranslator]::FromHtml('#1E2731')
$Claro = [Drawing.ColorTranslator]::FromHtml('#F4F2EE')
$Verm  = [Drawing.ColorTranslator]::FromHtml('#E5352B')

# So uma janela do SafeNav por vez
$primeira = $false
$Mutex = New-Object Threading.Mutex($true, 'Local\SafeNav', [ref]$primeira)
if (-not $primeira) { [void](Mensagem 'SafeNav is already open.' 'O SafeNav já está aberto.' 'SafeNav ya está abierto.'); exit }

# ============================== preparar (1a vez) ==============================
# Tela de carregamento: emblema, SafeNav. e o que esta fazendo
$Aviso = New-Object Windows.Forms.Form
$Aviso.FormBorderStyle = 'None'; $Aviso.StartPosition = 'CenterScreen'; $Aviso.BackColor = $Fundo
$Aviso.Size = New-Object Drawing.Size((px 440), (px 132)); $Aviso.Text = 'SafeNav'; $Aviso.ShowInTaskbar = $false
$AvisoImg = New-Object Windows.Forms.PictureBox
$AvisoImg.Image = Desenhar-Icone 64; $AvisoImg.SizeMode = 'CenterImage'; $AvisoImg.Dock = 'Left'; $AvisoImg.Width = px 108
$AvisoNome = New-Object Windows.Forms.Label
$AvisoNome.Text = 'SafeNav.'; $AvisoNome.Dock = 'Top'; $AvisoNome.Height = px 48; $AvisoNome.TextAlign = 'BottomLeft'
$AvisoNome.ForeColor = $Claro; $AvisoNome.Font = New-Object Drawing.Font('Segoe UI', 17, [Drawing.FontStyle]::Bold)
$AvisoTxt = New-Object Windows.Forms.Label
$AvisoTxt.Dock = 'Fill'; $AvisoTxt.ForeColor = [Drawing.ColorTranslator]::FromHtml('#9AA3AD')
$AvisoTxt.Font = New-Object Drawing.Font('Segoe UI', 10)
$AvisoLinha = New-Object Windows.Forms.Panel
$AvisoLinha.Dock = 'Bottom'; $AvisoLinha.Height = px 3; $AvisoLinha.BackColor = $Verm
$Aviso.Controls.AddRange(@($AvisoTxt, $AvisoNome, $AvisoImg, $AvisoLinha))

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
  New-Item -ItemType Directory -Force $Pasta | Out-Null
  Remove-Item "$env:TEMP\SafeNav-*" -Recurse -Force -ErrorAction SilentlyContinue   # sobra de sessao que caiu
  Remove-Item "$Pasta\webview2", "$Pasta\bloqueio.txt", "$Pasta\bloqueio-v2.txt", "$Pasta\bloqueio-v3.txt", "$Pasta\busca.txt" -Recurse -Force -ErrorAction SilentlyContinue   # sobras de versao antiga

  # DLLs do WebView2 (pacote oficial da Microsoft no nuget.org)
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
    Get-ChildItem $Pasta -Filter 'webview2-*' | Where-Object { $_.FullName -ne $Lib } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue   # SDK de versao antiga
  }

  # Listas de bloqueio: baixa na 1a vez e atualiza a cada 3 dias. Se uma nao baixar, fica a copia anterior dela.
  foreach ($nome in $Listas) {
    $arquivo = "$Pasta\bloqueio-$nome.txt"
    if ((Test-Path $arquivo) -and (Get-Item $arquivo).LastWriteTime -gt (Get-Date).AddDays(-3)) { continue }
    Status (Frase 'Updating the block list...' 'Atualizando a lista de bloqueio...' 'Actualizando la lista de bloqueo...')
    try {
      Baixar ($ListaUrl -f $nome) "$Pasta\lista.tmp"
      if ([IO.File]::ReadAllLines("$Pasta\lista.tmp").Count -gt 1000) { Move-Item "$Pasta\lista.tmp" $arquivo -Force }
    } catch {}
  }
  Remove-Item "$Pasta\lista.tmp" -ErrorAction SilentlyContinue
} catch {
  $Aviso.Close()
  [void](Mensagem 'Could not set up SafeNav.' 'Não foi possível preparar o SafeNav.' 'No se pudo preparar SafeNav.' -Detalhe $_.Exception.Message)
  exit 1
}
$Aviso.Close()

$Arq = @{ 'ARM64' = 'arm64'; 'x86' = 'x86' }[$env:PROCESSOR_ARCHITECTURE]; if (-not $Arq) { $Arq = 'x64' }
Add-Type -Path "$Lib\Microsoft.Web.WebView2.Core.dll"
Add-Type -Path "$Lib\Microsoft.Web.WebView2.WinForms.dll"
[Microsoft.Web.WebView2.Core.CoreWebView2Environment]::SetLoaderDllFolderPath("$Lib\$Arq")

# O motor (WebView2 Runtime) ja vem no Windows 10/11. No 7/8 ou se faltar: pergunta e instala o oficial, com a janela visivel.
function Tem-Motor { try { [void][Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString(); $true } catch { $false } }
if (-not (Tem-Motor)) {
  if (-not (Mensagem 'The browser engine (Microsoft WebView2, free) is missing. Install it now?' `
                    'Falta o motor do navegador (Microsoft WebView2, grátis). Instalar agora?' `
                    'Falta el motor del navegador (Microsoft WebView2, gratuito). ¿Instalarlo ahora?' -Pergunta)) { exit }
  try {
    $exe = "$Pasta\MicrosoftEdgeWebview2Setup.exe"
    Baixar 'https://go.microsoft.com/fwlink/p/?LinkId=2124703' $exe
    $assinatura = Get-AuthenticodeSignature $exe
    if ($assinatura.Status -ne 'Valid' -or $assinatura.SignerCertificate.Subject -notmatch 'Microsoft') { throw 'The installer is not signed by Microsoft.' }
    Start-Process $exe -ArgumentList '/install' -Wait
    Remove-Item $exe -ErrorAction SilentlyContinue
  } catch { [void](Mensagem 'Could not install the engine.' 'Não foi possível instalar o motor.' 'No se pudo instalar el motor.' -Detalhe $_.Exception.Message) }
  if (-not (Tem-Motor)) {
    [void](Mensagem 'The engine was not installed. Opening the Microsoft page.' 'O motor não foi instalado. Abrindo a página da Microsoft.' 'El motor no se instaló. Abriendo la página de Microsoft.')
    Start-Process 'https://developer.microsoft.com/microsoft-edge/webview2/'
    exit
  }
}

# ============================== icone e atalho ==============================
# Arquivo .ico (formato padrao: cabecalho + imagens PNG), usado pelo atalho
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

# Atalho "SafeNav" na mesma pasta, com o icone: depois da 1a vez, abra por ele.
# Pode arrastar para a area de trabalho ou fixar na barra de tarefas. E refeito a cada abertura (se mudar de pasta, se ajusta).
try {
  if (-not (Test-Path "$Pasta\SafeNav.ico")) { Salvar-Icone "$Pasta\SafeNav.ico" }
  $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $PSScriptRoot 'SafeNav.lnk'))
  # Bypass so para este processo: e o mesmo que o "Executar com o PowerShell" do Windows faz
  $comando = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
  if ([Environment]::OSVersion.Version.Major -ge 10) {
    # Windows 10/11: abre pelo console classico, que fica escondido (o Terminal do Windows apareceria)
    $lnk.TargetPath = $Conhost; $lnk.Arguments = "`"$PSHOME\powershell.exe`" $comando"
  } else {
    $lnk.TargetPath = "$PSHOME\powershell.exe"; $lnk.Arguments = $comando
  }
  $lnk.WorkingDirectory = $PSScriptRoot
  $lnk.IconLocation = "$Pasta\SafeNav.ico"
  $lnk.Description = 'SafeNav - so o video'
  $lnk.Save()
} catch {}   # sem atalho o SafeNav funciona igual

# ============================== bloqueio ==============================
$Bloqueio   = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$Permitidos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($nome in $Listas) {   # as linhas de comentario (#...) entram junto, mas nunca batem com um dominio
  if (Test-Path "$Pasta\bloqueio-$nome.txt") { $Bloqueio.UnionWith([string[]][IO.File]::ReadAllLines("$Pasta\bloqueio-$nome.txt")) }
}
foreach ($d in ($Base -split ' ') + $BLOQUEAR) { [void]$Bloqueio.Add($d) }
foreach ($d in ($BasePermitidos -split ' ') + $PERMITIR) { [void]$Permitidos.Add($d) }
if ($Bloqueio.Count -lt 1000) {
  [void](Mensagem 'The block list did not download. SafeNav will use basic blocking and try again next time.' `
                  'A lista de bloqueio não baixou. O SafeNav usa o bloqueio básico e tenta de novo na próxima vez.' `
                  'La lista de bloqueo no se descargó. SafeNav usará el bloqueo básico y lo intentará de nuevo la próxima vez.')
}
$Digitados = New-Object 'System.Collections.Generic.HashSet[string]'   # site que voce digita (e subdominios) nunca e bloqueado
$Visitados = New-Object 'System.Collections.Generic.HashSet[string]'   # sites abertos nesta sessao (para o "voltar")
$Clicados  = New-Object 'System.Collections.Generic.HashSet[string]'   # sites de links de verdade que voce clicou
$Senha     = [Guid]::NewGuid().ToString('N')                            # so a protecao da pagina sabe (links clicados)

# Buscadores da tela inicial. Sempre abre no DuckDuckGo; trocar vale ate fechar (nada e gravado).
$Buscas = [ordered]@{
  'DuckDuckGo' = 'https://duckduckgo.com/?kae=d&k1=-1&q='
  'Google'     = 'https://www.google.com/search?q='
  'Bing'       = 'https://www.bing.com/search?q='
  'Brave'      = 'https://search.brave.com/search?q='
}
$Busca = 'DuckDuckGo'
$SitesBusca = 'duckduckgo.com', 'google.com', 'bing.com', 'brave.com'   # resultado de busca pode redirecionar

# "player.site.com.br" -> "site.com.br"; "www.site.com" -> "site.com"
# $Nivel2: finais de duas partes (com.br, co.uk...). A protecao da pagina usa esta mesma lista (funcao siteDe).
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

# Confere o dominio e os "pais" dele (a.b.anuncio.com -> b.anuncio.com -> anuncio.com).
# A regra mais especifica ganha: permitido x bloqueado.
function Bloqueado($h) {
  if (-not $h -or $Digitados.Contains((Site-De $h))) { return $false }
  while ($h.Contains('.')) {
    if ($Permitidos.Contains($h)) { return $false }
    if ($Bloqueio.Contains($h)) { return $true }
    $h = $h.Substring($h.IndexOf('.') + 1)
  }
  return $false
}

# ============================== tela inicial ==============================
$Inicio = @'
<!DOCTYPE html><html lang="__LANG__"><head><meta charset="utf-8"><title>SafeNav</title><style>
*{box-sizing:border-box;margin:0;padding:0}
html,body{height:100%;overflow:hidden}
body{background:#090D12;color:#F4F2EE;font-family:"Segoe UI Variable Display","Segoe UI",system-ui,sans-serif;font-weight:600}
.facho{position:fixed;top:-40vh;left:58vw;width:15vw;height:190vh;transform:rotate(28deg);transform-origin:top left;filter:blur(18px);
  background:linear-gradient(90deg,rgba(229,53,43,0),rgba(229,53,43,.55) 30%,rgba(229,53,43,.95) 50%,rgba(229,53,43,.55) 70%,rgba(229,53,43,0))}
.queda{position:fixed;inset:0;background:linear-gradient(180deg,rgba(9,13,18,0) 35%,rgba(9,13,18,.85))}
main{position:relative;height:100%;padding:4vw 5vw;display:flex;flex-direction:column}
.emblema svg{display:block;width:64px;height:64px;margin-bottom:22px;shape-rendering:crispEdges}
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
  <div class="emblema">__PIXEL__</div>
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
// A tela so avisa o app; quem monta o endereco e o Ir-Para (o mesmo da barra de cima)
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
# O mesmo emblema na tela inicial, como SVG (um quadradinho por pixel)
$quadrados = for ($y = 0; $y -lt 16; $y++) { for ($x = 0; $x -lt 16; $x++) {
  $c = [string]$Pixel[$y][$x]
  if ($c -ne '.') { "<rect x='$x' y='$y' width='1' height='1' fill='$($PixelCor[$c])'/>" }
} }
$Inicio = $Inicio.Replace('__PIXEL__', "<svg viewBox='0 0 16 16'>$(-join $quadrados)</svg>")
# Textos da tela inicial no idioma do Windows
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

# ============================== protecao em toda pagina ==============================
# Roda dentro de cada pagina e iframe, antes do codigo do site.
$Protecao = @'
(function () {
  'use strict';   // sem isto, o site conseguiria ler este codigo (e a senha) por funcao.caller
  if (window.__safenav) return;
  window.__safenav = true;

  // Copias das funcoes do navegador, guardadas antes do codigo do site rodar: ele nao consegue trocar por versoes falsas
  var chamar = Reflect.apply, acharPai = Element.prototype.closest;
  var caminho = Event.prototype.composedPath, segurar = Event.prototype.preventDefault, parar = Event.prototype.stopImmediatePropagation;
  var lerHref = Object.getOwnPropertyDescriptor(HTMLAnchorElement.prototype, 'href').get;
  var lerTipo = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'type').get;

  // "player.site.com.br" -> "site.com.br" (a mesma regra do Site-De do app)
  function siteDe(h) {
    var p = h.split('.');
    return p.slice(p.length >= 3 && p[p.length - 1].length === 2 && /^(__NIVEL2__)$/.test(p[p.length - 2]) ? -3 : -2).join('.');
  }
  var meuSite = siteDe(location.hostname);
  var noYouTube = /(^|\.)youtube(-nocookie)?\.com$/.test(location.hostname);

  // Notificacao de site: sempre negada
  try {
    Object.defineProperty(Notification, 'permission', { get: function () { return 'denied'; } });
    Notification.requestPermission = function () { return Promise.resolve('denied'); };
  } catch (e) {}

  // Pede para nao rastrear (os mesmos pedidos tambem vao no cabecalho de cada pagina)
  try {
    Object.defineProperty(Navigator.prototype, 'doNotTrack', { get: function () { return '1'; } });
    Object.defineProperty(Navigator.prototype, 'globalPrivacyControl', { get: function () { return true; } });
  } catch (e) {}

  // Nenhum pop-up na tela. Removido no instante em que o site cria ou mostra, antes de aparecer:
  //  - janela flutuante com botao de fechar (x, Fechar, Close, Pular): o "alerta gigante", GIF ou video de anuncio
  //  - fundo escuro e vazio que cobre a tela por tras do pop-up
  //  - camada fixa com iframe ou link de outro site, e link invisivel ou gigante por cima do video
  // O player de verdade fica: o anuncio fica ao lado dele, nunca em volta. Captcha (Cloudflare etc.) tambem fica.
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
  // Janela do proprio site (escolher servidor, controles do player): varios botoes e nada de imagem, video ou link de fora.
  // Anuncio e o contrario: tem o que vender e quase so o botao de fechar.
  function ehDoSite(el, fixo) {
    if (el.querySelector('img, picture, video, canvas')) return false;
    var fora = el.querySelectorAll('a[href], iframe');
    for (var i = 0; i < fora.length; i++) { if (deFora(fora[i].href || fora[i].src)) return false; }
    return el.querySelectorAll('button, select, [role=button], [role=slider], [role=tab]').length >= (fixo ? 3 : 2);
  }
  function temCaptcha(el) {
    var f = el.tagName === 'IFRAME' ? [el] : el.querySelectorAll('iframe');
    for (var i = 0; i < f.length; i++) { try { if (confiaveis.test(new URL(f[i].src, location.href).hostname)) return true; } catch (e) {} }
    return false;
  }
  // Video mudo e em loop ("GIF" animado) nao e o player. Sai sozinho so se o link dele leva para outro site:
  // a previa de miniatura do proprio site (mesmo formato) fica.
  function videoMudo(v) { return v.loop && v.muted; }
  function gifDeAnuncio(v) { var a = v.closest('a[href]'); return videoMudo(v) && !!a && deFora(a.href); }
  function temPlayer(el) {
    var vs = el.tagName === 'VIDEO' ? [el] : el.querySelectorAll('video');
    for (var i = 0; i < vs.length; i++) { if (!videoMudo(vs[i])) return true; }
    return false;
  }
  // Menu, cabecalho ou busca do site: tem navegacao, nunca e anuncio
  function temNavegacao(el) {
    if (/^(NAV|FORM|HEADER)$/.test(el.tagName) || el.querySelector('nav, form, input, [role=navigation], [role=menu]')) return true;
    var links = el.querySelectorAll('a[href]'), meus = 0;
    for (var i = 0; i < links.length; i++) { if (!deFora(links[i].href) && ++meus >= 3) return true; }
    return false;
  }
  var nomeAnuncio = /(^|[\s_-])(ad|ads|advert|advertisement|preroll|vast|sponsor|sponsored|publicidade|anuncio)([\s_-]|$)/i;
  function ehAnuncio(el) {
    if (el.nodeType !== 1 || el === document.body || el === document.documentElement || !el.querySelector) return false;
    if (temPlayer(el) || temCaptcha(el) || temNavegacao(el)) return false;
    var st = getComputedStyle(el);
    if (st.position !== 'fixed' && st.position !== 'absolute') return false;
    if (st.display === 'none' || st.visibility === 'hidden') return false;
    var r = el.getBoundingClientRect();
    var parte = (r.width * r.height) / (innerWidth * innerHeight);
    var z = parseInt(st.zIndex, 10) || 0;
    if (el.tagName === 'A' && deFora(el.href) && (parte > 0.25 || +st.opacity < 0.1)) return true;
    if (parte > 0.01 && nomeAnuncio.test((el.getAttribute('class') || '') + ' ' + el.id)) return true;   // caixa de anuncio do player
    if (z < 10 || parte < 0.03) return false;
    if (temFechar(el)) return !ehDoSite(el, st.position === 'fixed');
    if (st.position !== 'fixed') return false;
    if (parte > 0.5 && (el.innerText || '').trim().length < 3) return true;   // fundo vazio cobrindo a tela
    if (parte > 0.25) {
      var f = el.tagName === 'IFRAME' ? el : el.querySelector('iframe');
      var a = el.tagName === 'A' ? el : el.querySelector('a[href]');
      if ((f && deFora(f.src)) || (a && deFora(a.href))) return true;
    }
    return false;
  }
  function tirar(el) {
    var fixo = getComputedStyle(el).position === 'fixed';
    el.remove();
    // pop-up fixo costuma travar a rolagem da pagina: destrava
    if (fixo) [document.documentElement, document.body].forEach(function (x) {
      if (x && getComputedStyle(x).overflow === 'hidden') x.style.setProperty('overflow', 'auto', 'important');
    });
    try { chrome.webview.postMessage('contar'); } catch (e) {}
  }
  function verificar(el) {
    if (noYouTube || !el.isConnected) return;   // no YouTube o bloqueio especifico (abaixo) cuida
    if (el.tagName === 'VIDEO') { if (gifDeAnuncio(el)) tirar(el.closest('a')); return; }
    if (ehAnuncio(el)) { tirar(el); return; }
    if (el.querySelectorAll) {   // GIF de anuncio solto no meio da pagina
      var vs = el.querySelectorAll('video');
      for (var i = 0; i < vs.length; i++) { if (gifDeAnuncio(vs[i])) tirar(vs[i].closest('a')); }
    }
  }
  // Video que comeca a tocar: se for GIF de anuncio, sai (pega tambem o que virou loop/mudo depois)
  document.addEventListener('play', function (e) { if (e.target.tagName === 'VIDEO') verificar(e.target); }, true);
  // Botao de fechar achado: sobe pelas caixas acima dele procurando o pop-up
  function subir(x) {
    if (noYouTube) return;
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
          else if (n.nodeType === 3 && n.parentElement && ehFechar(n.parentElement)) subir(n.parentElement);   // texto "x" chegando
        }
      }
      // pop-up que ja estava escondido e aparece depois (fixo: offsetParent nulo)
      else if (m.target.offsetParent === null || m.target.tagName === 'A' || m.target.tagName === 'IFRAME') verificar(m.target);
    }
  }).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['style', 'class', 'hidden'] });
  document.addEventListener('DOMContentLoaded', varrer);
  window.addEventListener('load', function () { varrer(); setTimeout(varrer, 1000); setTimeout(varrer, 3000); });

  // WebRTC desligado: ele mostra seu IP real mesmo com VPN
  ['RTCPeerConnection', 'webkitRTCPeerConnection'].forEach(function (n) {
    try { Object.defineProperty(window, n, { value: undefined }); } catch (e) {}
  });

  // YouTube: o anuncio vem do mesmo servidor do video, entao a lista de bloqueio nao pega.
  // Aqui os anuncios sao tirados dos dados do player antes dele ler (como faz o uBlock Origin).
  if (noYouTube) {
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
    // Se algum anuncio passar mesmo assim: pula para o fim dele e clica em "Pular"
    setInterval(function () {
      var p = document.querySelector('.html5-video-player.ad-showing');
      if (!p) return;
      var v = p.querySelector('video');
      if (v && isFinite(v.duration)) v.currentTime = v.duration;
      var pular = p.querySelector('.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern');
      if (pular) pular.click();
    }, 250);
  }

  // Nada de arquivo entrando ou saindo do PC: sem imprimir/PDF, sem acesso a arquivos e pastas, sem envio de arquivo
  window.print = function () {};
  ['showSaveFilePicker', 'showOpenFilePicker', 'showDirectoryPicker'].forEach(function (n) {
    try { Object.defineProperty(window, n, { value: undefined }); } catch (e) {}
  });
  // Clique que abre a escolha de arquivo: num campo de arquivo ou no rotulo (label) dele, dentro ou fora da pagina
  function abreArquivo(el) {
    try { if (chamar(lerTipo, el, []) === 'file') return true; } catch (e) {}   // nao e <input>: ve se esta num rotulo
    try { return chamar(lerTipo, chamar(acharPai, el, ['label']).control, []) === 'file'; } catch (e) { return false; }
  }
  [[HTMLElement.prototype, 'click'], [EventTarget.prototype, 'dispatchEvent']].forEach(function (par) {
    var original = par[0][par[1]];
    var novo = function (ev) { if ((ev && ev.type !== 'click') || !abreArquivo(this)) return chamar(original, this, arguments); };
    par[0][par[1]] = novo;   // a original so existe aqui dentro: o site nao tem como chamar
  });
  function barrarArquivo(e) { if (abreArquivo(chamar(caminho, e, [])[0])) chamar(segurar, e, []); }
  var criarSombra = Element.prototype.attachShadow;   // dentro de componente fechado o clique so e visto la dentro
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

  // Links. So vai para outro site o link de verdade que voce clicou: quem navega e o app, com a senha desta sessao
  // (site nenhum consegue imitar). Assim, o site nao consegue mandar a aba para um anuncio durante o seu clique.
  // Vale o endereco que o link tinha quando voce apertou o botao: trocar durante o clique nao adianta.
  // Link do proprio site que abriria outra janela (target=_blank) abre aqui mesmo.
  var app = null, apertado = null, apertadoHref = '';
  try { app = chrome.webview.postMessage.bind(chrome.webview); } catch (e) {}   // guardado antes do site mexer
  function linkDe(e) { try { return chamar(acharPai, chamar(caminho, e, [])[0], ['a[href]']); } catch (x) { return null; } }
  function hrefDe(a) { try { return chamar(lerHref, a, []); } catch (x) { return ''; } }
  function outroSite(url) { return /^https?:/i.test(url) && siteDe(new URL(url).hostname) !== meuSite; }
  function apertar(e) {
    if (!e.isTrusted) return;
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
  // Ligar de novo a mesma funcao nao duplica. Precisa porque document.write() do site desliga tudo.
  function vigiar() {
    window.addEventListener('pointerdown', apertar, true);
    window.addEventListener('click', barrarArquivo, true);
    window.addEventListener('click', clicar, true);
  }
  vigiar();
  new MutationObserver(vigiar).observe(document, { childList: true });

  // Botao "Isolar video": coloca so o <video> em tela cheia. O que o site poe por cima fica para tras.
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
      if (r.width < 200 || (videos[i].loop && videos[i].muted)) continue;   // video pequeno ou de anuncio: sem botao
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

# ============================== janela ==============================
$Form = New-Object Windows.Forms.Form
$Form.Text = 'SafeNav'
$Form.Icon = [Drawing.Icon]::FromHandle((Desenhar-Icone 48).GetHicon())
$Form.BackColor = $Fundo
$Form.StartPosition = 'CenterScreen'
$Form.Size = New-Object Drawing.Size((px 1280), (px 800))
$Form.add_HandleCreated({
  $sim = 1; [void][SafeNav.Win]::DwmSetWindowAttribute($Form.Handle, 20, [ref]$sim, 4)   # barra de titulo escura
})

$Barra = New-Object Windows.Forms.Panel
$Barra.Dock = 'Top'; $Barra.Height = px 54; $Barra.BackColor = $Fundo
$Barra.Padding = New-Object Windows.Forms.Padding((px 12), (px 9), (px 12), (px 9))

# Logo: emblema em pixel art + "SafeNav."
$LogoImg = Desenhar-Icone (16 * [Math]::Max(1, [Math]::Round((px 28) / 16)))
$Logo = New-Object Windows.Forms.Panel
$Logo.Dock = 'Left'; $Logo.Width = px 150; $Logo.Cursor = 'Hand'
$FonteLogo = New-Object Drawing.Font('Segoe UI', 13, [Drawing.FontStyle]::Bold)
$Logo.add_Paint({
  param($s, $e)
  $h = $s.Height; $lado = $LogoImg.Width
  $e.Graphics.DrawImage($LogoImg, 0, [int](($h - $lado) / 2), $lado, $lado)
  $x = $lado + (px 8); $y = [int](($h - $FonteLogo.Height) / 2)
  $w = [Windows.Forms.TextRenderer]::MeasureText('SafeNav', $FonteLogo).Width
  [Windows.Forms.TextRenderer]::DrawText($e.Graphics, 'SafeNav', $FonteLogo, (New-Object Drawing.Point($x, $y)), $Claro)
  [Windows.Forms.TextRenderer]::DrawText($e.Graphics, '.', $FonteLogo, (New-Object Drawing.Point(($x + $w - (px 8)), $y)), $Verm)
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
$BtnInicio = Botao-Barra (Frase 'Home' 'Início' 'Inicio') 64

# Campo de pesquisa/endereco, com linha vermelha quando esta em foco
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

$Espaco = New-Object Windows.Forms.Panel   # respiro entre "Inicio" e o campo
$Espaco.Dock = 'Left'; $Espaco.Width = px 10

# Escudo do lado direito: quantas coisas foram bloqueadas nesta pagina (como nos bloqueadores de anuncio)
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
  $texto = if ($Bloqueados -eq 1) { Frase '1 blocked' '1 bloqueado' '1 bloqueado' } else { "$Bloqueados " + (Frase 'blocked' 'bloqueados' 'bloqueados') }
  [Windows.Forms.TextRenderer]::DrawText($g, $texto, $FonteEscudo, (New-Object Drawing.Point(($x + $l + (px 9)), [int](($h - $FonteEscudo.Height) / 2))), $Claro)
})
(New-Object Windows.Forms.ToolTip).SetToolTip($Escudo,
  (Frase 'Ads, trackers, pop-ups and redirects blocked on this page.' `
         'Anúncios, rastreadores, pop-ups e redirecionamentos bloqueados nesta página.' `
         'Anuncios, rastreadores, pop-ups y redirecciones bloqueados en esta página.') + "`n" +
  (Frase 'Block list' 'Lista de bloqueio' 'Lista de bloqueo') + ": $($Bloqueio.Count.ToString('N0')) " + (Frase 'domains.' 'domínios.' 'dominios.'))
function Contar { $script:Bloqueados++; $Escudo.Invalidate() }

$Espaco2 = New-Object Windows.Forms.Panel   # respiro entre o campo e o escudo
$Espaco2.Dock = 'Right'; $Espaco2.Width = px 6

# Botao VPN: liga e desliga o Cloudflare WARP (VPN gratis, sem limite de dados), se estiver instalado.
# O SafeNav nao instala nem embute VPN: so aperta o botao do app oficial (warp-cli). Vale para o PC inteiro.
$WarpCli = Join-Path $env:ProgramFiles 'Cloudflare\Cloudflare WARP\warp-cli.exe'
function Warp($comando) {
  $ErrorActionPreference = 'Continue'   # o warp-cli escreve avisos no stderr; nao e erro
  & $WarpCli --accept-tos $comando.Split(' ') 2>&1 | Out-String
}
function Vpn-Ligada { (Test-Path $WarpCli) -and ((Warp 'status') -match '\bConnected\b') }

$BtnVpn = New-Object Windows.Forms.Label
$BtnVpn.Dock = 'Right'; $BtnVpn.Width = px 86; $BtnVpn.TextAlign = 'MiddleCenter'; $BtnVpn.Cursor = 'Hand'
$BtnVpn.Font = New-Object Drawing.Font('Segoe UI Semibold', 9.5)
function Mostrar-Vpn($texto) {
  if (-not $texto) { $texto = if (Vpn-Ligada) { 'VPN  ON' } else { 'VPN  OFF' } }
  $BtnVpn.Text = $texto
  $ligada = $texto -eq 'VPN  ON'
  $BtnVpn.BackColor = if ($ligada) { $Verm } else { $Linha }
  $BtnVpn.ForeColor = if ($ligada) { [Drawing.Color]::White } else { [Drawing.ColorTranslator]::FromHtml('#9AA3AD') }
}
(New-Object Windows.Forms.ToolTip).SetToolTip($BtnVpn,
  (Frase 'Free VPN (Cloudflare WARP). Changes your IP for the whole PC.' `
         'VPN grátis (Cloudflare WARP). Troca o seu IP no PC inteiro.' `
         'VPN gratis (Cloudflare WARP). Cambia tu IP en todo el PC.'))

# Depois do clique, o WARP leva alguns segundos para conectar: confere o estado ate mudar
$VpnTimer = New-Object Windows.Forms.Timer
$VpnTimer.Interval = 700
$VpnTimer.add_Tick({
  $script:VpnTentativas++
  if ((Vpn-Ligada) -eq $script:VpnQuer -or $script:VpnTentativas -ge 20) { $VpnTimer.Stop(); Mostrar-Vpn }
})
$BtnVpn.add_Click({
  if (-not (Test-Path $WarpCli)) {
    if (Mensagem 'To use the VPN, install Cloudflare WARP (free, official app). Open the download page?' `
                 'Para usar a VPN, instale o Cloudflare WARP (grátis, app oficial). Abrir a página de download?' `
                 'Para usar la VPN, instala Cloudflare WARP (gratis, app oficial). ¿Abrir la página de descarga?' -Pergunta) {
      Start-Process 'https://one.one.one.one/'
    }
    return
  }
  $script:VpnQuer = -not (Vpn-Ligada)
  if ($script:VpnQuer) {
    if ((Warp 'status') -match 'Registration Missing') { [void](Warp 'registration new') }   # primeira vez no WARP
    [void](Warp 'connect')
  } else { [void](Warp 'disconnect') }
  Mostrar-Vpn 'VPN  ...'
  $script:VpnTentativas = 0; $VpnTimer.Start()
})
Mostrar-Vpn

$Espaco3 = New-Object Windows.Forms.Panel   # respiro entre o escudo e o botao VPN
$Espaco3.Dock = 'Right'; $Espaco3.Width = px 8

# Ordem do Dock: o ultimo adicionado fica mais na borda
$Barra.Controls.AddRange(@($Caixa, $Espaco2, $Escudo, $Espaco3, $BtnVpn, $Espaco, $BtnInicio, $BtnVoltar, $Logo))

$Web = New-Object Microsoft.Web.WebView2.WinForms.WebView2
$Web.Dock = 'Fill'
$Web.DefaultBackgroundColor = $Fundo
$Form.Controls.AddRange(@($Web, $Barra))

# ============================== navegacao ==============================
$Pronto   = $false   # so navega depois que todas as protecoes estao ligadas
$Pendente = ''       # o que foi digitado antes disso
$Proximo  = ''       # endereco esperando a limpeza terminar
$Limpeza  = $null    # tarefa da limpeza
$Desde    = Get-Date # quando ela comecou
$JaLimpo  = $false   # a proxima navegacao ja foi precedida de limpeza

function Ir-Inicio {
  if (-not $Pronto) { return }
  $Relogio.Stop()
  $Web.CoreWebView2.NavigateToString($Inicio.Replace('__BUSCA__', $Busca)); $Txt.Text = ''
}

# Abre um endereco. Se for outro site, antes apaga cookies, cache e armazenamento e ESPERA terminar:
# limpar com o site ja carregando apagaria os cookies que ele acabou de criar.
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
  try { $Web.CoreWebView2.Navigate($Proximo) } catch { $script:JaLimpo = $false }   # endereco que o motor recusa: fica onde esta
})

# Texto digitado -> endereco. O que nao for endereco vira pesquisa.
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

# Atalhos do teclado: Alt+Seta (voltar/avancar), F5 ou Ctrl+R, zoom (Ctrl e + - 0) e Ctrl+L (endereco).
# Os do motor ficam desligados porque incluem salvar e imprimir.
$Atalhos = {
  param($s, $e)
  $tecla = "$(if ($e.Control) { 'Ctrl+' })$(if ($e.Alt) { 'Alt+' })$($e.KeyCode)"   # Shift nao conta: em varios teclados o + precisa dele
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

# Espera uma tarefa do WebView2 sem travar a janela
function Esperar($tarefa) {
  while (-not $tarefa.IsCompleted) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
  if ($tarefa.IsFaulted) { throw $tarefa.Exception.GetBaseException() }
  if ($tarefa.GetType().IsGenericType) { return $tarefa.Result }
}

# Liga/desliga a conferencia da lista. So os tipos de pedido que podem ser anuncio.
# "All" inclui iframe de outro site, onde fica a maioria dos players. O SDK antigo (Windows 7/8) ou um motor
# anterior ao 122 nao tem essa opcao: ai so a pagina e os iframes do proprio site sao conferidos.
$TiposConferidos = 'Document', 'Script', 'Image', 'Media', 'XmlHttpRequest', 'Fetch', 'Ping', 'Other'
$ListaAtiva = $false
$ListaIframes = $SdkNet -eq 'net462'
function Lista-Ligada($ligar) {
  if ($ligar -eq $script:ListaAtiva) { return }
  $core = $Web.CoreWebView2
  foreach ($tipo in $TiposConferidos) {
    if ($ListaIframes) {
      try {
        if ($ligar) { $core.AddWebResourceRequestedFilter('*', $tipo, 'All') } else { $core.RemoveWebResourceRequestedFilter('*', $tipo, 'All') }
        continue
      } catch { $script:ListaIframes = $false }   # motor antigo: segue pelo jeito antigo
    }
    if ($ligar) { $core.AddWebResourceRequestedFilter('*', $tipo) } else { $core.RemoveWebResourceRequestedFilter('*', $tipo) }
  }
  $script:ListaAtiva = $ligar
}

function Iniciar {
  # Motor: modo privado (cookies, cache e historico so na memoria), menos trafego de fundo, WebRTC sem vazar IP
  $argumentos = '--disable-background-networking --disable-sync --no-pings --force-webrtc-ip-handling-policy=disable_non_proxied_udp'
  if ($PROXY) { $argumentos += " --proxy-server=$PROXY" }
  # Construtor com os valores padrao (tudo nulo; o 4o e a entrada automatica com a conta do Windows: desligada).
  # Chamado direto porque ele muda de um SDK para o outro e o New-Object pode escolher errado.
  $ctor = [Microsoft.Web.WebView2.Core.CoreWebView2EnvironmentOptions].GetConstructors() | Sort-Object { $_.GetParameters().Count } | Select-Object -First 1
  $padroes = New-Object object[] $ctor.GetParameters().Count; $padroes[3] = $false
  $opcoes = $ctor.Invoke($padroes)
  $opcoes.AdditionalBrowserArguments = $argumentos
  $nulo = [NullString]::Value   # nulo de verdade (o PowerShell trocaria $null por '')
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
  $core.Settings.AreBrowserAcceleratorKeysEnabled = $false   # sem Ctrl+S (salvar pagina) e Ctrl+P (imprimir/PDF)
  $Web.AllowExternalDrop = $false                            # arrastar arquivo do PC para a pagina nao envia nada
  $core.Profile.PreferredColorScheme = 'Dark'
  $null = Esperar ($core.AddScriptToExecuteOnDocumentCreatedAsync($Protecao.Replace('__SENHA__', $Senha).Replace('__NIVEL2__', $Nivel2).Replace('__ISOLAR__', (Frase 'Isolate video' 'Isolar vídeo' 'Aislar video'))))

  # 1. Anuncio e rastreador: cortados antes de carregar.
  #    So os tipos que podem ser anuncio passam pela lista; pedacos de video, fontes e CSS vao direto (mais leve).
  #    No YouTube a lista fica desligada: o anuncio vem do mesmo servidor do video, quem tira e a protecao da pagina.
  Lista-Ligada $true
  $core.add_WebResourceRequested({
    param($s, $e)
    if (Bloqueado (Host-De $e.Request.Uri)) { $e.Response = $Ambiente.CreateWebResourceResponse($null, 403, 'Bloqueado', ''); Contar }
    elseif ($e.ResourceContext -eq 'Document') { $e.Request.Headers.SetHeader('DNT', '1'); $e.Request.Headers.SetHeader('Sec-GPC', '1') }   # nao rastreie
  })

  # 2. Uma tela so: nenhuma janela nova abre (pop-up). Clique em algo do proprio site abre aqui mesmo.
  #    (Link de outro site clicado por voce nem chega aqui: a protecao da pagina abre ele na mesma tela.)
  $core.add_NewWindowRequested({
    param($s, $e)
    $e.Handled = $true
    $atual = Host-De $s.Source
    $novo = Host-De $e.Uri
    if ($e.IsUserInitiated -and $atual -and $novo -and (Site-De $novo) -eq (Site-De $atual) -and -not (Bloqueado $novo)) {
      Abrir $e.Uri
    } else { Contar }
  })

  # 3. So endereco web: arquivo do PC, programa externo (ms-store:, magnet:...) e site da lista sao barrados.
  #    Tambem barra o site que joga a aba para outro site (redirecionamento para anuncio, mesmo durante um clique):
  #    so passa o que voce digitou, link de verdade que voce clicou, redirecionamento do servidor,
  #    saida de buscador ou site ja visitado (voltar).
  $core.add_NavigationStarting({
    param($s, $e)
    $limpo = $JaLimpo; $script:JaLimpo = $false
    $novo = Host-De $e.Uri
    $atual = Host-De $s.Source
    $sozinho = -not $e.IsRedirected -and $atual -and $novo -and
               (Site-De $novo) -ne (Site-De $atual) -and $SitesBusca -notcontains (Site-De $atual) -and
               -not $Digitados.Contains((Site-De $novo)) -and -not $Clicados.Contains((Site-De $novo)) -and
               -not $Visitados.Contains((Site-De $novo))
    if ($e.Uri -notmatch '^(https?|about|data):' -or (Bloqueado $novo) -or $sozinho) { $e.Cancel = $true; Contar; return }
    Lista-Ligada ($novo -notmatch '(^|\.)youtube\.com$')
    # Trocou de site sem passar pelo Abrir (voltar, tela inicial): apaga cookies, cache e armazenamento.
    # Redirecionamento do servidor nao limpa: apagaria os cookies que ele criou no caminho.
    if (-not $limpo -and -not $e.IsRedirected -and (Site-De $novo) -ne (Site-De $atual)) { [void]$s.Profile.ClearBrowsingDataAsync() }
    $script:Bloqueados = 0; $Escudo.Invalidate()   # pagina nova, contagem nova
  })

  # 4. Nada de download
  $core.add_DownloadStarting({ param($s, $e) $e.Cancel = $true })

  # 5. Permissoes (notificacao, camera, microfone, local...): negadas
  $core.add_PermissionRequested({ param($s, $e) $e.State = 'Deny' })

  # 6. Caixas de alerta do site ("voce ganhou um premio!") nao aparecem. Em "quer sair da pagina?", sai.
  $core.add_ScriptDialogOpening({ param($s, $e) if ($e.Kind -eq 'Beforeunload') { $e.Accept() } })

  # 7. Botao direito so com copiar, colar, voltar e recarregar (sem "salvar como")
  $core.add_ContextMenuRequested({
    param($s, $e)
    $manter = 'back', 'forward', 'reload', 'cut', 'copy', 'paste', 'selectAll', 'copyLinkLocation'
    for ($i = $e.MenuItems.Count - 1; $i -ge 0; $i--) {
      if ($manter -notcontains $e.MenuItems[$i].Name) { $e.MenuItems.RemoveAt($i) }
    }
  })

  # 8. Video em tela cheia = janela inteira, sem barra
  $core.add_ContainsFullScreenElementChanged({
    param($s, $e)
    if ($s.ContainsFullScreenElement) {
      $script:Antes = $Form.WindowState
      $Barra.Visible = $false; $Form.FormBorderStyle = 'None'; $Form.WindowState = 'Normal'; $Form.WindowState = 'Maximized'
    } else {
      $Form.FormBorderStyle = 'Sizable'; $Form.WindowState = $Antes; $Barra.Visible = $true
    }
  })

  # Mensagens -> app. De sites so vale "contar" (anuncio removido) e link clicado com a senha da sessao.
  # Buscador e pesquisa so da tela inicial.
  $core.add_WebMessageReceived({
    param($s, $e)
    try { $m = $e.TryGetWebMessageAsString() } catch { return }   # mensagem que nao e texto: ignora
    if ($m -eq 'contar') { Contar; return }            # a protecao da pagina removeu um anuncio
    if ($m.StartsWith("link:$($Senha):")) {             # link de verdade clicado (com a senha da sessao)
      $url = $m.Substring($Senha.Length + 6)
      if ($url -match '^https?://') { [void]$Clicados.Add((Site-De (Host-De $url))); Abrir $url }
      return
    }
    if ($e.Source -match '^https?:') { return }
    if ($m -match '^busca:(.+)$' -and $Buscas.Contains($matches[1])) { $script:Busca = $matches[1] }
    elseif ($m -match '^ir:(.+)$') { Ir-Para $matches[1] }
  })

  # Barra de endereco e titulo acompanham a pagina
  $core.add_SourceChanged({
    param($s, $e)
    $h = Host-De $s.Source; if ($h) { [void]$Visitados.Add((Site-De $h)) }
    if (-not $Txt.Focused) { $Txt.Text = if ($s.Source -match '^https?://') { $s.Source } else { '' } }
  })
  $core.add_DocumentTitleChanged({
    param($s, $e)
    $Form.Text = if ($s.Source -match '^https?://' -and $s.DocumentTitle) { "$($s.DocumentTitle) - SafeNav" } else { 'SafeNav' }
  })

  # O motor caiu: se foi so a pagina, volta para a tela inicial; se foi ele inteiro, avisa e fecha
  $core.add_ProcessFailed({
    param($s, $e)
    if ($e.ProcessFailedKind -eq 'RenderProcessExited') { [void]$Form.BeginInvoke([Action]{ Ir-Inicio }) }
    elseif ($e.ProcessFailedKind -eq 'BrowserProcessExited') {
      $script:Pronto = $false; $Relogio.Stop()
      [void]$Form.BeginInvoke([Action]{
        [void](Mensagem 'The browser engine stopped. Open SafeNav again.' 'O motor do navegador parou. Abra o SafeNav de novo.' 'El motor del navegador se detuvo. Abre SafeNav de nuevo.')
        $Form.Close()
      })
    }
  })

  $script:Pronto = $true
  if ($Pendente) { Ir-Para $Pendente } else { Ir-Inicio }
}

$Form.add_Shown({
  try { Iniciar }
  catch {
    [void](Mensagem 'SafeNav could not start.' 'O SafeNav não abriu.' 'SafeNav no pudo abrir.' -Detalhe $_.Exception.Message)
    $Form.Close()
  }
})
$Form.add_FormClosing({ $script:Pronto = $false; $Relogio.Stop(); $Web.Dispose() })

[Windows.Forms.Application]::Run($Form)

# Solta a trava antes da limpeza: da para abrir o SafeNav de novo na hora
$Mutex.ReleaseMutex(); $Mutex.Close()

# Fechou: apaga tudo da sessao (o motor leva uns segundos para soltar os arquivos)
for ($i = 0; $i -lt 40 -and (Test-Path $Sessao); $i++) {
  Remove-Item $Sessao -Recurse -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 250
}
# O Windows guarda os nomes dos sites visitados no cache de DNS (ipconfig /displaydns mostra). Limpa.
& "$env:SystemRoot\System32\ipconfig.exe" /flushdns | Out-Null
