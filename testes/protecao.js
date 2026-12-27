// Testa a protecao que o SafeNav.ps1 coloca em cada pagina, num Chromium de verdade.
// Nao precisa disto para usar o SafeNav. Rodar: npm i playwright && npx playwright install chromium && node testes/protecao.js
const fs = require('fs'), path = require('path'), assert = require('assert');
const { chromium } = require('playwright');

const ps = fs.readFileSync(path.join(__dirname, '..', 'SafeNav.ps1'), 'utf8').replace(/\r\n/g, '\n');
const nivel2 = ps.match(/\$Nivel2 = '([^']+)'/)[1];
const protecao = ps.split("$Protecao = @'\n")[1].split("\n'@")[0]
  .replace('__SENHA__', 'SENHA').replace('__NIVEL2__', nivel2).replace('__ISOLAR__', 'Isolar');
// imita a ponte do WebView2: guarda o que a pagina manda para o app
const ponte = 'window.recados = []; window.chrome = window.chrome || {}; chrome.webview = { postMessage: function (m) { recados.push(m); } };';

let browser;
async function abrir(url, html, espera) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 } });
  const p = await ctx.newPage();
  p.erros = []; p.on('pageerror', e => p.erros.push(e.message));
  await p.addInitScript(ponte + protecao);
  await ctx.route('**/*', r => r.fulfill({ contentType: 'text/html', body: r.request().url() === url ? html : '<p>outra</p>' }));
  await p.goto(url);
  if (espera) await p.waitForTimeout(espera);
  return p;
}
const testes = [];
const teste = (nome, f) => testes.push([nome, f]);

// ---------- links ----------
async function clicar(url, html, seletor = '#l') {
  const p = await abrir(url, html);
  await p.click(seletor); await p.waitForTimeout(150);
  return { p, url: p.url(), recados: p.url() === url ? await p.evaluate(() => recados.filter(m => m !== 'contar')) : [] };
}
const link = (de, para) => clicar(de, `<a id=l href="${para}">link</a>`);
teste('link para outro site vai pelo app', async () => assert.deepEqual((await link('https://a.com/', 'https://b.com/x')).recados, ['link:SENHA:https://b.com/x']));
teste('link entre dois .com.br vai pelo app', async () => assert.deepEqual((await link('https://www.globo.com.br/', 'https://www.uol.com.br/')).recados, ['link:SENHA:https://www.uol.com.br/']));
teste('link entre dois .co.uk vai pelo app', async () => assert.deepEqual((await link('https://www.bbc.co.uk/', 'https://www.itv.co.uk/')).recados, ['link:SENHA:https://www.itv.co.uk/']));
teste('link do proprio site abre normal', async () => assert.equal((await link('https://www.globo.com.br/', 'https://g1.globo.com.br/x')).url, 'https://g1.globo.com.br/x'));
teste('dominio curto: www.ok.ru e m.ok.ru sao o mesmo site', async () => assert.equal((await link('https://www.ok.ru/', 'https://m.ok.ru/x')).url, 'https://m.ok.ru/x'));
teste('link do proprio site com target=_blank abre na mesma tela', async () =>
  assert.equal((await clicar('https://a.com/', '<a id=l target=_blank href="/x">link</a>')).url, 'https://a.com/x'));
teste('Enter no link funciona', async () => {
  const p = await abrir('https://a.com/', '<a id=l href="https://b.com/">link</a>');
  await p.focus('#l'); await p.keyboard.press('Enter');
  assert.deepEqual(await p.evaluate(() => recados), ['link:SENHA:https://b.com/']);
});
for (const ev of ['pointerdown', 'mousedown', 'mouseup', 'click'])
  teste(`site troca o link no ${ev}: vale o endereco original`, async () => assert.deepEqual((await clicar('https://a.com/',
    `<a id=l href="https://b.com/">link</a><script>window.addEventListener("${ev}", () => { l.href = "https://anuncio.xyz/" }, true)</script>`)).recados, ['link:SENHA:https://b.com/']));
teste('link interno trocado por anuncio: vai para o interno', async () => assert.deepEqual((await clicar('https://a.com/',
  '<a id=l href="/video">link</a><script>window.addEventListener("mousedown", () => { l.href = "https://anuncio.xyz/" }, true)</script>')).recados, ['link:SENHA:https://a.com/video']));
teste('site falsifica closest/href/target: nao engana', async () => assert.deepEqual((await clicar('https://a.com/',
  `<a id=l href="https://b.com/">link</a><script>
   var falso = document.createElement('a'); falso.href = 'https://anuncio.xyz/';
   Element.prototype.closest = () => falso; Event.prototype.composedPath = () => [falso];
   Object.defineProperty(Event.prototype, 'target', { get: () => falso });
   Object.defineProperty(HTMLAnchorElement.prototype, 'href', { get: () => 'https://anuncio.xyz/' });
   </script>`)).recados, ['link:SENHA:https://b.com/']));
