#requires -Version 5.1
<#
  SafeNav - navegador minimo para ver video.
  Motor: Microsoft Edge WebView2 (Chromium do proprio Windows).
  Abrir: dois cliques em SafeNav.bat.   Depurar: SafeNav.ps1 -Depurar (liga F12 e mostra erros).
#>
param([switch]$Depurar)

$ErrorActionPreference = 'Stop'
$Raiz = $PSScriptRoot
$Lib  = Join-Path $Raiz 'lib'
$Ui   = Join-Path $Raiz 'ui'
$UrlInicio = 'https://safenav.local/inicio.html'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

function Mostrar-Erro([string]$msg) {
  [void][System.Windows.Forms.MessageBox]::Show($msg, 'SafeNav', 'OK', 'Error')
}

# ====================================================================== uma instancia so
$criouMutex = $false
$Mutex = New-Object System.Threading.Mutex($true, 'Local\SafeNav.Instancia', [ref]$criouMutex)
if (-not $criouMutex) {
  [void][System.Windows.Forms.MessageBox]::Show('O SafeNav ja esta aberto. Uma tela so.', 'SafeNav', 'OK', 'Information')
  exit
}

# ====================================================================== instalacao na 1a vez
$dllCore = Join-Path $Lib 'Microsoft.Web.WebView2.Core.dll'
$dllForms = Join-Path $Lib 'Microsoft.Web.WebView2.WinForms.dll'
$Arq = switch ($env:PROCESSOR_ARCHITECTURE) { 'ARM64' { 'arm64' } 'x86' { 'x86' } default { 'x64' } }
$dirLoader = Join-Path $Lib $Arq
if (-not ((Test-Path $dllCore) -and (Test-Path $dllForms) -and (Test-Path (Join-Path $dirLoader 'WebView2Loader.dll')))) {
  $p = Start-Process -FilePath 'powershell.exe' -Wait -PassThru -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f (Join-Path $Raiz 'Instalar.ps1')))
  if ($p.ExitCode -ne 0 -or -not (Test-Path $dllCore)) {
    Mostrar-Erro 'A instalacao nao terminou. Rode Instalar.ps1 e veja a mensagem de erro.'
    exit 1
  }
}

Add-Type -Path $dllCore
Add-Type -Path $dllForms
[Microsoft.Web.WebView2.Core.CoreWebView2Environment]::SetLoaderDllFolderPath($dirLoader)

try { [void][Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString() }
catch {
  Mostrar-Erro 'O motor WebView2 (Edge) nao esta instalado. Rode Instalar.ps1.'
  exit 1
}

# ====================================================================== config
$Cfg = Get-Content (Join-Path $Raiz 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $Cfg.busca) { $Cfg | Add-Member -Force -NotePropertyName busca -NotePropertyValue 'https://duckduckgo.com/?q={q}&kae=d&k1=-1' }

# ====================================================================== listas de bloqueio
$Bloqueio   = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$Permitidos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)

function Ler-ListaPequena([string]$arquivo, $set) {
  if (-not (Test-Path $arquivo)) { return }
  foreach ($linha in [IO.File]::ReadAllLines($arquivo)) {
    $t = $linha.Trim()
    if ($t.Length -eq 0 -or $t[0] -eq '#') { continue }
    $i = $t.IndexOfAny([char[]]@(' ', "`t"))
    if ($i -gt 0) { $t = $t.Substring($i).Trim() }
    if ($t.StartsWith('*.')) { $t = $t.Substring(2) }
    [void]$set.Add($t.ToLowerInvariant())
  }
}

$listaGrande = Join-Path $Raiz 'listas\baixadas\combinado.txt'
if (Test-Path $listaGrande) { $Bloqueio.UnionWith([string[]][IO.File]::ReadAllLines($listaGrande)) }
Ler-ListaPequena (Join-Path $Raiz 'listas\base.txt') $Bloqueio
Ler-ListaPequena (Join-Path $Raiz 'listas\meus-bloqueios.txt') $Bloqueio
Ler-ListaPequena (Join-Path $Raiz 'listas\permitidos.txt') $Permitidos

# listas velhas: atualiza em segundo plano (vale na proxima abertura)
$dias = 3; if ($Cfg.atualizar_listas_dias) { $dias = [int]$Cfg.atualizar_listas_dias }
if ($dias -gt 0 -and ((-not (Test-Path $listaGrande)) -or ((Get-Item $listaGrande).LastWriteTime -lt (Get-Date).AddDays(-$dias)))) {
  try {
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f (Join-Path $Raiz 'Instalar.ps1')), '-Listas', '-Silencioso') | Out-Null
  } catch {}
}

# pedacos de URL que sao anuncio em qualquer dominio
$Padroes = @('popunder', 'pop-under', 'clickunder', '/prebid', 'adsbygoogle', '/pagead/')

$SufixosDuplos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
@('com.br', 'net.br', 'org.br', 'gov.br', 'edu.br', 'art.br', 'blog.br', 'app.br', 'tv.br', 'eco.br', 'online.br',
  'co.uk', 'org.uk', 'ac.uk', 'com.ar', 'com.mx', 'com.au', 'co.jp', 'co.in', 'com.tr', 'com.co', 'co.za', 'com.pt') |
  ForEach-Object { [void]$SufixosDuplos.Add($_) }

function Obter-Host([string]$url) {
  $u = $null
  if ([Uri]::TryCreate($url, [UriKind]::Absolute, [ref]$u)) { return $u.Host.ToLowerInvariant() }
  return ''
}

