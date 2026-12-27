# SafeNav.

Navegador mínimo para Windows, feito em PowerShell, para ver vídeo online sem anúncio, sem pop-up, sem download e sem deixar rastro no PC.

Motor: **Microsoft Edge WebView2**, o Chromium que já vem no Windows 10/11. O PowerShell só monta a janela e controla o motor. Visual: identidade do [newsovie](https://github.com/gabrielngts/newsovie), em vermelho, preto e branco.

## Instalar e abrir

1. Baixe esta pasta (Code > Download ZIP) e extraia onde quiser.
2. Dois cliques em **`SafeNav.bat`**.
3. Na primeira vez abre uma janela de instalação. Ela baixa o motor WebView2 (se faltar), a biblioteca WebView2 (com SHA256 conferido), as listas de bloqueio e o uBlock Origin Lite. Aperte uma tecla no fim e o SafeNav abre.

Requisitos: Windows 10 ou 11 e internet na primeira vez. Não precisa ser administrador.

## O que tem na tela

| Item | O que faz |
|---|---|
| **SafeNav.** / **Início** | Volta para a tela inicial. É a única navegação: não tem aba, histórico nem favoritos salvos |
| Campo | Pesquisa no DuckDuckGo (tema escuro, sem anúncio do próprio DDG) ou abre o endereço digitado |
| **Limpar tela** | Tira o que flutua por cima da página: falso "faça login para assistir", banner fixo, cortina de cookie, overlay de clique. Não mexe no player |
| **N bloqueados** | Contador da sessão. Clicar desliga o bloqueio **só naquele site** até fechar o app (para site que se recusa a tocar com bloqueador) |
| **VPN** | Vermelho = túnel conferido e ativo. Cinza = sem VPN |
| **Isolar vídeo** | Aparece ao passar o mouse sobre qualquer vídeo, inclusive dentro de iframe. Põe **só o vídeo** em tela cheia com o player nativo. Anúncio e overlay do site ficam para trás |

Teclas com o vídeo isolado: `Espaço`/`K` play/pausa, `←` `→` 5 s, `J` `L` 10 s, `↑` `↓` volume, `M` mudo, `<` `>` velocidade, `Esc` sai.

## O que é bloqueado

- **Anúncio e rastreador na rede.** Toda requisição passa pelo filtro, que usa cerca de 334 mil domínios: HaGeZi Pro, HaGeZi Pop-Up Ads, HaGeZi Threat Intelligence e `listas/base.txt`. Conta também o subdomínio. As listas se atualizam sozinhas a cada 3 dias, em segundo plano.
- **Pop-up e pop-under.** Nenhuma janela nova abre, nunca. Um link do próprio site com `target=_blank` abre na mesma tela.
- **Redirecionamento de anúncio.** A aba principal não pode ir para um domínio bloqueado. Também é barrado o padrão do pop-under: o site abre uma janela e logo depois tenta trocar a página de site. Se o bloqueio errar, clique no aviso para seguir.
- **Download.** Todo download é cancelado, e "Salvar como" e "Salvar vídeo" saem do menu do botão direito. Tentativas de abrir programa externo (`ms-store:`, `magnet:` etc.) são barradas.
- **Notificação push, câmera, microfone, localização, área de transferência.** Tudo negado. Service worker também.
- **`alert` de "você ganhou um prêmio"** e "tem certeza que quer sair?": somem.
- **WebRTC desligado.** Ele vaza o IP real mesmo com VPN.
- **Picture-in-picture desligado.** Uma tela só.
- Só uma cópia do SafeNav aberta por vez.

## O que não fica salvo

- O motor roda em **modo InPrivate**: cookies, cache e histórico ficam só na memória.
- A pasta de dados do motor vai para `%TEMP%\SafeNav-<aleatório>` e é apagada ao fechar. Se o app cair, a pasta é apagada na próxima abertura.
- Sem senha salva, sem preenchimento automático, sem SmartScreen (que manda as URLs para a Microsoft), sem sincronização.

## VPN

Desligada por padrão. Para ligar, edite `config.json`:

```json
"vpn": { "ativo": true, "modo": "warp", "porta": 40000 }
```

- **`warp`**: Cloudflare WARP grátis, só para o SafeNav. O resto do PC não passa pela VPN e não precisa ser administrador. Na primeira vez o instalador baixa o [wgcf](https://github.com/ViRb3/wgcf), que cria uma conta WARP grátis, e o [wireproxy](https://github.com/whyvl/wireproxy), que roda o túnel WireGuard como proxy local. O DNS sai pelo túnel, então passa por bloqueio de DNS da operadora. Antes de marcar "VPN" em vermelho, o SafeNav confere que o túnel passa tráfego de verdade.
- **`proxy`**: use qualquer proxy seu, por exemplo o Tor (`"proxy": "socks5://127.0.0.1:9050"`).

## Configuração (`config.json`)

| Campo | Padrão | O que é |
|---|---|---|
| `busca` | DuckDuckGo escuro, sem anúncio | URL de busca; `{q}` vira o texto |
| `rastreamento` | `estrito` | `estrito` ou `equilibrado` (se algum player embutido quebrar) |
| `bloquear_webrtc` | `true` | Desliga WebRTC |
| `extensoes` | `true` | Carrega o que estiver em `extensoes/` (uBlock Origin Lite) |
| `atualizar_listas_dias` | `3` | `0` desliga a atualização automática |
| `vpn` | desligada | Veja acima |
| `favoritos` | `[]` | Atalhos na tela inicial: `[{"nome": "Exemplo", "url": "https://exemplo.com"}]` |

## Pastas

| Caminho | O que é |
|---|---|
| `SafeNav.bat` | Abre o app |
| `SafeNav.ps1` | O navegador |
| `Instalar.ps1` | Instala ou atualiza: `-Listas`, `-Vpn`, `-Extensoes` |
| `Atualizar-Listas.bat` | Atualiza as listas agora |
| `config.json` | Configuração |
| `listas/base.txt` | Lista curada que vem com o app (pop-under, ads, rastreadores) |
| `listas/meus-bloqueios.txt` | Seus bloqueios |
| `listas/permitidos.txt` | Nunca bloquear. A entrada mais específica ganha |
| `ui/` | Tela inicial, script de proteção, fonte Inter Tight (OFL) |
| `lib/`, `listas/baixadas/`, `extensoes/`, `vpn/` | Baixados pelo instalador, fora do git |

`SafeNav.ps1 -Depurar` liga o F12 e mostra os erros das extensões.

## Limites reais

- **Não existe "ver sem login" quando o site exige conta.** Se o vídeo só é liberado pelo servidor para quem está logado, nenhum navegador contorna isso. O que o SafeNav tira é login falso, aquele modal por cima de um vídeo que já está na página (**Limpar tela** e **Isolar vídeo**).
- **Nenhum bloqueador pega 100%.** Rede de anúncio de site pirata troca de domínio todo dia. As listas se atualizam a cada 3 dias. Viu um anúncio passar? Coloque o domínio em `listas/meus-bloqueios.txt`.
- **Site com detector de bloqueador** pode recusar tocar. Clique no contador para desligar o bloqueio naquele site. Pop-up e download continuam bloqueados mesmo assim.
- **WARP não é anonimato.** Esconde o tráfego da operadora e troca o IP pelo da Cloudflare, mas a Cloudflare sabe que é você e o país aparece. Algumas redes (empresa, faculdade) bloqueiam o UDP do WireGuard e o túnel não sobe. Nesse caso o app pergunta se abre sem VPN.
- **O uBlock Origin Lite pode não carregar.** O suporte a extensão do WebView2 é limitado, e no modo InPrivate pode ser recusado. Se falhar, o bloqueio nativo do SafeNav segue sozinho, e ele é a defesa principal.
- **O motor é da Microsoft.** O WebView2 manda alguma telemetria própria para a Microsoft, que não dá para desligar por completo de fora. O que dava para cortar foi cortado (SmartScreen, sync, rede de fundo).
- **Rastro no Windows fora do navegador** (cache de DNS do sistema sem VPN, arquivo de paginação) não é controlado por app nenhum.
- Todo o código foi conferido em sintaxe, e a lógica de bloqueio, o script de proteção e a tela inicial foram testados no Chromium. A janela em si só roda no Windows. Se algo der erro, rode `SafeNav.ps1 -Depurar` pelo PowerShell e mande a mensagem.