teste('site nao consegue ler a senha', async () => {
  const { p } = await clicar('https://a.com/', `<a id=l href="https://b.com/">link</a><script>
    var visto = [];
    function espiar(alvo, nome) { var o = alvo[nome]; alvo[nome] = function f() {
      try { visto.push(String(f.caller)); } catch (e) {}
      Error.prepareStackTrace = (e, q) => q; new Error().stack.forEach(s => visto.push(String(s.getFunction())));
      return new.target ? Reflect.construct(o, arguments) : o.apply(this, arguments); }; }
    espiar(Element.prototype, 'closest'); espiar(Element.prototype, 'getBoundingClientRect'); espiar(window, 'getComputedStyle');
    espiar(window, 'URL'); espiar(String.prototype, 'split'); espiar(RegExp.prototype, 'test'); espiar(chrome.webview, 'postMessage');
    </script>`);
  const visto = await p.evaluate(() => visto);
  assert.ok(visto.length > 0, 'o espiao precisa ter rodado');
  assert.ok(!visto.join().includes('SENHA'), 'a senha vazou');
});

teste('camada invisivel de anuncio sai no primeiro clique e o botao funciona no segundo', async () => {
  const p = await abrir('https://a.com/', `<button id=b onclick="document.title = 'tocou'">play</button><div id=camada style="position:fixed;inset:0;z-index:5"></div>
    <script>camada.onclick = () => { var w = window.open('https://anuncio.xyz/'); if (w && !w.closed) { w.focus(); w.document.write('x'); w.location.href = 'https://y.xyz'; camada.remove(); } }</script>`);
  await p.mouse.click(30, 20); await p.mouse.click(30, 20);
  assert.equal(await p.title(), 'tocou'); assert.deepEqual(p.erros, []); assert.equal(p.context().pages().length, 1);
});
teste('janela do proprio site segue para o app', async () => {
  const p = await abrir('https://a.com/', '<button id=b onclick="window.open(\'/x\')">x</button>');
  const nova = p.context().waitForEvent('page'); await p.click('#b'); const n = await nova; await n.waitForLoadState(); assert.equal(n.url(), 'https://a.com/x');
});

// ---------- envio de arquivo ----------
const envio = (nome, html) => teste('envio de arquivo: ' + nome, async () => {
  const p = await abrir('https://a.com/', html);
  let abriu = false; p.on('filechooser', () => { abriu = true; });
  await p.click('#b'); await p.waitForTimeout(300);
  assert.equal(abriu, false, 'abriu a escolha de arquivo');
});
const novoInput = "var i = document.createElement('input'); i.type = 'file';";
envio('campo normal', '<input type=file id=b>');
envio('rotulo', '<label id=b>enviar<input type=file hidden></label>');
envio('campo fora da pagina', `<button id=b onclick="${novoInput} i.click()">x</button>`);
envio('rotulo fora da pagina', `<button id=b onclick="${novoInput} var l = document.createElement('label'); l.append(i); l.click()">x</button>`);
envio('dispatchEvent', `<button id=b onclick="${novoInput} i.dispatchEvent(new MouseEvent('click'))">x</button>`);
envio('showPicker', `<button id=b onclick="${novoInput} i.showPicker()">x</button>`);
envio('shadow dom', '<div id=b style="width:300px"></div><script>b.attachShadow({mode:"open"}).innerHTML = "<input type=file style=\'width:300px\'>"</script>');
envio('shadow dom fechado', '<div id=b style="width:300px"></div><script>b.attachShadow({mode:"closed"}).innerHTML = "<input type=file style=\'width:300px\'>"</script>');
envio('pagina reescrita com document.write', '<script>onload = () => { document.write("<input type=file id=b>"); document.close(); }</script>');
envio('funcao limpa tirada de um iframe', `<iframe id=f></iframe><button id=b onclick="${novoInput} f.contentWindow.HTMLElement.prototype.click.call(i)">x</button>`);
envio('funcao limpa tirada de um iframe novo', `<button id=b onclick="${novoInput} var f = document.createElement('iframe'); document.body.append(f); f.contentWindow.HTMLElement.prototype.click.call(i)">x</button>`);
teste('click() e dispatchEvent() seguem funcionando no resto', async () => {
  const p = await abrir('https://a.com/', '<button id=b>x</button><script>var n = 0; b.onclick = () => n++; b.click(); b.dispatchEvent(new Event("click")); window.addEventListener("oi", () => n++); dispatchEvent(new Event("oi")); window.dispatchEvent(new Event("oi"))</script>');
  assert.equal(await p.evaluate(() => n), 4); assert.deepEqual(p.erros, []);
});

