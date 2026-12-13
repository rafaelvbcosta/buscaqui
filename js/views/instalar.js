import { state } from '../store.js?v=202612131238';
import { ICON } from '../ui.js?v=202612131238';
import { platform, isInstalled, canPrompt, install, inAppBrowser, onChange } from '../pwa.js?v=202612131238';

// ============================================================
// COMO INSTALAR O APP (#/instalar) — abre logado ou não.
// Botão "Instalar o app" quando o navegador permite (Android/Chrome) e passo a passo
// ilustrado (desenhos feitos em HTML/CSS, sem imagens) para Android, iPhone e computador.
// ============================================================
const ic = (d, extra = '') => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" ${extra}>${d}</svg>`;
const SHARE = ic('<path d="M12 3v12M8 7l4-4 4 4"/><path d="M8 11H6a1 1 0 0 0-1 1v8a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-8a1 1 0 0 0-1-1h-2"/>');
const PLUS_SQ = ic('<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M12 8v8M8 12h8"/>');
const DOTS_V = ic('<circle cx="12" cy="5" r="1.3" fill="currentColor"/><circle cx="12" cy="12" r="1.3" fill="currentColor"/><circle cx="12" cy="19" r="1.3" fill="currentColor"/>');
const INSTALL_PC = ic('<rect x="3" y="4" width="18" height="12" rx="2"/><path d="M8 20h8M12 16v4M12 7v6M9.5 10.5 12 13l2.5-2.5"/>');
const BOOK = ic('<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20V3H6.5A2.5 2.5 0 0 0 4 5.5z"/>');
const TABS = ic('<rect x="7" y="7" width="13" height="13" rx="2"/><path d="M4 16V5a1 1 0 0 1 1-1h11"/>');
const ICONE = '<img src="assets/icone.png" alt="">';

const phone = (inner) => `<div class="mock" aria-hidden="true"><div class="mock-screen">${inner}</div></div>`;
const pagina = (dim = false) => `<div class="mk-page${dim ? ' dim' : ''}"><img src="assets/logo.png" alt="" class="mk-logo">
  <i class="mk-line"></i><i class="mk-line s"></i><i class="mk-card"></i><i class="mk-card"></i></div>`;
const home = () => `<div class="mk-home">${'<i></i>'.repeat(6)}<span class="mk-app mk-hl">${ICONE}<small>BuscAqui</small></span>${'<i></i>'.repeat(2)}</div>`;

const PASSOS = {
  iphone: [
    [`Abra <b>www.buscaquiarcos.com.br</b> no <b>Safari</b> e toque no botão <b>Compartilhar</b>
      ${SHARE} (quadrado com uma seta para cima), na barra de baixo.`,
      'No iPhone mais novo, se o botão não aparecer, toque antes nos <b>três pontinhos ⋯</b> ao lado do endereço.',
      phone(`${pagina()}<div class="mk-safari"><div class="mk-url">buscaquiarcos.com.br</div>
        <div class="mk-tools"><span>${ICON.back}</span><span class="flip">${ICON.back}</span><span class="mk-hl">${SHARE}</span><span>${BOOK}</span><span>${TABS}</span></div></div>`)],
    [`Role a lista para baixo e toque em <b>Adicionar à Tela de Início</b> ${PLUS_SQ}.`,
      'Não achou? No fim da lista, toque em <b>Editar ações</b> e ligue a opção.',
      phone(`${pagina(true)}<div class="mk-sheet"><div class="mk-sheet-head">${ICONE}<div><b>BuscAqui</b><small>buscaquiarcos.com.br</small></div></div>
        <div class="mk-row">Copiar ${ICON.copy}</div><div class="mk-row">Adicionar aos Favoritos ${ICON.star}</div>
        <div class="mk-row mk-hl">Adicionar à Tela de Início ${PLUS_SQ}</div></div>`)],
    ['Confira o nome <b>BuscAqui</b> e toque em <b>Adicionar</b>, no canto de cima.',
      'Se aparecer a opção <b>Abrir como App Web</b>, deixe ligada.',
      phone(`<div class="mk-nav"><span class="mk-blue">Cancelar</span><b>Tela de Início</b><span class="mk-blue mk-hl">Adicionar</span></div>
        <div class="mk-addrow">${ICONE}<div><div class="mk-input">BuscAqui</div><small>buscaquiarcos.com.br</small></div></div>`)],
    ['Pronto! O ícone do <b>BuscAqui</b> aparece na tela inicial. Toque nele para abrir.',
      'No iPhone, o app pede para <b>entrar de novo</b> com seu e-mail e senha na primeira vez.', phone(home())],
  ],
  android: [
    ['Abra <b>www.buscaquiarcos.com.br</b> no <b>Chrome</b> e toque nos <b>três pontinhos ⋮</b>, no canto de cima.',
      '', phone(`<div class="mk-chrome"><div class="mk-url">buscaquiarcos.com.br</div><span class="mk-hl">${DOTS_V}</span></div>${pagina()}`)],
    ['Toque em <b>Instalar app</b>.', 'Em alguns celulares o nome é <b>Adicionar à tela inicial</b>.',
      phone(`<div class="mk-chrome"><div class="mk-url">buscaquiarcos.com.br</div><span>${DOTS_V}</span></div>${pagina(true)}
        <div class="mk-menu"><div>Nova guia</div><div>Histórico</div><div>Favoritos</div><div class="mk-hl">${INSTALL_PC} Instalar app</div><div>Compartilhar</div></div>`)],
    ['Na janela que abrir, toque em <b>Instalar</b>.', '',
      phone(`${pagina(true)}<div class="mk-dialog"><b>Instalar app</b><div class="mk-addrow">${ICONE}<div><b>BuscAqui</b><small>buscaquiarcos.com.br</small></div></div>
        <div class="mk-dialog-btns"><span>Cancelar</span><span class="mk-hl">Instalar</span></div></div>`)],
    ['Pronto! O ícone do <b>BuscAqui</b> aparece na tela inicial (ou na lista de aplicativos). Toque nele para abrir.',
      '', phone(home())],
  ],
};

