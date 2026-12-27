# SafeNav.

Navegador simples para Windows, só para ver vídeo. Sem anúncio, sem pop-up, sem download, sem histórico.

## Como usar

1. Baixe a pasta (**Code > Download ZIP**) e extraia.
2. Dois cliques em **`SafeNav.bat`**.
3. Na primeira vez ele instala o que falta. Aperte uma tecla no fim e pronto.

Precisa de Windows 10 ou 11. Não precisa ser administrador.

## Botões

- **Início**: volta para a tela inicial.
- **Campo**: pesquisa no DuckDuckGo ou abre um site.
- **Limpar tela**: tira o que cobre o vídeo (falso login, banner, overlay).
- **Isolar vídeo**: aparece em cima do vídeo e põe só ele em tela cheia.
- **Contador**: clique para desligar o bloqueio só no site atual.

## O que ele bloqueia

Anúncio, pop-up, rastreador, download, notificação e janela nova. Ao fechar, ele apaga tudo: cookies, cache e histórico.

## VPN (opcional)

No `config.json`, troque `"ativo": false` por `"ativo": true` dentro de `"vpn"`. Ele usa a Cloudflare WARP, que é grátis, e ela vale só para o SafeNav.

## Problemas

- **Passou anúncio:** coloque o domínio dele em `listas/meus-bloqueios.txt`.
- **Vídeo não carrega:** clique no contador para desligar o bloqueio naquele site.
- **Deu erro:** rode `SafeNav.ps1 -Depurar` no PowerShell e veja a mensagem.

## Limites

- Login exigido pelo site não dá para pular.
- Nenhum bloqueador pega 100% dos anúncios.
- A VPN esconde o que você acessa da operadora, mas não te deixa anônimo.