function Dominio-Base([string]$h) {
  if (-not $h) { return '' }
  $p = $h.Split('.')
  if ($p.Count -le 2) { return $h }
  $ult2 = $p[-2] + '.' + $p[-1]
  if ($SufixosDuplos.Contains($ult2)) { return $p[-3] + '.' + $ult2 }
  return $ult2
}

# a entrada mais especifica ganha: permitidos.txt x listas de bloqueio
function Esta-Bloqueado([string]$h) {
  $x = $h
  while ($x) {
    if ($Permitidos.Contains($x)) { return $false }
    if ($Bloqueio.Contains($x)) { return $true }
    $i = $x.IndexOf('.')
    if ($i -lt 0) { break }
    $x = $x.Substring($i + 1)
  }
  return $false
}

function Tem-Padrao([string]$url) {
  foreach ($p in $Padroes) { if ($url.IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true } }
  return $false
}

# ====================================================================== estado da sessao (so memoria)
$script:Ambiente      = $null
$script:Core          = $null
$script:Bloqueados    = 0
$script:ContadorSujo  = $true
$script:SiteAtual     = ''
$script:UltimoPopup   = [DateTime]::MinValue
$script:UltimoAviso   = [DateTime]::MinValue
$script:AcaoAviso     = $null
$script:DestinoBloqueado = ''
$script:ProcVpn       = $null
$script:VpnTexto      = 'sem VPN'
$script:EstadoJanela  = 'Normal'
$script:Quadros       = New-Object System.Collections.ArrayList
$script:HostsDoUsuario = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$script:SitesLiberados = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$DadosTemp = Join-Path ([IO.Path]::GetTempPath()) ('SafeNav-' + [Guid]::NewGuid().ToString('N'))

# restos de sessao anterior que fechou errado
Get-ChildItem ([IO.Path]::GetTempPath()) -Directory -Filter 'SafeNav-*' -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notlike 'SafeNav-instalar-*' } |
  ForEach-Object { Remove-Item $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }

# ====================================================================== nativo (DPI, barra escura, placeholder)
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SNNativo {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, string l);
  [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);
}
'@
[void][SNNativo]::SetProcessDPIAware()
[System.Windows.Forms.Application]::EnableVisualStyles()

$gTela = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$Escala = $gTela.DpiX / 96.0
$gTela.Dispose()
function px([double]$n) { return [int][Math]::Round($n * $Escala) }

# ====================================================================== cores (newsovie + vermelho)
function Cor([string]$hex) { return [System.Drawing.ColorTranslator]::FromHtml($hex) }
$C_Escuro  = Cor '#090D12'
$C_Claro   = Cor '#F4F2EE'
$C_Quente  = Cor '#E5352B'
$C_Apoio   = Cor '#6E7F8D'
$C_Campo   = Cor '#121820'
$C_Linha   = Cor '#1E2731'

$FonteUi    = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$FonteCampo = New-Object System.Drawing.Font('Segoe UI', 11)
$FonteLogo  = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)

# ====================================================================== janela
$Form = New-Object System.Windows.Forms.Form
$Form.Text = 'SafeNav'
$Form.BackColor = $C_Escuro
$Form.StartPosition = 'CenterScreen'
$Form.Size = New-Object System.Drawing.Size((px 1280), (px 800))
$Form.MinimumSize = New-Object System.Drawing.Size((px 640), (px 420))
$Form.KeyPreview = $true

# icone: a diagonal vermelha
$bmpIcone = New-Object System.Drawing.Bitmap 64, 64
$gi = [System.Drawing.Graphics]::FromImage($bmpIcone)
$gi.SmoothingMode = 'AntiAlias'
$gi.Clear($C_Escuro)
$pincel = New-Object System.Drawing.SolidBrush($C_Quente)
$gi.FillPolygon($pincel, [System.Drawing.PointF[]]@(
  (New-Object System.Drawing.PointF(14, 60)), (New-Object System.Drawing.PointF(36, 4)),
  (New-Object System.Drawing.PointF(50, 4)), (New-Object System.Drawing.PointF(28, 60))))
$gi.Dispose()
$Form.Icon = [System.Drawing.Icon]::FromHandle($bmpIcone.GetHicon())

$Form.add_HandleCreated({
  param($s, $e)
  try {
    $um = 1;                  [void][SNNativo]::DwmSetWindowAttribute($s.Handle, 20, [ref]$um, 4)   # titulo escuro
    $cap = 0x00120D09;        [void][SNNativo]::DwmSetWindowAttribute($s.Handle, 35, [ref]$cap, 4)  # cor #090D12 (Win11)
    $txt = 0x00EEF2F4;        [void][SNNativo]::DwmSetWindowAttribute($s.Handle, 36, [ref]$txt, 4)  # texto #F4F2EE
    $borda = 0x00120D09;      [void][SNNativo]::DwmSetWindowAttribute($s.Handle, 34, [ref]$borda, 4)
  } catch {}
})

# ---------------------------------------------------------------------- barra
$Barra = New-Object System.Windows.Forms.Panel
$Barra.Dock = 'Top'
$Barra.Height = px 54
$Barra.BackColor = $C_Escuro
$Barra.Padding = New-Object System.Windows.Forms.Padding((px 12), (px 9), (px 12), (px 9))
$Barra.add_Paint({
  param($s, $e)
  $caneta = New-Object System.Drawing.Pen($C_Linha, 1)
  $e.Graphics.DrawLine($caneta, 0, $s.Height - 1, $s.Width, $s.Height - 1)
  $caneta.Dispose()
})

