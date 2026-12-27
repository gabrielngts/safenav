# SafeNav.

Navegador para Windows feito só para ver vídeo: sem anúncio, sem pop-up, sem download e sem histórico.

É um arquivo só, [`SafeNav.ps1`](SafeNav.ps1), com o código aberto.

## Como usar

1. Baixe o `SafeNav.ps1` e coloque numa pasta.
2. Botão direito nele > **Executar com o PowerShell**. Se o Windows avisar, escolha **Executar uma vez**.
3. Daí em diante, abra pelo atalho **SafeNav** que aparece na pasta.

Para ver só o player em tela cheia, passe o mouse no vídeo e clique em **Isolar vídeo**.

Funciona no Windows 10 e 11. No 7 SP1, 8 e 8.1 também abre, mas o motor parou em 2023 e o bloqueio dentro de players embutidos é mais fraco.

## O que ele faz

- **Bloqueia** anúncio, rastreador e casa de aposta (cerca de 490 mil domínios, listas [HaGeZi](https://github.com/hagezi/dns-blocklists)).
- **Não abre pop-up** nem deixa o site jogar você para outra página.
- **Não baixa nem envia arquivo.**
- **Não guarda nada seu.** Cookies e cache somem a cada troca de site, e o resto ao fechar.

Na pasta `SafeNav-dados` fica só o programa: o WebView2 da Microsoft, as listas e o ícone. Para remover, apague a pasta, o atalho e o `SafeNav.ps1`.

## VPN

O botão **VPN ON/OFF** liga e desliga o [Cloudflare WARP](https://one.one.one.one/), grátis e sem limite de dados. Se você não tiver o WARP, o botão abre a página de download. Vale para o PC inteiro e continua ligada depois de fechar o SafeNav.

## Ajustes

No topo do `SafeNav.ps1`:

```powershell
$PROXY    = ''    # outra VPN/proxy, só para o SafeNav, ex.: 'socks5://127.0.0.1:40000'
$BLOQUEAR = @()   # passou um anúncio? coloque o domínio aqui
$PERMITIR = @()   # um player não carrega? coloque o domínio dele aqui
```

## Limites

- Nenhum bloqueador pega 100%, e às vezes uma janela legítima do site pode sumir.
- O YouTube muda sempre. Se os anúncios voltarem, o SafeNav precisa ser atualizado.
- Login não funciona bem, porque os cookies são apagados.
- Sem VPN, seu provedor vê os sites que você abre. Com o WARP, quem vê o tráfego é a Cloudflare.

## Licença

MIT. Veja [LICENSE](LICENSE).
