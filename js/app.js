import { sb, configured, recoveryFromUrl } from './supabase.js?v=202612301510';
import { state, clearState, loadUserData, role, homeFor, isAdmin, loadNewCandidates, totalNewCandidates } from './store.js?v=202612301510';
import { ICON, esc, avatar, loading, errorCard, isNetError, CONTATO_EMAIL } from './ui.js?v=202612301510';
import * as auth from './views/auth.js?v=202612301510';
import * as cand from './views/candidato.js?v=202612301510';
import * as serv from './views/servicos.js?v=202612301510';
import * as emp from './views/empresa.js?v=202612301510';
import * as perfil from './views/perfil.js?v=202612301510';
import * as planos from './views/planos.js?v=202612301510';
import * as admin from './views/admin.js?v=202612301510';
import * as sugestoes from './views/sugestoes.js?v=202612301510';
import * as legal from './views/legal.js?v=202612301510';
import { instalar } from './views/instalar.js?v=202612301510';
import { startPwa } from './pwa.js?v=202612301510';

// ---------------------------------------------------------------
// Rotas (endereços das telas)
// ---------------------------------------------------------------
const PUBLIC = [
  { path: /^\/$/, view: auth.landing },
  { path: /^\/entrar$/, view: auth.login },
  { path: /^\/cadastro$/, view: auth.signup },
];

// Abrem logado ou não
const LEGAL = [
  { path: /^\/privacidade$/, view: legal.privacy },
  { path: /^\/termos$/, view: legal.terms },
  { path: /^\/instalar$/, view: instalar },
];

const ROUTES = [
  { path: /^\/nova-senha$/, view: auth.newPassword },
  { path: /^\/perfil$/, view: perfil.profile },
  // Candidato
  { path: /^\/vagas$/, view: cand.jobs },
  { path: /^\/vaga\/([\w-]+)$/, view: cand.jobDetail },
  { path: /^\/candidaturas$/, view: cand.applications },
  { path: /^\/curriculo$/, view: cand.resumeForm },
  { path: /^\/previa$/, view: cand.resumePreview },
  // Serviços
  { path: /^\/servicos$/, view: serv.hub },
  { path: /^\/profissionais$/, view: serv.professionals },
  { path: /^\/profissional\/([\w-]+)$/, view: serv.professionalDetail },
  { path: /^\/pedidos$/, view: serv.requests },
  { path: /^\/pedido-novo$/, view: serv.newRequest },
  { path: /^\/meu-servico$/, view: serv.myService },
  // Empresa
  { path: /^\/painel$/, view: emp.dashboard, roles: ['empresa'], needsCompany: true },
  { path: /^\/minhas-vagas$/, view: emp.myJobs, roles: ['empresa'], needsCompany: true },
  { path: /^\/vaga-form(?:\/([\w-]+))?$/, view: emp.jobForm, roles: ['empresa'], needsCompany: true },
  { path: /^\/candidatos\/([\w-]+)$/, view: emp.candidates, roles: ['empresa'], needsCompany: true },
  { path: /^\/empresa$/, view: emp.companyForm, roles: ['empresa'] },
  { path: /^\/divulgar$/, view: emp.companyServices, roles: ['empresa'], needsCompany: true },
  { path: /^\/planos$/, view: planos.plans, roles: ['empresa', 'profissional'] },
  { path: /^\/admin$/, view: admin.overview, admin: true },
  { path: /^\/admin\/usuarios$/, view: admin.users, admin: true },
  { path: /^\/admin\/pagamentos$/, view: admin.payments, admin: true },
  { path: /^\/admin\/moderacao$/, view: admin.moderation, admin: true },
  { path: /^\/admin\/config$/, view: admin.settings, admin: true },
  { path: /^\/admin\/sugestoes$/, view: sugestoes.adminList, admin: true },
  { path: /^\/sugestao$/, view: sugestoes.sendForm },
  { path: /^\/empresa\/([\w-]+)$/, view: emp.companyPage },
];