function Novo-Botao([string]$texto, [int]$largura, [string]$dica) {
  $b = New-Object System.Windows.Forms.Label
  $b.Text = $texto
  $b.Dock = 'Left'
  $b.Width = px $largura
  $b.TextAlign = 'MiddleCenter'
  $b.ForeColor = $C_Claro
  $b.BackColor = $C_Escuro
  $b.Font = $FonteUi
  $b.Cursor = [System.Windows.Forms.Cursors]::Hand
  $b.add_MouseEnter({ param($s, $e) $s.ForeColor = $C_Quente })
  $b.add_MouseLeave({ param($s, $e) if ($s.Tag -ne 'fixo') { $s.ForeColor = $C_Claro } })
  if ($dica) { $script:Dicas.SetToolTip($b, $dica) }
  return $b
}
$script:Dicas = New-Object System.Windows.Forms.ToolTip

# logo
$Logo = New-Object System.Windows.Forms.Panel
$Logo.Dock = 'Left'
$Logo.Width = px 132
$Logo.Cursor = [System.Windows.Forms.Cursors]::Hand
$Logo.add_Paint({
  param($s, $e)
  $g = $e.Graphics
  $g.SmoothingMode = 'AntiAlias'
  $h = $s.Height
  $br = New-Object System.Drawing.SolidBrush($C_Quente)
  $g.FillPolygon($br, [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF((px 2), ($h * 0.80))), (New-Object System.Drawing.PointF((px 10), ($h * 0.20))),
    (New-Object System.Drawing.PointF((px 15), ($h * 0.20))), (New-Object System.Drawing.PointF((px 7), ($h * 0.80)))))
  $tam = [System.Windows.Forms.TextRenderer]::MeasureText($g, 'SafeNav', $FonteLogo, [System.Drawing.Size]::Empty, 'NoPadding')
  $y = [int](($h - $tam.Height) / 2)
  [System.Windows.Forms.TextRenderer]::DrawText($g, 'SafeNav', $FonteLogo, (New-Object System.Drawing.Point((px 22), $y)), $C_Claro, 'NoPadding')
  [System.Windows.Forms.TextRenderer]::DrawText($g, '.', $FonteLogo, (New-Object System.Drawing.Point(((px 22) + $tam.Width), $y)), $C_Quente, 'NoPadding')
  $br.Dispose()
})

$BtnInicio = Novo-Botao 'Inicio' 70 'Voltar para o inicio'
$BtnInicio.Text = "In$([char]0xED)cio"

# campo de pesquisa / endereco
$CampoFundo = New-Object System.Windows.Forms.Panel
$CampoFundo.Dock = 'Fill'
$CampoFundo.BackColor = $C_Escuro
$CampoFundo.Padding = New-Object System.Windows.Forms.Padding((px 10), 0, (px 14), 0)
$CampoCaixa = New-Object System.Windows.Forms.Panel
$CampoCaixa.Dock = 'Fill'
$CampoCaixa.BackColor = $C_Campo
$CampoFundo.Controls.Add($CampoCaixa)

$Txt = New-Object System.Windows.Forms.TextBox
$Txt.BorderStyle = 'None'
$Txt.BackColor = $C_Campo
$Txt.ForeColor = $C_Claro
$Txt.Font = $FonteCampo
$CampoCaixa.Controls.Add($Txt)
$CampoCaixa.add_Resize({
  $Txt.Left = px 14
  $Txt.Width = [Math]::Max(10, $CampoCaixa.Width - (px 28))
  $Txt.Top = [int](($CampoCaixa.Height - $Txt.Height) / 2)
})
$CampoCaixa.add_Paint({
  param($s, $e)
  $cor = $C_Linha; if ($Txt.Focused) { $cor = $C_Quente }
  $br = New-Object System.Drawing.SolidBrush($cor)
  $e.Graphics.FillRectangle($br, 0, $s.Height - (px 2), $s.Width, (px 2))
  $br.Dispose()
})
$Txt.add_GotFocus({ $CampoCaixa.Invalidate(); $Txt.BeginInvoke([Action]{ $Txt.SelectAll() }) | Out-Null })
$Txt.add_LostFocus({ $CampoCaixa.Invalidate() })
$Txt.add_HandleCreated({
  try { [void][SNNativo]::SendMessage($Txt.Handle, 0x1501, [IntPtr]1, "Pesquisar no DuckDuckGo ou digitar endere$([char]0xE7)o") } catch {}
})

$BtnLimpar = Novo-Botao 'Limpar tela' 96 'Tira da tela pop-up, banner fixo, falso login e overlay. Nao mexe no player.'
$BtnLimpar.Dock = 'Right'

$LblEscudo = New-Object System.Windows.Forms.Label
$LblEscudo.Dock = 'Right'
$LblEscudo.Width = px 150
$LblEscudo.TextAlign = 'MiddleCenter'
$LblEscudo.Font = $FonteUi
$LblEscudo.ForeColor = $C_Apoio
$LblEscudo.Cursor = [System.Windows.Forms.Cursors]::Hand
$script:Dicas.SetToolTip($LblEscudo, 'Anuncios e rastreadores bloqueados nesta sessao. Clique para desligar/ligar o bloqueio SO neste site (vale ate fechar).')

