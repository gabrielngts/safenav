# SafeNav.

Navegador para Windows feito só para ver vídeo: sem anúncio, sem pop-up, sem download e sem histórico.

É um arquivo só, [`SafeNav.ps1`](SafeNav.ps1), com o código aberto. Usa o motor do Microsoft Edge (WebView2), que já vem no Windows 10 e 11.

## Como usar

1. Baixe o `SafeNav.ps1` e coloque numa pasta.
2. Botão direito no arquivo > **Executar com o PowerShell**. Na primeira vez ele baixa o que precisa (alguns segundos).
   - Se o Windows mostrar o **aviso de segurança** (todo arquivo baixado da internet mostra), escolha **Executar uma vez** (*Run once* / *Ejecutar una vez*). Ele não volta a aparecer.
   - Para nem ver o aviso: botão direito no `SafeNav.ps1` > **Propriedades** > marque **Desbloquear** > **OK**.
3. Aparece o atalho **SafeNav** na pasta. Daí em diante abra por ele. Pode arrastar para a área de trabalho ou fixar na barra de tarefas.

Os textos seguem o idioma do Windows: português, espanhol ou inglês (qualquer outro idioma).

A pesquisa usa o DuckDuckGo. Na tela inicial dá para trocar para Google, Bing ou Brave, até fechar. Passe o mouse num vídeo e clique em **Isolar vídeo** para ver só o player em tela cheia.

Se mudar a pasta de lugar, rode o `SafeNav.ps1` de novo para o atalho se ajustar.

## O que ele bloqueia

- **Anúncio, rastreador e casa de aposta:** cerca de 500 mil domínios (listas [HaGeZi](https://github.com/hagezi/dns-blocklists)), cortados antes de carregar.
- **Pop-up:** nenhuma janela nova abre. Pop-up desenhado dentro da página (alerta gigante com X, GIF ou vídeo de anúncio, fundo escuro cobrindo a tela) é removido assim que aparece.
- **Redirecionamento:** o site não consegue mandar a aba para outro site. Só passa o que você digita ou um link de verdade que você clica.
- **YouTube:** tem bloqueio próprio, que tira os anúncios do player antes de tocar.
- **Escudo:** no canto direito da barra aparece quantas coisas foram bloqueadas na página.

## VPN

O botão **VPN ON/OFF** na barra liga e desliga o [Cloudflare WARP](https://one.one.one.one/): grátis, sem limite de dados, app oficial da Cloudflare.

- Precisa ter o WARP instalado. Se não tiver, o botão abre a página de download.
- O SafeNav não instala nem embute VPN. Só aperta o botão do WARP.
- Vale para o PC inteiro e continua ligada depois de fechar o SafeNav, até você desligar.
- Troca o seu IP e esconde do provedor os sites que você abre. Não é anonimato: a Cloudflare vê o tráfego.

## O que fica no seu PC

Só o programa, na pasta `SafeNav-dados`: as DLLs do WebView2 (Microsoft, com o hash conferido), a lista de bloqueio e o ícone.

Nenhum dado seu é guardado:
- Histórico, cookies e cache ficam numa pasta temporária, apagada ao fechar.
- Cookies e cache também são apagados a cada troca de site.
- Nenhum arquivo é baixado. Salvar página, imprimir ou gerar PDF, acessar pastas e enviar arquivo estão bloqueados.
- Ao fechar, ele limpa o cache de DNS do Windows.

Nada é instalado. Para remover, apague o `SafeNav.ps1`, o atalho e a pasta `SafeNav-dados`.

## Compatibilidade

- **Windows 10 e 11:** funciona direto.
- **Windows 8.1:** o SafeNav oferece instalar o motor oficial da Microsoft.
- **Windows 7 SP1 e 8:** precisa do .NET 4.8 e do PowerShell 5.1. O SafeNav avisa e abre as páginas da Microsoft.

No 7, 8 e 8.1 o motor está parado na versão 109 (2023) e não recebe mais correções de segurança.

## Configuração

No topo do `SafeNav.ps1`:

```powershell
$PROXY    = ''    # sua VPN/proxy, ex.: 'socks5://127.0.0.1:40000'
$BLOQUEAR = @()   # domínios a mais para bloquear
$PERMITIR = @()   # domínios que nunca bloqueia
```

`$PROXY` serve para usar outra VPN ou proxy só dentro do SafeNav, em vez do botão VPN.

## Limites

- **Nenhum bloqueador pega 100%.** Se passar um anúncio, coloque o domínio em `$BLOQUEAR`. Se um player parar de carregar, coloque o domínio dele em `$PERMITIR`.
- **A remoção de pop-up usa regras de formato.** Um anúncio de formato diferente pode escapar, e uma janela legítima do site pode sumir.
- **O YouTube muda o player com frequência.** Se os anúncios voltarem, o bloqueio dele precisa ser atualizado.
- **Login não funciona bem:** os cookies são apagados a cada troca de site.
- **Nenhum navegador é 100% seguro.** Uma falha no próprio motor pode ser explorada por um site, mesmo sem download. No Windows 10 e 11 o motor se atualiza sozinho.
- **Sem VPN, a rede vê os sites que você abre:** provedor e roteador.

## Licença

MIT. Veja [LICENSE](LICENSE).