function passos(lista) {
  return `<ol class="steps">${lista.map(([txt, dica, mock], i) => `
    <li class="card step"><div class="step-txt"><span class="step-n">${i + 1}</span><p>${txt}</p>
      ${dica ? `<p class="muted small">${dica}</p>` : ''}</div>${mock}</li>`).join('')}</ol>`;
}

const COMPUTADOR = `<div class="card step-pc">
  <p>No <b>Google Chrome</b> ou no <b>Microsoft Edge</b>:</p>
  <ol>
    <li>Abra <b>www.buscaquiarcos.com.br</b>.</li>
    <li>Na barra de endereço, clique no ícone de instalar <span class="inline-ic">${INSTALL_PC}</span>
      (fica do lado direito, perto da estrela).</li>
    <li>Clique em <b>Instalar</b>. O BuscAqui ganha um atalho na área de trabalho e abre em janela própria.</li>
  </ol>
  <p class="muted small">Não apareceu o ícone? Abra o menu <b>⋮</b> do navegador e procure <b>Instalar BuscAqui</b>
    (no Chrome fica em <b>Transmitir, salvar e compartilhar</b>).</p></div>`;

export function instalar(el, _p, ctx) {
  const plat = platform();
  let aba = plat === 'ios' ? 'iphone' : plat === 'android' ? 'android' : 'computador';

  const draw = () => {
    const instalado = isInstalled();
    const topo = instalado
      ? `<div class="notice ok">${ICON.check} <div><b>Você já está usando o app BuscAqui.</b> Ele abre pelo ícone da tela inicial.</div></div>`
      : canPrompt()
        ? `<div class="install-now"><button class="btn btn-primary btn-lg btn-block" id="btn-instalar">${ICON.download} Instalar o app</button>
            <p class="muted small center-txt">O celular vai perguntar se você quer instalar. Toque em <b>Instalar</b>.</p></div>`
        : inAppBrowser()
          ? `<div class="notice warn">${ICON.globe} <div>Você abriu o BuscAqui por dentro de outro aplicativo (como Instagram,
              Facebook ou WhatsApp). Para instalar, toque nos <b>três pontinhos</b> e escolha <b>Abrir no navegador</b>
              (Chrome ou Safari). Depois siga os passos abaixo.</div></div>`
          : '';
    el.innerHTML = `
      <div class="${state.user ? '' : 'legal-wrap'}"><div class="stack narrow install-page">
        ${state.user ? '' : `<a href="#/" class="back-link">${ICON.back} Voltar</a>`}
        <section class="card install-hero">
          <img src="assets/icone.png" alt="" class="install-icon">
          <div><h1>Instale o app BuscAqui</h1>
            <p>Tenha o BuscAqui na tela inicial do celular, como um aplicativo.</p>
            <ul class="checks">
              <li>${ICON.check} Abre com um toque, sem digitar o endereço</li>
              <li>${ICON.check} Tela cheia, sem a barra do navegador</li>
              <li>${ICON.check} Grátis, ocupa pouco espaço e se atualiza sozinho</li>
            </ul></div>
        </section>
        ${topo}
        ${instalado ? '' : `
        <h2>Passo a passo</h2>
        <div class="seg" role="tablist">
          ${[['android', 'Android'], ['iphone', 'iPhone'], ['computador', 'Computador']].map(([k, n]) =>
            `<button type="button" role="tab" data-aba="${k}" class="${aba === k ? 'on' : ''}" aria-selected="${aba === k}">${n}</button>`).join('')}
        </div>
        ${aba === 'computador' ? COMPUTADOR : passos(PASSOS[aba])}`}
      </div></div>`;
    el.querySelectorAll('[data-aba]').forEach((b) => { b.onclick = () => { aba = b.dataset.aba; draw(); }; });
    el.querySelector('#btn-instalar')?.addEventListener('click', async () => { await install(); draw(); });
  };

  draw();
  // Quando o navegador libera (ou usa) o botão de instalar, redesenha — enquanto esta tela estiver aberta.
  const sair = onChange(() => { if (el.isConnected && ctx.alive()) draw(); else sair(); });
}