$LblVpn = New-Object System.Windows.Forms.Label
$LblVpn.Dock = 'Right'
$LblVpn.Width = px 92
$LblVpn.TextAlign = 'MiddleRight'
$LblVpn.Font = $FonteUi
$LblVpn.ForeColor = $C_Apoio
$LblVpn.Text = 'sem VPN'

# ordem do Dock: o ultimo adicionado encosta na borda
$Barra.Controls.Add($CampoFundo)
$Barra.Controls.Add($BtnLimpar)
$Barra.Controls.Add($LblEscudo)
$Barra.Controls.Add($LblVpn)
$Barra.Controls.Add($BtnInicio)
$Barra.Controls.Add($Logo)

# ---------------------------------------------------------------------- navegador
$Wv = New-Object Microsoft.Web.WebView2.WinForms.WebView2
$Wv.Dock = 'Fill'
$Wv.DefaultBackgroundColor = $C_Escuro

# ---------------------------------------------------------------------- aviso flutuante
$Aviso = New-Object System.Windows.Forms.Label
$Aviso.AutoSize = $true
$Aviso.Visible = $false
$Aviso.BackColor = $C_Campo
$Aviso.ForeColor = $C_Claro
$Aviso.Font = $FonteUi
$Aviso.Padding = New-Object System.Windows.Forms.Padding((px 14), (px 9), (px 14), (px 9))
$Aviso.add_Paint({
  param($s, $e)
  $br = New-Object System.Drawing.SolidBrush($C_Quente)
  $e.Graphics.FillRectangle($br, 0, 0, (px 4), $s.Height)
  $br.Dispose()
})
$TimerAviso = New-Object System.Windows.Forms.Timer
$TimerAviso.Interval = 3200
$TimerAviso.add_Tick({ $TimerAviso.Stop(); $Aviso.Visible = $false; $script:AcaoAviso = $null })
$Aviso.add_Click({
  $acao = $script:AcaoAviso
  $TimerAviso.Stop(); $Aviso.Visible = $false; $script:AcaoAviso = $null
  if ($acao) { & $acao }
})

$Form.Controls.Add($Wv)
$Form.Controls.Add($Barra)
$Form.Controls.Add($Aviso)

function Avisar([string]$texto, [scriptblock]$acao = $null, [switch]$Forcar) {
  $agora = [DateTime]::UtcNow
  if (-not $Forcar -and ($agora - $script:UltimoAviso).TotalMilliseconds -lt 1200) { return }
  $script:UltimoAviso = $agora
  $script:AcaoAviso = $acao
  $Aviso.Text = $texto
  $Aviso.Cursor = $(if ($acao) { [System.Windows.Forms.Cursors]::Hand } else { [System.Windows.Forms.Cursors]::Default })
  $Aviso.Visible = $true
  $Aviso.Left = [int](($Form.ClientSize.Width - $Aviso.Width) / 2)
  $Aviso.Top = $Form.ClientSize.Height - $Aviso.Height - (px 28)
  $Aviso.BringToFront()
  $TimerAviso.Stop(); $TimerAviso.Start()
}

# contador de bloqueios (atualiza no maximo 3x por segundo)
$TimerContador = New-Object System.Windows.Forms.Timer
$TimerContador.Interval = 350
$TimerContador.add_Tick({
  if (-not $script:ContadorSujo) { return }
  $script:ContadorSujo = $false
  if ($script:SiteAtual -and $script:SitesLiberados.Contains($script:SiteAtual)) {
    $LblEscudo.Text = 'bloqueio OFF aqui'
    $LblEscudo.ForeColor = $C_Quente
  } else {
    $LblEscudo.Text = ('{0:N0} bloqueados' -f $script:Bloqueados)
    $LblEscudo.ForeColor = $C_Apoio
  }
})
$TimerContador.Start()

function Contar-Bloqueio { $script:Bloqueados++; $script:ContadorSujo = $true }

# ====================================================================== navegacao
function Ir-Inicio {
  if ($script:Core) { $script:Core.Navigate($UrlInicio) }
  $Txt.Text = ''
}

function Ir-Para([string]$texto) {
  $t = "$texto".Trim()
  if (-not $t) { Ir-Inicio; return }
  if ($t -match '^(?i)https?://') { $url = $t }
  elseif ($t -notmatch '\s' -and $t -match '^(?i)[a-z0-9.-]+\.[a-z]{2,}(:\d+)?(/.*)?$') { $url = 'https://' + $t }
  else { $url = $Cfg.busca.Replace('{q}', [Uri]::EscapeDataString($t)) }
  $h = Obter-Host $url
  if ($h) { [void]$script:HostsDoUsuario.Add($h) }   # o que voce digitou nunca e bloqueado
  if ($script:Core) { $script:Core.Navigate($url) }
  $Wv.Focus() | Out-Null
}

$Txt.add_KeyDown({
  param($s, $e)
  if ($e.KeyCode -eq 'Enter') { $e.SuppressKeyPress = $true; Ir-Para $Txt.Text }
  elseif ($e.KeyCode -eq 'Escape') { $e.SuppressKeyPress = $true; if ($script:Core) { $Txt.Text = $script:Core.Source }; $Wv.Focus() | Out-Null }
})
$BtnInicio.add_Click({ Ir-Inicio })
$Logo.add_Click({ Ir-Inicio })

