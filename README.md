# SafeNav.

Navegador simples para Windows, só para ver vídeo. Sem anúncio, sem pop-up, sem download, sem histórico.

É um arquivo só, **`SafeNav.ps1`**, com o código aberto e legível. Ele não instala nada no Windows.

## Como usar

1. Baixe o [`SafeNav.ps1`](SafeNav.ps1) e coloque numa pasta.
2. Clique com o botão direito no arquivo e escolha **Executar com o PowerShell**.
3. Na primeira vez ele baixa o que precisa, leva alguns segundos e abre sozinho.

Precisa de Windows 10 ou 11.

## O que ele baixa (só na primeira vez)

Tudo vai para a pasta `SafeNav-dados`, ao lado do arquivo:

- **WebView2**: as DLLs oficiais da Microsoft, do nuget.org, com o hash conferido.
- **Lista de bloqueio**: um arquivo de texto ([HaGeZi](https://github.com/hagezi/dns-blocklists)), atualizado a cada 3 dias.

Nenhum `.exe` é baixado nem executado. Para remover, apague o `SafeNav.ps1` e a pasta `SafeNav-dados`.

## O que ele faz

- Corta anúncio e rastreador antes de carregar (cerca de 330 mil domínios).
- Não abre janela nova nem pop-up: é uma tela só.
- Não baixa nenhum arquivo.
- Não salva cookies, cache nem histórico. Tudo é apagado ao fechar.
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

- Login exigido pelo site não dá para pular.
- Nenhum bloqueador pega 100% dos anúncios. Se passar algum, coloque o domínio em `$BLOQUEAR`.
- Se um player não carregar, coloque o domínio dele em `$PERMITIR`.

## Licença

MIT. Código livre: use, copie, modifique e distribua à vontade. Veja [LICENSE](LICENSE).
