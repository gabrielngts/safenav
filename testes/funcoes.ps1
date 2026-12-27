# Testa as funcoes de endereco e bloqueio do SafeNav.ps1, sem abrir janela. Rodar: powershell -File testes\funcoes.ps1
$erros = $null; $tokens = $null
$arquivo = Join-Path (Split-Path $PSScriptRoot) 'SafeNav.ps1'
$ast = [Management.Automation.Language.Parser]::ParseFile($arquivo, [ref]$tokens, [ref]$erros)
$falhas = 0
function Conferir($nome, $veio, $esperado) {
  if ("$veio" -eq "$esperado") { "ok     $nome" } else { $script:falhas++; "FALHOU $nome`n       veio '$veio', esperado '$esperado'" }
}
Conferir 'SafeNav.ps1 sem erro de sintaxe' $erros.Count 0

# Pega do arquivo so o que vai ser testado
$quero = 'Site-De', 'Host-De', 'Bloqueado', 'Endereco-De', '$Nivel2', '$Buscas'
$partes = $ast.FindAll({ param($a) ($a -is [Management.Automation.Language.FunctionDefinitionAst] -and $quero -contains $a.Name) -or
  ($a -is [Management.Automation.Language.AssignmentStatementAst] -and $quero -contains $a.Left.Extent.Text) }, $true)
foreach ($p in $partes) { . ([scriptblock]::Create($p.Extent.Text)) }
$Busca = 'DuckDuckGo'
$Bloqueio = New-Object 'System.Collections.Generic.HashSet[string]'; $Permitidos = New-Object 'System.Collections.Generic.HashSet[string]'
$Digitados = New-Object 'System.Collections.Generic.HashSet[string]'

$sites = [ordered]@{ 'www.globo.com.br' = 'globo.com.br'; 'globo.com.br' = 'globo.com.br'; 'a.b.site.com' = 'site.com'; 'www.bbc.co.uk' = 'bbc.co.uk'
  'www.ok.ru' = 'ok.ru'; 'm.ok.ru' = 'ok.ru'; 'www.uol.tv' = 'uol.tv'; 'joao.blog.br' = 'joao.blog.br'; 'localhost' = 'localhost' }
foreach ($h in $sites.Keys) { Conferir "site de $h" (Site-De $h) $sites[$h] }

$pesquisa = $Buscas[$Busca]
$enderecos = [ordered]@{ 'site.com' = 'https://site.com/'; 'site.com:8080' = 'https://site.com:8080/'; 'site.com?x=1' = 'https://site.com/?x=1'; 'site.com/a b' = "${pesquisa}site.com%2Fa%20b"
  'localhost:3000' = 'http://localhost:3000/'; '192.168.0.10:8080/v' = 'http://192.168.0.10:8080/v'; 'http://a.com/x' = 'http://a.com/x'
  'https://' = "${pesquisa}https%3A%2F%2F"; 'filme bom' = "${pesquisa}filme%20bom"; 'filme' = "${pesquisa}filme" }
foreach ($t in $enderecos.Keys) { Conferir "digitar '$t'" (Endereco-De $t) $enderecos[$t] }

[void]$Bloqueio.Add('anuncio.com'); [void]$Permitidos.Add('ok.anuncio.com')
Conferir 'bloqueia o dominio' (Bloqueado 'anuncio.com') $true
Conferir 'bloqueia o subdominio' (Bloqueado 'a.b.anuncio.com') $true
Conferir 'permitido ganha do bloqueado' (Bloqueado 'x.ok.anuncio.com') $false
Conferir 'nome parecido passa' (Bloqueado 'meuanuncio.com') $false
[void]$Digitados.Add('anuncio.com')
Conferir 'site digitado passa' (Bloqueado 'www.anuncio.com') $false

if ($falhas) { "`n$falhas falharam"; exit 1 }
"`ntodos passaram"