$BtnLimpar.add_Click({
  if (-not $script:Core) { return }
  $js = 'window.__snLimpar ? window.__snLimpar() : 0'
  try { [void]$script:Core.ExecuteScriptAsync($js) } catch {}
  foreach ($q in @($script:Quadros)) {
    try { if (-not $q.IsDestroyed()) { [void]$q.ExecuteScriptAsync($js) } } catch {}
  }
  Avisar 'Tela limpa.' -Forcar
})

$LblEscudo.add_Click({
  if (-not $script:SiteAtual -or -not $script:Core) { return }
  if ($script:SitesLiberados.Contains($script:SiteAtual)) {
    [void]$script:SitesLiberados.Remove($script:SiteAtual)
    Avisar "Bloqueio ligado em $($script:SiteAtual)." -Forcar
  } else {
    [void]$script:SitesLiberados.Add($script:SiteAtual)
    Avisar "Bloqueio desligado em $($script:SiteAtual) ate fechar o SafeNav." -Forcar
  }
  $script:ContadorSujo = $true
  $script:Core.Reload()
})

# atalhos quando o foco esta na barra (dentro da pagina o WebView2 cuida)
$Form.add_KeyDown({
  param($s, $e)
  if ($e.Control -and $e.KeyCode -eq 'L') { $Txt.Focus() | Out-Null; $e.SuppressKeyPress = $true }
  elseif ($e.Alt -and $e.KeyCode -eq 'Home') { Ir-Inicio; $e.SuppressKeyPress = $true }
})

function Alternar-TelaCheia([bool]$cheia) {
  if ($cheia) {
    $script:EstadoJanela = $Form.WindowState
    $Barra.Visible = $false
    $Form.FormBorderStyle = 'None'
    if ($Form.WindowState -eq 'Maximized') { $Form.WindowState = 'Normal' }
    $Form.WindowState = 'Maximized'
  } else {
    $Form.FormBorderStyle = 'Sizable'
    $Form.WindowState = $script:EstadoJanela
    $Barra.Visible = $true
  }
}

# ====================================================================== VPN
function Esperar-Ms([int]$ms) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt $ms) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 15 }
}

function Ler-Exato($fluxo, [byte[]]$buf, [int]$n) {
  $lidos = 0
  while ($lidos -lt $n) {
    $r = $fluxo.Read($buf, $lidos, $n - $lidos)
    if ($r -le 0) { break }
    $lidos += $r
  }
  return $lidos
}

# confere se o tunel WARP passa trafego de verdade (handshake SOCKS5 ate cloudflare.com:443)
function Testar-Socks([int]$porta) {
  $c = New-Object System.Net.Sockets.TcpClient
  try {
    $ar = $c.BeginConnect('127.0.0.1', $porta, $null, $null)
    if (-not $ar.AsyncWaitHandle.WaitOne(1500)) { return $false }
    $c.EndConnect($ar)
    $f = $c.GetStream()
    $f.ReadTimeout = 6000; $f.WriteTimeout = 2000
    $f.Write([byte[]](5, 1, 0), 0, 3)
    $r = New-Object byte[] 2
    if ((Ler-Exato $f $r 2) -ne 2 -or $r[0] -ne 5 -or $r[1] -ne 0) { return $false }
    $nome = [Text.Encoding]::ASCII.GetBytes('cloudflare.com')
    $pedido = [byte[]](@(5, 1, 0, 3, $nome.Length) + $nome + @(1, 187))   # porta 443
    $f.Write($pedido, 0, $pedido.Length)
    $resp = New-Object byte[] 4
    if ((Ler-Exato $f $resp 4) -ne 4) { return $false }
    return ($resp[1] -eq 0)
  } catch { return $false } finally { $c.Close() }
}

function Parar-Vpn {
  if ($script:ProcVpn) {
    try { if (-not $script:ProcVpn.HasExited) { $script:ProcVpn.Kill() } } catch {}
    $script:ProcVpn = $null
  }
}

# devolve o endereco do proxy, '' se a VPN esta desligada; lanca erro se ligada e falhou
function Iniciar-Vpn {
  if (-not $Cfg.vpn -or -not $Cfg.vpn.ativo) { return '' }
  $modo = "$($Cfg.vpn.modo)".ToLowerInvariant()
  if ($modo -eq 'proxy') {
    if (-not $Cfg.vpn.proxy) { throw 'vpn.modo = proxy, mas vpn.proxy esta vazio no config.json.' }
    $script:VpnTexto = 'proxy'
    return [string]$Cfg.vpn.proxy
  }

  $dir = Join-Path $Raiz 'vpn'
  $wp = Join-Path $dir 'wireproxy.exe'
  $perfil = Join-Path $dir 'wgcf-profile.conf'
  if (-not ((Test-Path $wp) -and (Test-Path $perfil))) {
    $p = Start-Process -FilePath 'powershell.exe' -Wait -PassThru -ArgumentList @(
      '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f (Join-Path $Raiz 'Instalar.ps1')), '-Vpn')
    if ($p.ExitCode -ne 0 -or -not (Test-Path $perfil)) { throw 'A instalacao da VPN falhou.' }
  }

  # wireproxy esquecido aberto por uma sessao que caiu
  Get-Process -Name wireproxy -ErrorAction SilentlyContinue | Where-Object {
    try { $_.Path -eq $wp } catch { $false }
  } | ForEach-Object { try { $_.Kill() } catch {} }

  $porta = 40000; if ($Cfg.vpn.porta) { $porta = [int]$Cfg.vpn.porta }
  $conf = Join-Path $dir 'wireproxy.conf'
  $texto = "WGConfig = $($perfil.Replace('\', '/'))`r`n`r`n[Socks5]`r`nBindAddress = 127.0.0.1:$porta`r`n"
  [IO.File]::WriteAllText($conf, $texto, (New-Object System.Text.UTF8Encoding($false)))

  $script:ProcVpn = Start-Process -FilePath $wp -ArgumentList @('-c', ('"{0}"' -f $conf)) -WorkingDirectory $dir -WindowStyle Hidden -PassThru
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.ElapsedMilliseconds -lt 20000) {
    if ($script:ProcVpn.HasExited) { break }
    if (Testar-Socks $porta) { $script:VpnTexto = 'VPN WARP'; return "socks5://127.0.0.1:$porta" }
    Esperar-Ms 400
  }
  Parar-Vpn
  throw 'O tunel WARP nao conectou (rede pode bloquear WireGuard/UDP, ou a Cloudflare recusou).'
}

