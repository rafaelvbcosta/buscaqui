// Service worker do BuscAqui (app instalável / PWA). Simples e sem build.
//
// O que faz:
// - Arquivos do próprio site (JS, CSS, imagens): busca SEMPRE na internet primeiro (o site nunca fica
//   desatualizado) e guarda uma cópia; se a conexão falhar no meio, usa a cópia.
// - Abrir o site sem internet: mostra o aviso "Sem internet" com o botão "Tentar de novo".
// - Supabase, fontes, CDN e qualquer outro endereço de fora: NÃO passam por aqui (vão direto para a internet).
//
// Mudou este arquivo de forma importante? Troque o número de CACHE (ex.: buscaqui-v2): as cópias antigas são
// apagadas. Os ?v= dos arquivos (tools/versao.py) continuam funcionando normalmente.
const CACHE = 'buscaqui-v1';
const OFFLINE_ICON = 'assets/icone.png';

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.add(OFFLINE_ICON)).catch(() => {}));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k !== CACHE) await caches.delete(k);
    await self.clients.claim();
  })());
});

const offlinePage = () => new Response(`<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><meta name="theme-color" content="#0EAC40">
<title>BuscAqui — sem internet</title>
<style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#f4f7f4;
font:16px/1.5 system-ui,-apple-system,'Segoe UI',Roboto,sans-serif;color:#142019;padding:1rem;box-sizing:border-box}
.c{background:#fff;border-radius:16px;padding:2rem 1.5rem;max-width:360px;text-align:center;box-shadow:0 4px 16px rgba(0,53,21,.08)}
img{width:72px;height:72px}h1{color:#003515;font-size:1.3rem;margin:.75rem 0 .5rem}p{color:#5e6b63;margin:0 0 1.25rem}
button{background:#0EAC40;color:#fff;border:0;border-radius:12px;padding:.8rem 1.4rem;font:inherit;font-weight:700;cursor:pointer}</style>
</head><body><div class="c"><img src="${OFFLINE_ICON}" alt="BuscAqui"><h1>Sem internet</h1>
<p>O BuscAqui precisa de internet para mostrar as vagas e os serviços. Confira o Wi-Fi ou os dados móveis.</p>
<button onclick="location.reload()">Tentar de novo</button></div></body></html>`,
{ headers: { 'Content-Type': 'text/html; charset=utf-8' } });

// Guarda a cópia e apaga as versões antigas do mesmo arquivo (outro ?v=), para não acumular.
async function guardar(req, res) {
  const c = await caches.open(CACHE);
  const url = new URL(req.url);
  for (const k of await c.keys()) {
    const u = new URL(k.url);
    if (u.pathname === url.pathname && u.search !== url.search) await c.delete(k);
  }
  await c.put(req, res);
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return; // Supabase, fontes, CDN: direto para a internet

  e.respondWith((async () => {
    try {
      const res = await fetch(req);
      if (res.ok && res.type === 'basic' && req.mode !== 'navigate') e.waitUntil(guardar(req, res.clone()).catch(() => {}));
      return res;
    } catch (err) {
      // Página sem internet: o site não funciona sem o banco, então mostra o aviso (e não uma tela que trava).
      if (req.mode === 'navigate') return offlinePage();
      const copia = await caches.match(req, { ignoreVary: true });
      if (copia) return copia;
      throw err;
    }
  })());
});
