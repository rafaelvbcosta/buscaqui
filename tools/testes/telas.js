// Teste das telas no navegador, SEM internet e SEM o Supabase de verdade.
// Abre o site do repositório no Chromium (Playwright), troca o Supabase pelo supabase-falso.js,
// tira um print de cada tela (celular e computador) e lista erros de JavaScript.
//
// Uso (na raiz do repositório):
//   node tools/testes/telas.js [pasta-dos-prints]          (padrão: /tmp/buscaqui-prints)
//   node tools/testes/telas.js /tmp/prints vagas painel    (só as telas cujo nome contém "vagas" ou "painel")
// Precisa do pacote "playwright" com o Chromium instalado (já vem no ambiente do Claude).
// Sai com código 1 se alguma tela tiver erro de JavaScript.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const RAIZ = path.resolve(__dirname, '..', '..');
const FALSO = fs.readFileSync(path.join(__dirname, 'supabase-falso.js'), 'utf8');
const SAIDA = process.argv[2] || '/tmp/buscaqui-prints';
const FILTRO = process.argv.slice(3);

// [nome, endereço (hash), cenário, largura, altura, (opcional) seletor para clicar OU função async (pg) => {...} antes do print]
const C = { role: 'candidato' }, P = { role: 'profissional' }, E = { role: 'empresa' }, A = { role: 'candidato', admin: true };
// App instalável: celular Android/iPhone (userAgent) e o aviso do Chrome de que dá para instalar (beforeinstallprompt)
const UA_ANDROID = 'Mozilla/5.0 (Linux; Android 14; SM-A155M) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';
const UA_IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1';
const podeInstalar = (pg) => pg.evaluate(() => {
  const e = new Event('beforeinstallprompt', { cancelable: true });
  e.prompt = async () => {}; e.userChoice = Promise.resolve({ outcome: 'dismissed' });
  window.dispatchEvent(e);
});
const esperaConvite = (pg) => pg.waitForTimeout(2400);
const TELAS = [
  ['inicio', '/', { ...C, deslogado: true }, 390, 844],
  ['entrar', '/entrar', { ...C, deslogado: true }, 390, 844],
  ['vagas', '/vagas', C, 390, 844],
  ['vagas-pc', '/vagas', C, 1280, 800],
  ['candidaturas', '/candidaturas', C, 390, 844],
  ['curriculo', '/curriculo', C, 390, 844],
  ['previa-pdf', '/previa', C, 1280, 900],
  ['servicos', '/servicos', C, 1280, 800],
  ['profissionais', '/profissionais', C, 1280, 900],
  ['profissionais-celular', '/profissionais', C, 390, 844],
  ['pedidos', '/pedidos', P, 390, 844],
  ['conta-bloqueada', '/pedidos', { ...P, bloqueado: true }, 390, 844],
  // Contas de teste e site de teste (Cloudflare Pages, *.pages.dev): faixa amarela/vermelha no topo
  ['conta-de-teste', '/vagas', { ...C, teste: true }, 390, 844],
  ['site-de-teste-conta-teste', '/vagas', { ...C, teste: true, host: 'buscaqui-teste.pages.dev' }, 1280, 800],
  ['site-de-teste-conta-real', '/painel', { ...E, host: 'buscaqui-teste.pages.dev' }, 390, 844],
  ['site-de-teste-entrar', '/entrar', { ...C, deslogado: true, host: 'buscaqui-teste.pages.dev' }, 390, 844],
  ['admin-contas-de-teste', '/admin/usuarios', A, 390, 1000, '[data-t=teste]'],
  ['sem-internet', '/vagas', P, 390, 844, async (pg) => {
    await pg.evaluate(() => { window.__SEMREDE = true; location.hash = '#/pedidos'; });
    await pg.waitForSelector('.net-error');
  }],
  ['meu-servico', '/meu-servico', P, 390, 844],
  ['meu-servico-valor', '/meu-servico', P, 390, 844, async (pg) => {
    for (let i = 0; i < 3; i++) { await pg.click('#f button[type=submit]'); await pg.waitForTimeout(250); }
    await pg.fill('#valor0', '15000'); await pg.fill('.po', 'por diária');
  }],
  ['meu-servico-varios-valores', '/meu-servico', P, 390, 1300, async (pg) => {
    for (let i = 0; i < 3; i++) { await pg.click('#f button[type=submit]'); await pg.waitForTimeout(250); }
    await pg.fill('#valor0', '8000'); await pg.fill('.price-row:nth-child(1) .po', 'visita');
    await pg.click('#addp'); await pg.waitForTimeout(150);
    await pg.fill('#valor1', '25000'); await pg.fill('.price-row:nth-child(2) .po', 'por diária');
    await pg.click('#addp'); await pg.waitForTimeout(150);
    await pg.fill('.price-row:nth-child(3) .po', 'orçamento grátis');
  }],
  ['profissional-varios-valores', '/profissional/p2', C, 390, 844],
  ['profissional-varios-valores-pc', '/profissional/p2', C, 1280, 800],
  ['pedido-novo', '/pedido-novo', C, 390, 844],
  ['servicos-empresa', '/servicos', E, 1280, 800],
  ['planos-autonomo', '/planos', P, 390, 844],
  ['painel', '/painel', E, 1280, 900],
  ['painel-vencido', '/painel', { ...E, mode: 'vencido' }, 1280, 700],
  ['painel-promo', '/painel', { ...E, mode: 'promo' }, 1280, 900],
  ['painel-promo-novo', '/painel', { ...E, mode: 'promonovo' }, 390, 844],
  ['minhas-vagas-promo', '/minhas-vagas', { ...E, mode: 'promo' }, 1280, 700],
  ['vaga-form-promo', '/vaga-form', { ...E, mode: 'promo' }, 390, 844],
  ['planos-promo', '/planos', { ...E, mode: 'promonovo' }, 1280, 900],
  ['minhas-vagas-avulsa', '/minhas-vagas', { ...E, mode: 'avulsa' }, 1280, 800],
  ['avulsa-pix', '/minhas-vagas?pix=7f3ka000-0000-4000-8000-000000000007', { ...E, mode: 'avulsa' }, 390, 844],
  ['vaga-form-avulsa', '/vaga-form', { ...E, mode: 'avulsa' }, 390, 844],
  ['planos-avulsa', '/planos', { ...E, mode: 'avulsa' }, 1280, 1000],
  ['minhas-vagas-pacote', '/minhas-vagas', { ...E, mode: 'pacote' }, 1280, 800],
  ['vaga-form-pacote', '/vaga-form', { ...E, mode: 'pacote' }, 390, 844],
  ['planos-pacote', '/planos', { ...E, mode: 'pacote' }, 1280, 1300],
  ['admin-config-promo', '/admin/config', { ...A, mode: 'promo' }, 1280, 1000],
  ['minhas-vagas', '/minhas-vagas', E, 1280, 600],
  ['vaga-form', '/vaga-form', E, 390, 844],
  ['empresa-form', '/empresa', E, 1280, 900],
  ['divulgar', '/divulgar', { ...E, mode: 'dono' }, 1280, 1000],
  ['empresa-pagina', '/empresa/c1', C, 1280, 800],
  ['planos-empresa', '/planos', { ...E, mode: 'pend' }, 1280, 900],
  ['planos-basico', '/planos', { ...E, mode: 'plano' }, 1280, 800],
  ['minhas-vagas-plano', '/minhas-vagas', { ...E, mode: 'plano' }, 1280, 600],
  ['perfil', '/perfil', C, 390, 844],
  ['painel-novos-celular', '/painel', E, 390, 844],
  ['candidatos-novos', '/candidatos/j9', E, 390, 844],
  ['candidatos-novos-pc', '/candidatos/j9', E, 1280, 800],
  ['perfil-empresa-avisos', '/perfil', E, 1280, 900],
  ['excluir-conta', '/perfil', E, 390, 844, '#del-account'],
  ['sugestao', '/sugestao', C, 390, 844],
  ['admin', '/admin', A, 1280, 800],
  ['admin-usuarios', '/admin/usuarios', A, 1280, 900],
  ['admin-pagamentos', '/admin/pagamentos', A, 1280, 800],
  ['admin-moderacao', '/admin/moderacao', A, 1280, 700],
  ['admin-config', '/admin/config', A, 1280, 800],
  ['admin-sugestoes', '/admin/sugestoes', A, 1280, 900],
  ['cadastro', '/cadastro', { ...C, deslogado: true }, 390, 844, '[data-role=candidato]'],
  ['cadastro-confirmar', '/cadastro', { ...C, deslogado: true }, 390, 844, async (pg) => {
    await pg.click('[data-role=candidato]');
    await pg.fill('[name=full_name]', 'Pessoa Teste'); await pg.fill('[name=phone]', '37900000001');
    await pg.fill('input[name=email]', 'pessoa@exemplo.com'); await pg.fill('[name=password]', 'senha123');
    await pg.fill('[name=password2]', 'senha123'); await pg.check('[name=terms]'); await pg.click('button[type=submit]');
  }],
  ['privacidade', '/privacidade', { ...C, deslogado: true }, 390, 844],
  ['termos', '/termos', P, 1280, 900],
  ['instalar-android', '/instalar', { ...C, deslogado: true, ua: UA_ANDROID }, 390, 844, async (pg) => { await podeInstalar(pg); }],
  ['instalar-android-passos', '/instalar', { ...C, ua: UA_ANDROID }, 390, 844],
  ['instalar-iphone', '/instalar', { ...C, ua: UA_IPHONE }, 390, 844],
  ['instalar-pc', '/instalar', E, 1280, 900],
  ['convite-android', '/vagas', { ...C, ua: UA_ANDROID }, 390, 844, async (pg) => { await podeInstalar(pg); await esperaConvite(pg); }],
  ['convite-iphone', '/', { ...C, deslogado: true, ua: UA_IPHONE }, 390, 844, esperaConvite],
  ['convite-agora-nao', '/vagas', { ...C, ua: UA_IPHONE }, 390, 844, async (pg) => {
    await esperaConvite(pg); await pg.click('#app-invite [data-depois]');
    const ate = await pg.evaluate(() => Number(localStorage.getItem('buscaqui_convite_app_ate')));
    const dias = Math.round((ate - Date.now()) / 864e5);
    if (dias !== 14 || (await pg.$('#app-invite'))) throw new Error('"Agora não" devia esconder o convite por 14 dias (deu ' + dias + ')');
    await pg.reload(); await pg.waitForTimeout(3300);
    if (await pg.$('#app-invite')) throw new Error('o convite voltou depois do "Agora não"');
  }],
];