const NAV = {
  candidato: [
    ['/vagas', 'Vagas', 'briefcase'],
    ['/servicos', 'Serviços', 'tool'],
    ['/candidaturas', 'Candidaturas', 'list'],
    ['/curriculo', 'Currículo', 'file'],
    ['/previa', 'Prévia/PDF', 'download'],
  ],
  empresa: [
    ['/painel', 'Painel', 'chart'],
    ['/minhas-vagas', 'Minhas vagas', 'briefcase'],
    ['/empresa', 'Empresa', 'building'],
    ['/planos', 'Planos', 'star'],
    ['/servicos', 'Serviços', 'tool'],
  ],
  admin: [
    ['/admin', 'Visão geral', 'chart'],
    ['/admin/usuarios', 'Usuários', 'users'],
    ['/admin/pagamentos', 'Pagamentos', 'card'],
    ['/admin/moderacao', 'Moderação', 'shield'],
    ['/admin/config', 'Configurações', 'settings'],
  ],
  profissional: [
    ['/pedidos', 'Pedidos', 'list'],
    ['/servicos', 'Serviços', 'tool'],
    ['/meu-servico', 'Meu perfil', 'user'],
    ['/vagas', 'Vagas', 'briefcase'],
    ['/candidaturas', 'Candidaturas', 'file'],
  ],
};

const app = document.getElementById('app');
let renderToken = 0;
let shellRole = null;

