# SafeNav.

Navegador simples para Windows, só para ver vídeo. Sem anúncio, sem pop-up, sem download, sem histórico.

É um arquivo só, **`SafeNav.ps1`**, com o código aberto e legível. Ele não instala nada no Windows.

## Como usar

1. Baixe o [`SafeNav.ps1`](SafeNav.ps1) e coloque numa pasta.
2. Clique com o botão direito no arquivo e escolha **Executar com o PowerShell**.
3. Na primeira vez ele baixa o que precisa, leva alguns segundos e abre sozinho.
4. Pronto: na mesma pasta aparece o atalho **SafeNav**, com o ícone. Daí em diante abra por ele, com dois cliques. Pode arrastar para a área de trabalho ou fixar na barra de tarefas.

Se mudar a pasta de lugar, rode o `SafeNav.ps1` uma vez de novo para o atalho se ajustar.

## Compatibilidade

| Windows | Funciona? | O que precisa |
|---|---|---|
| 10 e 11 | Sim, direto | Nada |
| 8.1 | Sim | Motor WebView2 109 (o SafeNav oferece instalar) |
| 7 SP1 e 8 | Sim | .NET 4.8 e PowerShell 5.1 (o SafeNav avisa e abre as páginas da Microsoft) e o motor WebView2 109 |

No Windows 7, 8 e 8.1 a Microsoft parou o motor na versão 109 (2023). Por isso o SafeNav usa a biblioteca dessa época, que funciona nos sistemas antigos e nos novos. Nos antigos o motor não recebe mais atualização de segurança.

## O que ele baixa e grava

Tudo vai para a pasta `SafeNav-dados`, ao lado do arquivo:

- **WebView2**: as DLLs oficiais da Microsoft (versão 1.0.1518.46), do nuget.org, com o hash conferido.
- **Motor WebView2**: só se faltar (Windows 7/8). O SafeNav pergunta antes, confere a assinatura da Microsoft e mostra o instalador.
- **Lista de bloqueio**: um arquivo de texto com anúncios, rastreadores e casas de aposta ([HaGeZi](https://github.com/hagezi/dns-blocklists)), atualizado a cada 3 dias.
- **`SafeNav.ico`**: o ícone do atalho.

Isso é só o programa. **Nenhum dado seu fica salvo:** histórico, cookies, cache, senhas, downloads e até o buscador escolhido não são gravados. O motor exige uma pasta enquanto está aberto; ela fica no TEMP e é apagada ao fechar (se o PC desligar com o SafeNav aberto, é apagada na próxima abertura).

Nenhum programa de terceiro é baixado. O único `.exe` possível é o instalador oficial do motor, e só se ele faltar e você confirmar. Para remover, apague o `SafeNav.ps1`, o atalho e a pasta `SafeNav-dados`.

## O que ele faz

- Corta anúncio e rastreador antes de carregar (cerca de 500 mil domínios, lista HaGeZi pro.plus). Só os pedidos que podem ser anúncio são conferidos; o vídeo passa direto, sem peso.
- Barra o site que joga a aba sozinho para outro site (redirecionamento para anúncio).
- Remove anúncio por cima da página (camada fixa com anúncio, link invisível por cima do vídeo) no instante em que o site cria, antes de aparecer na tela.
- A cada troca de site apaga cookies, cache e armazenamento: todo site abre como se fosse a primeira vez. Também pede para não rastrear (DNT e GPC).
- Bloqueia casas de aposta: o redirecionamento para bet não abre.
- YouTube sem anúncio: no YouTube a lista sai e entra um bloqueio próprio, que tira os anúncios dos dados do player antes de tocar. Se algum passar, é pulado na hora.
- Busca no DuckDuckGo (padrão), Google, Bing ou Brave: escolha na tela inicial. Vale até fechar.
- Não abre janela nova nem pop-up: é uma tela só. Link de outro site que você clica abre na mesma tela; clique falso de script e link invisível por cima do vídeo não.
- **Escudo** no lado direito da barra: mostra quantos anúncios, rastreadores, pop-ups e redirecionamentos foram bloqueados na página. Passe o mouse para ver o tamanho da lista carregada.
- Nenhum arquivo entra ou sai do PC: download cancelado, sem salvar página (Ctrl+S), sem imprimir ou gerar PDF, sem acesso a pastas e sem envio de arquivo.
- Não salva cookies, cache nem histórico. Tudo é apagado ao fechar, e o cache de DNS do Windows (onde ficam os nomes dos sites visitados) é limpo.
- Nega notificação, câmera, microfone e localização.
- **Isolar vídeo**: passe o mouse no vídeo e clique no botão para ver só ele em tela cheia, sem nada do site por cima.

## Configuração

No topo do `SafeNav.ps1`:

```powershell
$PROXY    = ''    # sua VPN/proxy, ex.: 'socks5://127.0.0.1:40000'
$BLOQUEAR = @()   # domínios a mais para bloquear
$PERMITIR = @()   # domínios que nunca bloqueia
```

**VPN:** o SafeNav não traz VPN embutida, porque isso exigiria rodar programa de terceiro. Use uma que você já confia. Por exemplo, o app oficial [Cloudflare WARP](https://one.one.one.one/) em modo proxy, com `$PROXY = 'socks5://127.0.0.1:40000'`.

## Limites

- **Rastro no PC:** o histórico de navegação não fica salvo. Mas o próprio Windows registra que o PowerShell foi aberto, e o provedor de internet e o roteador veem quais sites você acessou. Para esconder isso da rede, use VPN.
- **Segurança:** nada é baixado, mas nenhum navegador é 100% seguro. Uma falha no próprio motor pode ser explorada por um site, mesmo sem download. No Windows 10/11 o motor se atualiza sozinho; no 7/8 ele está parado desde 2023.
- **YouTube:** o YouTube muda o player com frequência para driblar bloqueadores. Se os anúncios voltarem, a proteção precisa ser atualizada.
- Login exigido pelo site não dá para pular.
- Se a lista não baixar (sem internet), o SafeNav avisa e abre só com o bloqueio básico.
- Nenhum bloqueador pega 100% dos anúncios. Se passar algum, coloque o domínio em `$BLOQUEAR`.
- Se um player não carregar, coloque o domínio dele em `$PERMITIR`.

## Como o código está organizado

O `SafeNav.ps1` é lido de cima para baixo, em blocos marcados com `# ===`:

1. **Configuração**: as três opções acima. Logo abaixo, os endereços de download e o hash conferido.
2. **Janela do Windows** e **preparar**: esconde a janela preta do PowerShell, deixa o texto nítido, baixa e confere o WebView2 e as listas.
3. **Ícone e atalho**: desenha o ícone e cria o atalho.
4. **Bloqueio**: a função `Bloqueado` confere cada endereço na lista.
5. **Tela inicial** e **proteção em toda página**: o HTML da tela inicial e o script que nega notificação, desliga o WebRTC, tira os anúncios do YouTube e cria o botão Isolar vídeo.
6. **Janela** e **navegação**: a janela e a barra de cima. No fim, a função `Iniciar` liga as regras numeradas de 1 a 8 (bloqueio, pop-up, download, permissões e outras).

## Licença

MIT. Código livre: use, copie, modifique e distribua à vontade. Veja [LICENSE](LICENSE).
