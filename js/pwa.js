// ============================================================
// APP INSTALÁVEL (PWA): service worker, botão "Instalar o app" (Android/Chrome)
// e convite discreto para quem ainda não instalou ("Agora não" esconde por 14 dias).
// A tela com o passo a passo fica em views/instalar.js (#/instalar).
// ============================================================
import { ICON, toast } from './ui.js?v=202612131312';

const DIAS_CONVITE = 14;
const K_CONVITE = 'buscaqui_convite_app_ate'; // até quando o convite fica escondido (data em ms)
const K_INSTALADO = 'buscaqui_app_instalado';
const ATRASO_CONVITE = 2500; // espera um pouco antes de mostrar o convite

let pedido = null; // evento beforeinstallprompt guardado (Android/Chrome/Edge)
const ouvintes = new Set();
const avisar = () => ouvintes.forEach((f) => { try { f(); } catch { /* tela já fechou */ } });

// ---------- armazenamento do navegador (pode falhar em aba anônima) ----------
const ler = (k) => { try { return localStorage.getItem(k); } catch { return null; } };
const gravar = (k, v) => { try { localStorage.setItem(k, v); } catch { /* sem armazenamento: tudo bem */ } };

// ---------- onde estamos ----------
export function platform() {
  const ua = navigator.userAgent || '';
  if (/iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) return 'ios';
  if (/Android/i.test(ua)) return 'android';
  return 'computador';
}

// Navegador de dentro de outro app (Instagram, Facebook, WhatsApp...): não instala, precisa abrir no navegador.
export function inAppBrowser() {
  return /FBAN|FBAV|FB_IAB|Instagram|Line\/|WhatsApp|TikTok|musical_ly|Snapchat/i.test(navigator.userAgent || '');
}

export function isInstalled() {
  try {
    return window.matchMedia('(display-mode: standalone)').matches ||
      window.matchMedia('(display-mode: minimal-ui)').matches || navigator.standalone === true;
  } catch { return false; }
}

export const canPrompt = () => !!pedido;

// Abre a janela do próprio navegador para instalar. Sem a janela disponível, vai para o passo a passo.
export async function install() {
  if (!pedido) { location.hash = '#/instalar'; return false; }
  const ev = pedido;
  pedido = null; // o navegador só deixa usar uma vez
  try {
    await ev.prompt();
    const { outcome } = await ev.userChoice;
    if (outcome === 'accepted') { marcarInstalado(); toast('Pronto! O BuscAqui está sendo instalado. ✅'); return true; }
  } catch (e) { console.warn('instalar', e); }
  avisar();
  return false;
}

function marcarInstalado() { gravar(K_INSTALADO, '1'); fecharConvite(); avisar(); }

// ---------- convite ----------
function conviteEscondido() {
  if (ler(K_INSTALADO)) return true;
  const ate = Number(ler(K_CONVITE) || 0);
  return ate > Date.now();
}

export function agoraNao() {
  gravar(K_CONVITE, String(Date.now() + DIAS_CONVITE * 864e5));
  fecharConvite();
}

function deveConvidar() {
  if (isInstalled() || conviteEscondido() || inAppBrowser()) return false;
  if (location.hash.startsWith('#/instalar')) return false;
  const p = platform();
  return p === 'ios' || p === 'android'; // no computador o convite não aparece (há o link "Instalar app")
}

function fecharConvite() { document.getElementById('app-invite')?.remove(); }

export function mostrarConvite() {
  if (!deveConvidar() || document.getElementById('app-invite')) return;
  const box = document.createElement('div');
  box.id = 'app-invite';
  box.className = 'app-invite';
  box.setAttribute('role', 'dialog');
  box.setAttribute('aria-label', 'Instalar o app BuscAqui');
  box.innerHTML = `
    <img src="assets/icone.png" alt="" width="44" height="44">
    <div class="app-invite-txt"><b>Instale o app BuscAqui</b><span>Abra direto da tela inicial do celular. É grátis.</span></div>
    <div class="app-invite-btns">
      <button type="button" class="btn btn-primary btn-sm" data-instalar>${pedido ? 'Instalar' : 'Como instalar'}</button>
      <button type="button" class="link-btn" data-depois>Agora não</button>
    </div>`;
  box.querySelector('[data-depois]').onclick = agoraNao;
  box.querySelector('[data-instalar]').onclick = async () => {
    if (pedido) { await install(); fecharConvite(); }
    else { fecharConvite(); location.hash = '#/instalar'; }
  };
  document.body.appendChild(box);
}

// Chamado a cada troca de tela: esconde na tela "Como instalar" e ajusta o texto do botão.
function atualizarConvite() {
  const box = document.getElementById('app-invite');
  if (!box) return;
  if (!deveConvidar()) return fecharConvite();
  const b = box.querySelector('[data-instalar]');
  if (b) b.textContent = pedido ? 'Instalar' : 'Como instalar';
}

// Telas que mostram o botão "Instalar o app" se redesenham quando a situação muda.
export function onChange(f) { ouvintes.add(f); return () => ouvintes.delete(f); }

// ---------- início ----------
export function startPwa() {
  if ('serviceWorker' in navigator && window.isSecureContext) {
    window.addEventListener('load', () => {
      navigator.serviceWorker.register('sw.js').catch((e) => console.warn('service worker', e));
    });
  }
  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault(); // não mostra a barrinha do Chrome; usamos o nosso botão
    pedido = e;
    atualizarConvite();
    avisar();
  });
  window.addEventListener('appinstalled', marcarInstalado);
  window.addEventListener('hashchange', () => setTimeout(atualizarConvite, 0));
  setTimeout(mostrarConvite, ATRASO_CONVITE);
}