function currentPath() {
  const h = location.hash.replace(/^#/, '');
  return h.startsWith('/') ? h.split('?')[0] : '/';
}

export function go(path) {
  if (currentPath() === path) render();
  else location.hash = '#' + path;
}

// ---------------------------------------------------------------
// Moldura do app (cabeçalho + menu lateral + menu inferior)
// ---------------------------------------------------------------
function renderShell() {
  const r = isAdmin() ? 'admin' : role();
  shellRole = r;
  const items = NAV[r] || NAV.candidato;
  const p = state.profile || {};
  const link = ([href, label, icon]) =>
    `<a href="#${href}" data-nav="${href}">${ICON[icon]}<span>${esc(label)}</span></a>`;
  app.innerHTML = `
    <header class="topbar">
      <a href="#${homeFor(r)}" class="brand"><img src="assets/logo.png" alt="BuscAqui"></a>
      <div class="topbar-actions">
        <a href="#/perfil" class="me" data-nav="/perfil" aria-label="Minha conta">${avatar(p.avatar_url, p.full_name, 32)}
          <span class="me-label">Minha conta</span>
          <span class="me-name">${esc((p.full_name || '').split(' ')[0] || 'Minha conta')}</span></a>
      </div>
    </header>
    <div class="shell">
      <nav class="sidenav" aria-label="Menu principal">
        ${items.map(link).join('')}
        <div class="sidenav-sep"></div>
        ${isAdmin() ? `<a href="#/admin/sugestoes" data-nav="/admin/sugestoes">${ICON.chat}<span>Sugestões</span></a>`
          : `<a href="#/sugestao" data-nav="/sugestao">${ICON.chat}<span>Enviar sugestão</span></a>`}
        <a href="#/perfil" data-nav="/perfil">${ICON.settings}<span>Minha conta</span></a>
        <button id="btn-logout" class="sidenav-logout">${ICON.logout}<span>Sair</span></button>
        <div class="sidenav-foot">Encontre. Conecte. Trabalhe.
          <span class="sidenav-legal"><a href="#/privacidade">Privacidade</a> · <a href="#/termos">Termos</a> · <a href="#/instalar">Instalar app</a></span></div>
      </nav>
      <div class="col-main">${testBar(p)}<main id="view" class="view"></main></div>
    </div>
    <nav class="bottomnav" aria-label="Menu">${items.map(link).join('')}</nav>`;
  document.getElementById('btn-logout').onclick = logout;
}

// Empresa: número de candidatos novos no item "Minhas vagas" (menu lateral e menu de baixo)
function paintNavCount() {
  const n = totalNewCandidates();
  document.querySelectorAll('[data-nav="/minhas-vagas"]').forEach((a) => {
    let b = a.querySelector('.nav-count');
    if (!n) { b?.remove(); a.removeAttribute('aria-label'); return; }
    if (!b) { b = document.createElement('b'); b.className = 'nav-count'; a.appendChild(b); }
    b.textContent = n > 99 ? '99+' : String(n);
    a.setAttribute('aria-label', `Minhas vagas, ${n} ${n === 1 ? 'candidato novo' : 'candidatos novos'}`);
  });
}
async function refreshNavCount() {
  if (role() !== 'empresa' || !state.company || isAdmin()) return;
  await loadNewCandidates();
  paintNavCount();
}

function markNav(path) {
  document.querySelectorAll('[data-nav]').forEach((a) => {
    const n = a.dataset.nav;
    const active = path === n || (n !== '/' && n !== '/admin' && path.startsWith(n + '/')) ||
      (n === '/vagas' && path.startsWith('/vaga/')) ||
      (n === '/servicos' && /^\/(profissionais|profissional|pedido-novo)/.test(path)) ||
      (n === '/minhas-vagas' && path.startsWith('/candidatos/')) ||
      (n === '/vaga-form' && path === '/vaga-form');
    a.classList.toggle('active', active);
  });
}

export async function logout() {
  await sb.auth.signOut();
  clearState();
  shellRole = null;
  location.hash = '#/';
  render();
}

// ---------------------------------------------------------------
// Desenha a tela atual
// ---------------------------------------------------------------
export async function render() {
  const token = ++renderToken;
  const alive = () => token === renderToken;
  document.getElementById('modal-root').innerHTML = '';

  if (!configured) return setupScreen();

  const path = currentPath();
  const ctx = { go, alive, render, refreshShell: () => { renderShell(); markNav(currentPath()); paintNavCount(); },
    refreshCounts: paintNavCount };

  if (!state.user) {
    shellRole = null;
    const pub = [...PUBLIC, ...LEGAL].find((r) => r.path.test(path));
    if (!pub) { location.hash = '#/'; return; }
    app.innerHTML = `${testBar({})}<main id="view" class="public"></main>`;
    return pub.view(document.getElementById('view'), path.match(pub.path).slice(1), ctx);
  }

  if (PUBLIC.some((r) => r.path.test(path))) { location.hash = '#' + homeFor(); return; }

  const route = [...ROUTES, ...LEGAL].find((r) => r.path.test(path));
  if (!route) { location.hash = '#' + homeFor(); return; }
  if (state.profile?.blocked) return blockedScreen();
  if (route.admin && !isAdmin()) { location.hash = '#' + homeFor(); return; }
  if (route.roles && !route.roles.includes(role())) { location.hash = '#' + homeFor(); return; }
  if (route.needsCompany && !state.company) { location.hash = '#/empresa'; return; }

  if (shellRole !== (isAdmin() ? 'admin' : role()) || !document.getElementById('view') || !document.querySelector('.shell')) renderShell();
  markNav(path);
  paintNavCount();
  // a tela de candidatos zera o número dela; nas outras telas o número é atualizado em segundo plano
  if (!path.startsWith('/candidatos/') && path !== '/painel' && path !== '/minhas-vagas') refreshNavCount();
  const view = document.getElementById('view');
  view.innerHTML = loading();
  window.scrollTo(0, 0);
  try {
    await route.view(view, path.match(route.path).slice(1), ctx);
  } catch (e) {
    console.error(e);
    if (alive()) view.innerHTML = isNetError(e) || navigator.onLine === false ? errorCard(e)
      : `<div class="card"><h2>Ops!</h2><p>Não foi possível abrir esta tela.</p><p class="muted">${esc(e.message || e)}</p></div>`;
  }
}

// Site de teste (Cloudflare Pages, endereço *.pages.dev) e contas de teste: faixa amarela no topo, para nunca
// confundir com o site oficial nem publicar algo de verdade sem querer.
export const testSite = () => /\.pages\.dev$/.test(location.hostname);
function testBar(p) {
  const site = testSite(), conta = !!p.is_test;
  if (!site && !conta) return '';
  if (p.is_admin) return '<div class="test-bar" role="note"><b>Site de teste</b> · conta Admin: você vê tudo, real e de teste.</div>';
  const txt = !p.id ? '<b>Site de teste</b> · entre com uma conta de teste.'
    : site && conta ? '<b>Site de teste</b> · conta de teste: o que você publicar só aparece para contas de teste.'
    : site ? '<b>Site de teste</b> · ATENÇÃO: esta conta não está marcada como teste. O que você publicar aparece para todos. Peça ao Admin para marcar.'
    : '<b>Conta de teste</b> · o que você publicar só aparece para outras contas de teste.';
  return `<div class="test-bar${site && !conta ? ' warn' : ''}" role="note">${txt}</div>`;
}

function blockedScreen() {
  shellRole = null;
  app.innerHTML = `
    <main class="public"><div class="auth-wrap"><div class="card auth-card center">
      ${ICON.ban}<h1>Conta bloqueada</h1>
      <p>Sua conta foi bloqueada pela administração do BuscAqui. Se acha que foi um engano, entre em contato com o suporte.</p>
      <div class="support-box"><p class="muted small">E-mail do suporte</p><p class="support-mail">${esc(CONTATO_EMAIL)}</p>
        <a class="btn btn-primary btn-block" href="mailto:${CONTATO_EMAIL}?subject=${encodeURIComponent('Conta bloqueada no BuscAqui')}&body=${encodeURIComponent(`Olá! Minha conta no BuscAqui foi bloqueada e acho que foi um engano.\n\nE-mail da conta: ${state.user?.email || ''}\n\nExplique aqui o que aconteceu:\n`)}">${ICON.mail || ''} Escrever para o suporte</a></div>
      <button class="btn btn-ghost" id="out">Sair</button>
    </div></div></main>`;
  document.getElementById('out').onclick = logout;
}

function setupScreen() {
  app.innerHTML = `
    <main class="public"><div class="setup card">
      <img src="assets/logo.png" alt="BuscAqui" class="setup-logo">
      <h1>Quase lá! Falta conectar o Supabase</h1>
      <p>O site já está no ar, mas ainda não sabe qual banco de dados usar.</p>
      <ol>
        <li>No GitHub, abra o arquivo <b>js/config.js</b> e clique no lápis ✏️ para editar.</li>
        <li>Cole a <b>Project URL</b> e a <b>Publishable key</b> do Supabase entre as aspas.</li>
        <li>Clique em <b>Commit changes</b> e aguarde cerca de 1 minuto.</li>
        <li>Atualize esta página.</li>
      </ol>
      <p class="muted">O passo a passo completo está no arquivo README.md do repositório.</p>
    </div></main>`;
}

// ---------------------------------------------------------------
// Início
// ---------------------------------------------------------------
async function start() {
  startPwa();
  if (!configured) return setupScreen();
  app.innerHTML = loading('Abrindo o BuscAqui...');

  sb.auth.onAuthStateChange((event, session) => {
    if (event === 'PASSWORD_RECOVERY') { location.hash = '#/nova-senha'; }
    if (event === 'SIGNED_OUT') { clearState(); }
    if (event === 'TOKEN_REFRESHED' && session) { state.session = session; state.user = session.user; }
  });

  const { data } = await sb.auth.getSession();
  if (data.session) {
    state.session = data.session;
    state.user = data.session.user;
    await loadUserData();
  }

  if (recoveryFromUrl && state.user) location.replace('#/nova-senha');
  else if (location.hash.includes('access_token') || location.hash.includes('error=')) location.replace('#/');

  window.addEventListener('hashchange', render);
  render();
}

export async function afterLogin(session) {
  state.session = session;
  state.user = session.user;
  await loadUserData();
  shellRole = null;
}

start();
