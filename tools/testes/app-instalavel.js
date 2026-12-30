// Teste do app instalável (PWA), SEM internet e SEM o Supabase de verdade.
// Sobe o site num servidor local (http://127.0.0.1, o navegador só liga o service worker em endereço seguro
// ou local) e confere: service worker ativo, manifest sem erros, Chrome considera o site INSTALÁVEL e,
// sem internet, aparece o aviso "Sem internet".
//
// Uso (na raiz do repositório):  node tools/testes/app-instalavel.js
// Sai com código 1 se alguma conferência falhar.
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const RAIZ = path.resolve(__dirname, '..', '..');
const FALSO = fs.readFileSync(path.join(__dirname, 'supabase-falso.js'), 'utf8');
const TIPOS = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png',
  '.webmanifest': 'application/manifest+json', '.json': 'application/json' };

const servidor = http.createServer((req, res) => {
  const p = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  const arq = path.join(RAIZ, p === '/' ? 'index.html' : p);
  if (!arq.startsWith(RAIZ) || !fs.existsSync(arq) || fs.statSync(arq).isDirectory()) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'Content-Type': TIPOS[path.extname(arq)] || 'application/octet-stream' });
  fs.createReadStream(arq).pipe(res);
});

(async () => {
  await new Promise((ok) => servidor.listen(0, '127.0.0.1', ok));
  const base = `http://127.0.0.1:${servidor.address().port}/`;
  const br = await chromium.launch();
  const ctx = await br.newContext({ viewport: { width: 390, height: 844 } });
  await ctx.route('**/*', (rt) => {
    const u = new URL(rt.request().url());
    if (u.host === 'cdn.jsdelivr.net') return rt.fulfill({ contentType: 'text/javascript', body: FALSO });
    if (u.hostname === '127.0.0.1') return rt.continue();
    return rt.fulfill({ status: 404, body: '' });
  });
  await ctx.addInitScript(() => { window.__ROLE = 'candidato'; window.__NOSESSION = true; });
  const pg = await ctx.newPage();
  const erros = [];
  pg.on('pageerror', (e) => erros.push(e.message));
  const falhas = [];
  const confere = (ok, txt) => { console.log(`${ok ? 'ok  ' : 'ERRO'}  ${txt}`); if (!ok) falhas.push(txt); };

  await pg.goto(base);
  await pg.waitForFunction(() => navigator.serviceWorker.controller, null, { timeout: 10000 }).catch(() => {});
  await pg.reload();
  await pg.waitForTimeout(1200);
  const sw = await pg.evaluate(async () => ({
    ativo: !!(await navigator.serviceWorker.getRegistration())?.active,
    controla: !!navigator.serviceWorker.controller,
  }));
  confere(sw.ativo && sw.controla, 'service worker ativo e controlando a página');

  const cdp = await ctx.newCDPSession(pg);
  const m = await cdp.send('Page.getAppManifest');
  confere(m.url.endsWith('/manifest.webmanifest') && !m.errors.length, 'manifest encontrado e sem erros ' + JSON.stringify(m.errors));
  const ins = await cdp.send('Page.getInstallabilityErrors');
  confere(!ins.installabilityErrors.length, 'Chrome considera o site instalável ' + JSON.stringify(ins.installabilityErrors));

  await ctx.setOffline(true);
  await pg.reload().catch(() => {});
  await pg.waitForTimeout(600);
  confere((await pg.textContent('h1').catch(() => '')) === 'Sem internet', 'sem internet mostra o aviso "Sem internet"');
  confere(await pg.evaluate(() => document.querySelector('img')?.naturalWidth > 0 && document.querySelector('img').src.startsWith('data:')), 'o ícone aparece mesmo sem internet (embutido no aviso)');
  if (process.argv[2]) await pg.screenshot({ path: process.argv[2] + '/sem-internet-app.png' });
  confere(!erros.length, 'nenhum erro de JavaScript ' + erros.join(' | '));

  await br.close();
  servidor.close();
  console.log(falhas.length ? `\n${falhas.length} conferência(s) falharam.` : '\nApp instalável: tudo certo.');
  process.exit(falhas.length ? 1 : 0);
})();
