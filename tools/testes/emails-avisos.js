// Testa os e-mails de avisos de candidaturas (supabase/functions/avisos) SEM internet e SEM enviar nada:
//  1) os textos (emails.js): empresa sem dados do candidato, recusado gentil, HTML escapado;
//  2) a Edge Function (index.ts) com banco e Gmail falsos: token, envio, marcação de enviado, falha de um e-mail.
// Uso (na raiz):  node tools/testes/emails-avisos.js [pasta-para-previas]
//   Com a pasta, salva o HTML de cada exemplo e (se houver Playwright) um print .png.
import { register, createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const raiz = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const pasta = path.join(raiz, 'supabase/functions/avisos');
const { montar } = await import(pathToFileURL(path.join(pasta, 'emails.js')).href);

let falhas = 0;
const ok = (cond, nome) => { console.log(`${cond ? 'OK  ' : 'FALHOU'} ${nome}`); if (!cond) falhas++; };

// ---------- 1) textos ----------
const EXEMPLOS = {
  'empresa-1-vaga': { tipo: 'empresa', nome: 'Padaria Pão Dourado', total: 2, vagas: [{ vaga: 'Ajudante de padeiro', qtd: 2 }] },
  'empresa-varias': { tipo: 'empresa', nome: 'Mercado Bom Preço', total: 4,
    vagas: [{ vaga: 'Repositor', qtd: 3 }, { vaga: 'Operador de caixa', qtd: 1 }] },
  'candidato-entrevista': { tipo: 'candidato', nome: 'Maria', itens: [
    { status: 'entrevista', interview_at: '2026-12-16T17:00:00Z', vaga: 'Auxiliar de limpeza', empresa: 'Hotel Arcos' }] },
  'candidato-aprovado': { tipo: 'candidato', nome: 'João', itens: [
    { status: 'aprovada', vaga: 'Servente de obra', empresa: 'Construtora Pedra Forte' }] },
  'candidato-em-analise': { tipo: 'candidato', nome: 'Ana', itens: [
    { status: 'em_analise', vaga: 'Atendente', empresa: 'Lanchonete Sabor' }] },
  'candidato-recusado': { tipo: 'candidato', nome: 'Carlos', itens: [
    { status: 'recusada', vaga: 'Ajudante de cozinha', empresa: 'Restaurante Mineiro' }] },
  'candidato-varias': { tipo: 'candidato', nome: 'Paula', itens: [
    { status: 'recusada', vaga: 'Repositor', empresa: 'Mercado Bom Preço' },
    { status: 'entrevista', interview_at: '2026-12-18T12:30:00Z', vaga: 'Auxiliar administrativo', empresa: 'Escritório Contábil' }] },
};
const r = Object.fromEntries(Object.entries(EXEMPLOS).map(([k, m]) => [k, montar(m)]));

ok(r['empresa-1-vaga'].assunto === '2 candidatos novos na vaga Ajudante de padeiro', 'empresa: assunto com quantidade e nome da vaga');
ok(r['empresa-varias'].assunto === '4 candidatos novos nas suas vagas', 'empresa: várias vagas num e-mail só');
ok(/Repositor<\/b>: 3 candidatos novos/.test(r['empresa-varias'].html), 'empresa: lista cada vaga com a quantidade');
ok(r['empresa-1-vaga'].html.includes('#/minhas-vagas'), 'empresa: botão leva para Minhas vagas');
const dadosCand = /currículo de|telefone:|whatsapp|@|cpf/i;
ok(!dadosCand.test(r['empresa-1-vaga'].texto.replace('buscaqui.arcos@gmail.com', '')), 'empresa: e-mail sem dados do candidato');
ok(r['candidato-entrevista'].assunto === 'Convite para entrevista!' && r['candidato-entrevista'].texto.includes('16/12 às 14:00'),
  'candidato: entrevista com data no horário de Brasília');
ok(r['candidato-aprovado'].assunto.startsWith('Parabéns'), 'candidato: aprovado');
ok(r['candidato-em-analise'].texto.includes('está analisando'), 'candidato: em análise');
ok(r['candidato-recusado'].texto.includes('Desta vez a empresa seguiu com outros candidatos. Não desanime: novas vagas aparecem no BuscAqui toda semana.')
  && r['candidato-recusado'].html.includes('Ver vagas') && r['candidato-recusado'].html.includes('#/vagas'),
  'candidato: recusado com texto gentil e botão Ver vagas');
ok(r['candidato-varias'].assunto === 'Novidades em 2 candidaturas' &&
   r['candidato-varias'].html.indexOf('entrevista') < r['candidato-varias'].html.indexOf('outros candidatos'),
  'candidato: várias candidaturas num e-mail, boa notícia primeiro');
ok(Object.values(r).every((x) => x.html.includes('Receber e-mails de avisos') && x.texto.includes('Receber e-mails de avisos')),
  'todos: explicam como desligar os avisos');
const perigo = montar({ tipo: 'empresa', nome: '<script>x</script>', total: 1, vagas: [{ vaga: '<img src=x onerror=alert(1)>', qtd: 1 }] });
ok(!perigo.html.includes('<img') && !perigo.html.includes('<script>'), 'HTML do nome da vaga/empresa é escapado');

// ---------- 2) Edge Function com banco e Gmail falsos ----------
const falsos = `
export function createClient() { return globalThis.__db; }
export default { createTransport: () => globalThis.__gmail };`;
register('data:text/javascript,' + encodeURIComponent(`
export async function resolve(spec, ctx, next) {
  if (spec.startsWith('npm:')) return { url: 'data:text/javascript,' + encodeURIComponent(${JSON.stringify(falsos)}), shortCircuit: true };
  return next(spec, ctx);
}`));

const TOKEN = 'senha-interna-certa';
const pend = [
  { tipo: 'empresa', user_id: 'u1', email: 'empresa@teste', nome: 'Empresa X', ate: '2026-12-13T10:00:00Z', total: 1, vagas: [{ vaga: 'Vaga A', qtd: 1 }] },
  { tipo: 'candidato', user_id: 'u2', email: 'falha@teste', nome: 'Bia', itens: [{ id: 'a1', status: 'aprovada', vaga: 'Vaga A', empresa: 'Empresa X' }] },
  { tipo: 'candidato', user_id: 'u3', email: 'cand@teste', nome: 'Rui', itens: [{ id: 'a2', status: 'recusada', vaga: 'Vaga B', empresa: 'Empresa Y' }] },
];
const marcados = [], enviados = [];
globalThis.__db = {
  async rpc(nome, args) {
    if (args.p_token !== TOKEN) return { data: null, error: { message: 'TOKEN_INVALIDO' } };
    if (nome === 'avisos_pendentes') return { data: pend, error: null };
    if (nome === 'avisos_enviado') { marcados.push(args.p_msg.user_id); return { data: null, error: null }; }
    return { data: null, error: { message: 'rpc desconhecida ' + nome } };
  },
};
globalThis.__gmail = {
  async sendMail(msg) { if (msg.to === 'falha@teste') throw new Error('SMTP fora do ar'); enviados.push(msg); },
};
let handler, segredo = 'abcd efgh ijkl mnop';
globalThis.Deno = { env: { get: (k) => (k === 'GMAIL_SENHA_APP' ? segredo : undefined) }, serve: (fn) => { handler = fn; } };
await import(pathToFileURL(path.join(pasta, 'index.ts')).href);

const chama = async (headers = {}, method = 'POST') => {
  const res = await handler(new Request('http://x/avisos', { method, headers, body: method === 'POST' ? '{}' : undefined }));
  return { status: res.status, corpo: await res.json() };
};
ok((await chama({}, 'GET')).status === 405, 'função: só aceita POST');
ok((await chama()).status === 401, 'função: sem senha interna não faz nada');
ok((await chama({ 'x-avisos-token': 'errada' })).status === 401 && enviados.length === 0, 'função: senha interna errada não envia nada');
segredo = undefined;
ok((await chama({ 'x-avisos-token': TOKEN })).status === 500 && enviados.length === 0, 'função: sem o segredo do Gmail avisa o erro');
segredo = 'abcd efgh ijkl mnop';
const res = await chama({ 'x-avisos-token': TOKEN });
ok(res.status === 200 && res.corpo.enviados === 2 && res.corpo.falhas.length === 1, 'função: envia os e-mails e conta a falha');
ok(marcados.join() === 'u1,u3', 'função: marca como enviado só quem recebeu (quem falhou tenta de novo depois)');
ok(enviados.every((m) => m.from === 'BuscAqui <buscaqui.arcos@gmail.com>' && m.html && m.text), 'função: remetente BuscAqui, com HTML e texto');
ok(enviados[1].subject === 'Atualização da vaga Vaga B', 'função: assunto montado pelo emails.js');

// ---------- prévias ----------
const saida = process.argv[2];
if (saida) {
  fs.mkdirSync(saida, { recursive: true });
  let browser;
  try { browser = await createRequire(import.meta.url)('playwright').chromium.launch(); } catch { console.log('(sem Playwright: só HTML)'); }
  for (const [nome, x] of Object.entries(r)) {
    const pagina = `<!doctype html><meta charset="utf-8"><body style="margin:0;background:#f3f5f4;padding:16px">
<div style="max-width:560px;margin:0 auto;background:#fff;border-radius:12px;padding:20px">
<p style="font:13px Arial;color:#5e6b63;margin:0 0 4px">De: BuscAqui &lt;buscaqui.arcos@gmail.com&gt;</p>
<p style="font:bold 16px Arial;margin:0 0 16px;padding-bottom:12px;border-bottom:1px solid #e3e8e4">Assunto: ${x.assunto.replace(/</g, '&lt;')}</p>
${x.html}</div></body>`;
    fs.writeFileSync(path.join(saida, nome + '.html'), pagina);
    if (browser) {
      const p = await browser.newPage({ viewport: { width: 600, height: 400 }, deviceScaleFactor: 2 });
      await p.setContent(pagina);
      await p.screenshot({ path: path.join(saida, nome + '.png'), fullPage: true });
      await p.close();
    }
  }
  if (browser) await browser.close();
  console.log('Prévias em ' + saida);
}

if (falhas) { console.log(`\n${falhas} teste(s) falharam.`); process.exit(1); }
console.log('\nTodos os testes dos e-mails de avisos passaram.');