# ====================================================================== inicializacao do WebView2
function Aguardar($tarefa, [int]$limiteMs = 60000) {
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while (-not $tarefa.IsCompleted) {
    [System.Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 10
    if ($sw.ElapsedMilliseconds -gt $limiteMs) { throw 'Tempo esgotado esperando o WebView2.' }
  }
  if ($tarefa.IsFaulted) { throw $tarefa.Exception.GetBaseException() }
  if ($tarefa.GetType().IsGenericType) { return $tarefa.Result }
}

function Definir($obj, [string]$prop, $valor) {
  try { $obj.$prop = $valor } catch { if ($Depurar) { Write-Host "nao suportado: $prop" } }
}

function Ligar([string]$evento, [scriptblock]$acao) {
  try { $script:Core."add_$evento"($acao) } catch { if ($Depurar) { Write-Host "evento nao suportado: $evento" } }
}

function Iniciar-Navegador {
  # 1. VPN antes do motor: o proxy entra como argumento do Chromium
  $proxy = ''
  try {
    if ($Cfg.vpn -and $Cfg.vpn.ativo) { Avisar 'Conectando a VPN...' -Forcar; $Form.Refresh() }
    $proxy = Iniciar-Vpn
  } catch {
    $r = [System.Windows.Forms.MessageBox]::Show("$($_.Exception.Message)`n`nAbrir SEM VPN?", 'SafeNav - VPN', 'YesNo', 'Warning')
    if ($r -ne 'Yes') { $Form.Close(); return }
    $proxy = ''
    $script:VpnTexto = 'sem VPN'
  }
  $LblVpn.Text = $script:VpnTexto
  if ($proxy) { $LblVpn.ForeColor = $C_Quente } else { $LblVpn.ForeColor = $C_Apoio }

  # 2. argumentos do Chromium: menos rede de fundo, sem WebRTC fora do proxy
  $argumentos = @(
    '--disable-features=Translate,MediaRouter,OptimizationHints,AutofillServerCommunication,msSmartScreenProtection,msEdgeShoppingUI',
    '--disable-background-networking',
    '--disable-domain-reliability',
    '--disable-breakpad',
    '--disable-sync',
    '--no-pings',
    '--force-webrtc-ip-handling-policy=disable_non_proxied_udp'
  )
  if ($proxy) { $argumentos += "--proxy-server=$proxy" }

  $opcoes = New-Object Microsoft.Web.WebView2.Core.CoreWebView2EnvironmentOptions
  $opcoes.AdditionalBrowserArguments = ($argumentos -join ' ')
  if ($Cfg.extensoes) { Definir $opcoes 'AreBrowserExtensionsEnabled' $true }

  $script:Ambiente = Aguardar ([Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null, $DadosTemp, $opcoes))
  $oc = $script:Ambiente.CreateCoreWebView2ControllerOptions()
  Definir $oc 'IsInPrivateModeEnabled' $true    # cookies, cache e historico so na memoria
  Definir $oc 'ProfileName' 'safenav'
  Aguardar ($Wv.EnsureCoreWebView2Async($script:Ambiente, $oc)) | Out-Null
  $script:Core = $Wv.CoreWebView2
  $core = $script:Core

  # 3. ajustes: nada salvo, nada de ferramenta inutil
  $st = $core.Settings
  Definir $st 'AreDevToolsEnabled' ([bool]$Depurar)
  Definir $st 'IsStatusBarEnabled' $false
  Definir $st 'IsPasswordAutosaveEnabled' $false
  Definir $st 'IsGeneralAutofillEnabled' $false
  Definir $st 'AreDefaultScriptDialogsEnabled' $false
  Definir $st 'AreHostObjectsAllowed' $false
  Definir $st 'IsReputationCheckingRequired' $false
  Definir $st 'IsSwipeNavigationEnabled' $false
  Definir $st 'IsZoomControlEnabled' $true
  Definir $st 'IsBuiltInErrorPageEnabled' $true

  $perfil = $core.Profile
  $nivel = 'Strict'; if ("$($Cfg.rastreamento)" -eq 'equilibrado') { $nivel = 'Balanced' }
  Definir $perfil 'PreferredTrackingPreventionLevel' $nivel
  Definir $perfil 'PreferredColorScheme' 'Dark'
  Definir $perfil 'IsPasswordAutosaveEnabled' $false
  Definir $perfil 'IsGeneralAutofillEnabled' $false

  $core.SetVirtualHostNameToFolderMapping('safenav.local', $Ui, 'Deny')

  # 4. script de protecao em toda pagina e iframe
  $js = [IO.File]::ReadAllText((Join-Path $Ui 'protecao.js'))
  $cfgJs = @{ webrtc = [bool]$Cfg.bloquear_webrtc; cor = '#E5352B' } | ConvertTo-Json -Compress
  $js = [regex]::Replace($js, '/\*SN_CFG\*/.*?/\*FIM_CFG\*/', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $cfgJs })
  Aguardar ($core.AddScriptToExecuteOnDocumentCreatedAsync($js)) | Out-Null

  # 5. bloqueio de rede: toda requisicao passa por aqui
  try { $core.AddWebResourceRequestedFilter('*', 'All', 'All') } catch { $core.AddWebResourceRequestedFilter('*', 'All') }

  Ligar 'WebResourceRequested' {
    param($s, $e)
    try {
      $url = $e.Request.Uri
      if (-not $url.StartsWith('http', [StringComparison]::OrdinalIgnoreCase)) { return }
      $h = Obter-Host $url
      if (-not $h -or $h -eq 'safenav.local') { return }
      if ($script:SiteAtual -and $script:SitesLiberados.Contains($script:SiteAtual)) { return }
      if ($script:HostsDoUsuario.Contains($h)) { return }
      if ((Esta-Bloqueado $h) -or (Tem-Padrao $url)) {
        $e.Response = $script:Ambiente.CreateWebResourceResponse($null, 403, 'Blocked', 'Content-Type: text/plain')
        Contar-Bloqueio
      }
    } catch {}
  }

  # 6. uma tela so: nenhuma janela nova. Link do proprio site abre aqui mesmo.
  Ligar 'NewWindowRequested' {
    param($s, $e)
    try {
      $e.Handled = $true
      $script:UltimoPopup = [DateTime]::UtcNow
      $alvo = "$($e.Uri)"
      $h = Obter-Host $alvo
      $mesmoSite = $h -and $script:SiteAtual -and ((Dominio-Base $h) -eq $script:SiteAtual)
      if ($e.IsUserInitiated -and $mesmoSite -and $alvo -match '^(?i)https?://' -and -not (Esta-Bloqueado $h)) {
        $s.Navigate($alvo)
      } else {
        Contar-Bloqueio
        Avisar 'Pop-up bloqueado.'
      }
    } catch {}
  }

  # 7. redirecionamento de anuncio na aba principal
  Ligar 'NavigationStarting' {
    param($s, $e)
    try {
      $url = "$($e.Uri)"
      if ($url -match '^(?i)(file:|ms-[a-z-]+:|javascript:)') { $e.Cancel = $true; return }
      $h = Obter-Host $url
      if (-not $h -or $h -eq 'safenav.local') { return }
      if ($script:HostsDoUsuario.Contains($h)) { return }
      $base = Dominio-Base $h
      $liberado = $script:SiteAtual -and $script:SitesLiberados.Contains($script:SiteAtual)
      $tipo = ''; try { $tipo = "$($e.NavigationKind)" } catch {}
      if ($tipo -eq 'BackOrForward' -or $tipo -eq 'Reload') { return }

      $bloquear = $false
      if (-not $liberado -and (Esta-Bloqueado $h)) { $bloquear = $true }
      # assinatura de pop-under: abriu janela e, logo depois, tenta trocar a aba de site
      elseif ($script:SiteAtual -and $base -ne $script:SiteAtual -and
              ([DateTime]::UtcNow - $script:UltimoPopup).TotalMilliseconds -lt 2500) { $bloquear = $true }

      if ($bloquear) {
        $e.Cancel = $true
        Contar-Bloqueio
        $script:DestinoBloqueado = $url
        Avisar "Redirecionamento bloqueado: $h   (clique aqui para seguir)" {
          $d = $script:DestinoBloqueado
          if ($d) { [void]$script:HostsDoUsuario.Add((Obter-Host $d)); $script:Core.Navigate($d) }
        } -Forcar
      }
    } catch {}
  }

  Ligar 'SourceChanged' {
    param($s, $e)
    try {
      $src = "$($s.Source)"
      $h = Obter-Host $src
      if ($h -eq 'safenav.local') { $script:SiteAtual = ''; if (-not $Txt.Focused) { $Txt.Text = '' } }
      else { $script:SiteAtual = Dominio-Base $h; if (-not $Txt.Focused) { $Txt.Text = $src } }
      $script:ContadorSujo = $true
    } catch {}
  }

  Ligar 'DocumentTitleChanged' {
    param($s, $e)
    try {
      $t = "$($s.DocumentTitle)"
      if ($t -and $t -ne 'SafeNav') { $Form.Text = "$t - SafeNav" } else { $Form.Text = 'SafeNav' }
    } catch {}
  }

  # 8. nada de download, nada de "salvar como", nada de abrir programa externo
  Ligar 'DownloadStarting' {
    param($s, $e)
    try { $e.Cancel = $true; $e.Handled = $true; Contar-Bloqueio; Avisar 'Download bloqueado. O SafeNav nao baixa nada.' -Forcar } catch {}
  }
  Ligar 'SaveAsUIShowing' { param($s, $e) try { $e.Cancel = $true } catch {} }
  Ligar 'LaunchingExternalUriScheme' { param($s, $e) try { $e.Cancel = $true; Avisar 'Tentativa de abrir programa externo bloqueada.' } catch {} }
  Ligar 'ScreenCaptureStarting' { param($s, $e) try { $e.Cancel = $true } catch {} }
  Ligar 'NotificationReceived' { param($s, $e) try { $e.Handled = $true } catch {} }

  # 9. permissoes: tudo negado (notificacao, camera, local, area de transferencia...)
  Ligar 'PermissionRequested' {
    param($s, $e)
    try {
      if ("$($e.PermissionKind)" -eq 'Autoplay') { $e.State = 'Allow' } else { $e.State = 'Deny' }
      $e.Handled = $true
    } catch {}
  }

  # 10. alert/confirm de "voce ganhou um premio": somem. "Sair do site?": sai.
  Ligar 'ScriptDialogOpening' {
    param($s, $e)
    try { if ("$($e.Kind)" -eq 'Beforeunload') { $e.Accept() } } catch {}
  }

  # 11. menu do botao direito sem "salvar", "abrir em nova janela", "imprimir"
  Ligar 'ContextMenuRequested' {
    param($s, $e)
    try {
      $manter = @('back', 'forward', 'reload', 'undo', 'redo', 'cut', 'copy', 'paste', 'pasteAndMatchStyle',
                  'selectAll', 'copyLinkLocation', 'copyImageLocation', 'loop', 'showAllControls', 'emoji')
      $itens = $e.MenuItems
      for ($i = $itens.Count - 1; $i -ge 0; $i--) {
        $it = $itens[$i]
        if ("$($it.Kind)" -eq 'Separator') { continue }
        if ($manter -notcontains $it.Name) { $itens.RemoveAt($i) }
      }
      for ($i = $itens.Count - 1; $i -ge 0; $i--) {
        $sep = "$($itens[$i].Kind)" -eq 'Separator'
        $ultimoOuDuplo = ($i -eq $itens.Count - 1) -or ($i -eq 0) -or ("$($itens[$i + 1].Kind)" -eq 'Separator')
        if ($sep -and $ultimoOuDuplo) { $itens.RemoveAt($i) }
      }
      if ($itens.Count -eq 0) { $e.Handled = $true }
    } catch {}
  }

  # 12. video em tela cheia = janela em tela cheia, sem barra
  Ligar 'ContainsFullScreenElementChanged' {
    param($s, $e)
    try { Alternar-TelaCheia ([bool]$s.ContainsFullScreenElement) } catch {}
  }

  # 13. iframes (para o botao Limpar tela alcancar o player embutido)
  $script:AoCriarQuadro = {
    param($s, $e)
    try {
      $q = $e.Frame
      [void]$script:Quadros.Add($q)
      $q.add_Destroyed({ param($f, $a) try { [void]$script:Quadros.Remove($f) } catch {} })
      try { $q.add_FrameCreated($script:AoCriarQuadro) } catch {}
    } catch {}
  }
  Ligar 'FrameCreated' $script:AoCriarQuadro

  # 14. pagina inicial conversa com o host (so ela)
  Ligar 'WebMessageReceived' {
    param($s, $e)
    try {
      if (-not "$($e.Source)".StartsWith('https://safenav.local/')) { return }
      $m = $e.WebMessageAsJson | ConvertFrom-Json
      switch ("$($m.acao)") {
        'buscar' { Ir-Para ([string]$m.q) }
        'abrir'  { Ir-Para ([string]$m.url) }
        'pronto' {
          $fav = @(); if ($Cfg.favoritos) { $fav = @($Cfg.favoritos) }
          $json = ConvertTo-Json -InputObject @{ favoritos = $fav } -Compress -Depth 4
          $s.PostWebMessageAsJson($json)
        }
      }
    } catch {}
  }

  # 15. extensoes (uBlock Origin Lite). Se o motor recusar, o bloqueio nativo segue.
  if ($Cfg.extensoes) {
    $pastaExt = Join-Path $Raiz 'extensoes'
    if (Test-Path $pastaExt) {
      foreach ($d in Get-ChildItem $pastaExt -Directory) {
        if (-not (Test-Path (Join-Path $d.FullName 'manifest.json'))) { continue }
        try { Aguardar ($perfil.AddBrowserExtensionAsync($d.FullName)) 20000 | Out-Null }
        catch { if ($Depurar) { Avisar "Extensao $($d.Name) nao carregou: $($_.Exception.Message)" -Forcar } }
      }
    }
  }

  $core.Navigate($UrlInicio)
  $script:ContadorSujo = $true
}

$Form.add_Shown({
  try { Iniciar-Navegador }
  catch {
    Mostrar-Erro ("O SafeNav nao conseguiu iniciar:`n`n" + $_.Exception.Message)
    $Form.Close()
  }
})

$Form.add_FormClosing({
  $TimerContador.Stop()
  $TimerAviso.Stop()
  try { $Wv.Dispose() } catch {}
  Parar-Vpn
})

# ====================================================================== roda
try {
  [System.Windows.Forms.Application]::Run($Form)
} finally {
  Parar-Vpn
  # apaga a pasta temporaria da sessao (o motor leva alguns segundos para soltar os arquivos)
  for ($i = 0; $i -lt 40 -and (Test-Path $DadosTemp); $i++) {
    Remove-Item $DadosTemp -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $DadosTemp) { Start-Sleep -Milliseconds 250 }
  }
  try { $Mutex.ReleaseMutex() } catch {}
  $Mutex.Dispose()
}