(async () => {
  fs.mkdirSync(SAIDA, { recursive: true });
  const br = await chromium.launch();
  let falhas = 0;
  for (const [nome, hash, cen, w, h, clicar] of TELAS) {
    if (FILTRO.length && !FILTRO.some((f) => nome.includes(f))) continue;
    const pg = await br.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: w < 500 ? 2 : 1.25,
      ...(cen.ua ? { userAgent: cen.ua, isMobile: true, hasTouch: true } : {}) });
    const erros = [];
    pg.on('pageerror', (e) => erros.push(e.message));
    pg.on('console', (m) => m.type() === 'error' && !/404|Failed to load resource/.test(m.text()) && erros.push(m.text()));
    await pg.addInitScript((c) => {
      window.__ROLE = c.role; window.__ADMIN = !!c.admin; window.__MODE = c.mode || '';
      if (c.deslogado) window.__NOSESSION = true;
      if (c.bloqueado) window.__BLOQUEADO = true;
      if (c.teste) window.__TESTE = true;
    }, cen);
    await pg.route('**/*', async (rt) => {
      const u = new URL(rt.request().url());
      if (u.host === 'cdn.jsdelivr.net') {
        return rt.fulfill({ contentType: 'text/javascript', body: FALSO });
      }
      if (u.host === 'brasilapi.com.br') {
        return rt.fulfill({ contentType: 'application/json', headers: { 'access-control-allow-origin': '*' },
          body: JSON.stringify({ razao_social: 'EMPRESA TESTE LTDA', descricao_situacao_cadastral: 'ATIVA', municipio: 'ARCOS', uf: 'MG' }) });
      }
      if (u.host === 'app.local' || u.host === cen.host) {
        const arq = path.join(RAIZ, u.pathname === '/' ? 'index.html' : u.pathname);
        if (arq.startsWith(RAIZ) && fs.existsSync(arq)) return rt.fulfill({ path: arq });
      }
      return rt.fulfill({ status: 404, body: '' });
    });
    await pg.goto(`http://${cen.host || 'app.local'}/#` + hash);
    await pg.waitForTimeout(900);
    if (typeof clicar === 'function') {
      try { await clicar(pg); } catch (e) { erros.push('passo do teste: ' + e.message); }
      await pg.waitForTimeout(600);
    }
    else if (clicar) { await pg.click(clicar); await pg.waitForTimeout(400); }
    await pg.screenshot({ path: path.join(SAIDA, `${nome}.png`), fullPage: true });
    console.log(`${erros.length ? 'ERRO' : 'ok  '}  ${nome}${erros.length ? '  ' + erros.join(' | ') : ''}`);
    if (erros.length) falhas++;
    await pg.close();
  }
  await br.close();
  console.log(`\nPrints em ${SAIDA}. ${falhas ? falhas + ' tela(s) com erro.' : 'Nenhum erro de JavaScript.'}`);
  process.exit(falhas ? 1 : 0);
})();