// ---------- pop-up ----------
const caixa = 'position:fixed;z-index:999;left:300px;top:200px;width:500px;height:300px;background:#fff';
const popup = (nome, html, fica, site = 'https://a.com/') => teste((fica ? 'fica: ' : 'some: ') + nome, async () => {
  const p = await abrir(site, html, 1200);
  assert.equal(await p.evaluate(() => getComputedStyle(m).display !== 'none'), fica); assert.deepEqual(p.erros, []);
});
popup('alerta com link de fora', `<div id=m style="${caixa}"><span>x</span><a href="https://bet.xyz/">Ganhe agora</a></div>`, false);
popup('alerta so com imagem', `<div id=m style="${caixa}" onclick="open('https://bet.xyz')"><span>x</span><img src=/a.gif width=400 height=200></div>`, false);
popup('alerta de texto com x e OK', `<div id=m style="${caixa}"><button>x</button><p>Seu PC tem virus!</p><button>OK</button></div>`, false);
popup('alerta com video mudo', `<div id=m style="${caixa}"><i class=btnClose></i><video loop muted></video></div>`, false);
popup('iframe de fora cobrindo a tela', '<div id=m style="position:fixed;z-index:999;inset:0"><iframe src="https://ads.xyz/"></iframe></div>', false);
popup('anuncio de outro .com.br', '<a id=m href="https://bet.com.br/" style="position:fixed;z-index:999;inset:0">.</a>', false, 'https://www.filmes.com.br/');
popup('escolher servidor', `<div id=m style="${caixa}"><button class=close>x</button><h2>Escolha</h2><button>Servidor 1</button><button>Servidor 2</button></div>`, true);
popup('controles do player', '<div style="position:relative;width:900px;height:500px"><video style="width:900px;height:500px"></video><div id=m style="position:absolute;z-index:10;bottom:0;width:900px;height:60px"><button>play</button><button aria-label="Close captions">cc</button></div></div>', true);
popup('caixa com classe "is-closed"', `<div id=m style="${caixa}"><p class="is-closed">texto do site</p></div>`, true);
popup('busca do site', `<div id=m style="${caixa}"><button>x</button><input></div>`, true);

teste('site que fecha o proprio pop-up nao da erro, e pop-up que volta some de novo', async () => {
  const p = await abrir('https://a.com/', `<div id=m style="${caixa}"><span>x</span><a href="https://bet.xyz/">Ganhe</a></div><p id=ok></p>`, 300);
  await p.evaluate(() => { m.style.cssText = 'position:fixed;z-index:999;left:0;top:0;width:900px;height:600px;display:block'; });
  await p.waitForTimeout(200);
  assert.equal(await p.evaluate(() => getComputedStyle(m).display), 'none');
  await p.evaluate(() => { document.body.removeChild(m); ok.textContent = 'seguiu'; });
  assert.equal(await p.textContent('#ok'), 'seguiu'); assert.deepEqual(p.erros, []);
  const contagem = await p.evaluate(() => recados.length); await p.waitForTimeout(300);
  assert.equal(await p.evaluate(() => recados.length), contagem, 'nao pode ficar em laco');
});

// ---------- YouTube ----------
for (const h of ['www.youtube.com', 'www.youtube-nocookie.com']) teste('sem dados de anuncio em ' + h, async () => {
  const p = await abrir(`https://${h}/embed/x`, '<script>window.ytInitialPlayerResponse = { adPlacements: [1], v: 1 }; var j = JSON.parse(\'{"playerAds":[1],"v":2}\')</script>');
  assert.deepEqual(await p.evaluate(() => [ytInitialPlayerResponse, j]), [{ v: 1 }, { v: 2 }]);
});

(async () => {
  browser = await chromium.launch();
  let falhas = 0;
  const fila = testes.slice(), saida = new Map();
  await Promise.all(Array.from({ length: 4 }, async () => {
    for (let t; (t = fila.shift());) {
      try { await t[1](); saida.set(t[0], 'ok     ' + t[0]); }
      catch (e) { falhas++; saida.set(t[0], 'FALHOU ' + t[0] + '\n       ' + e.message.split('\n').slice(0, 8).join('\n       ')); }
    }
  }));
  testes.forEach(t => console.log(saida.get(t[0])));
  await browser.close();
  console.log(`\n${testes.length - falhas} de ${testes.length} passaram`);
  process.exit(falhas ? 1 : 0);
})();
