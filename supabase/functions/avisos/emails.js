// BuscAqui — textos dos e-mails de avisos (candidaturas).
// Arquivo "puro": não envia nada, só monta assunto + HTML + texto. Usado pela Edge Function (index.ts)
// e pelo teste tools/testes/emails-avisos.js (que gera as prévias).
// Regra: nunca colocar dados do candidato no e-mail da empresa (só nome da vaga e quantidade).

export const SITE = 'https://www.buscaquiarcos.com.br/';

const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) =>
  ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

const plural = (n, um, varios) => `${n} ${n === 1 ? um : varios}`;

function dataHora(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (isNaN(d)) return '';
  const f = (o) => new Intl.DateTimeFormat('pt-BR', { timeZone: 'America/Sao_Paulo', ...o }).format(d);
  return `${f({ day: '2-digit', month: '2-digit' })} às ${f({ hour: '2-digit', minute: '2-digit' })}`;
}

// Texto de cada mudança de status (o candidato vê os detalhes no site, em Candidaturas)
export function textoStatus(it) {
  const vaga = it.vaga || 'vaga', emp = it.empresa || 'a empresa';
  switch (it.status) {
    case 'em_analise':
      return { titulo: `Seu currículo está em análise`,
               texto: `A empresa ${emp} abriu seu currículo para a vaga ${vaga} e está analisando.` };
    case 'entrevista': {
      const q = dataHora(it.interview_at);
      return { titulo: `Convite para entrevista!`,
               texto: `A empresa ${emp} quer conversar com você sobre a vaga ${vaga}` +
                      (q ? `, no dia ${q}` : '') + `. Veja o local e os detalhes no site, em Candidaturas.` };
    }
    case 'aprovada':
      return { titulo: `Parabéns! Sua candidatura foi aprovada`,
               texto: `A empresa ${emp} aprovou sua candidatura para a vaga ${vaga}. Veja os detalhes no site e fique atento ao telefone.` };
    case 'recusada':
      return { titulo: `Atualização da vaga ${vaga}`,
               texto: `Desta vez a empresa seguiu com outros candidatos. Não desanime: novas vagas aparecem no BuscAqui toda semana.`,
               recusada: true };
    default:
      return { titulo: `Sua candidatura mudou`, texto: `A vaga ${vaga} teve uma atualização. Veja no site.` };
  }
}

function botao(href, rotulo) {
  return `<p style="text-align:center;margin:24px 0">
    <a href="${esc(href)}" style="background:#0EAC40;color:#ffffff;padding:13px 26px;border-radius:10px;text-decoration:none;font-weight:bold;display:inline-block">${esc(rotulo)}</a>
  </p>`;
}

function moldura(ola, corpo, comoDesligar) {
  return `<div style="font-family:Arial,Helvetica,sans-serif;max-width:520px;margin:0 auto;color:#142019;line-height:1.5">
  <p style="font-size:18px;color:#003515;margin:0 0 12px"><b>${esc(ola)}</b></p>
  ${corpo}
  <p style="font-size:13px;color:#5e6b63;border-top:1px solid #e3e8e4;padding-top:12px;margin-top:20px">
    ${esc(comoDesligar)}<br>
    BuscAqui · Encontre. Conecte. Trabalhe. · Arcos - MG<br>
    www.buscaquiarcos.com.br · Dúvidas: buscaqui.arcos@gmail.com</p>
</div>`;
}

const DESLIGAR = 'Não quer mais receber estes avisos? Entre no site, abra Minha conta e desligue "Receber e-mails de avisos".';

// m = um item de avisos_pendentes(): { tipo, nome, total, vagas[{vaga,qtd}], itens[{status,interview_at,vaga,empresa}] }
export function montar(m) {
  if (m.tipo === 'empresa') {
    const total = Number(m.total) || 0;
    const vagas = m.vagas || [];
    const assunto = vagas.length === 1
      ? `${plural(total, 'candidato novo', 'candidatos novos')} na vaga ${vagas[0].vaga}`
      : `${plural(total, 'candidato novo', 'candidatos novos')} nas suas vagas`;
    const lista = vagas.map((v) =>
      `<li style="margin:4px 0"><b>${esc(v.vaga)}</b>: ${esc(plural(Number(v.qtd) || 0, 'candidato novo', 'candidatos novos'))}</li>`).join('');
    const corpo = `<p>Sua empresa recebeu candidaturas no <b>BuscAqui</b>:</p>
  <ul style="padding-left:20px;margin:8px 0 0">${lista}</ul>
  <p>Entre no site para ver os currículos e chamar quem combina com a vaga.</p>
  ${botao(SITE + '#/minhas-vagas', 'Ver candidatos')}`;
    const texto = `Olá${m.nome ? ', ' + m.nome : ''}!\n\nSua empresa recebeu candidaturas no BuscAqui:\n` +
      vagas.map((v) => `- ${v.vaga}: ${plural(Number(v.qtd) || 0, 'candidato novo', 'candidatos novos')}`).join('\n') +
      `\n\nVeja os candidatos em: ${SITE}#/minhas-vagas\n\n${DESLIGAR}\nBuscAqui · Arcos - MG`;
    return { assunto, html: moldura(m.nome ? `Olá, ${m.nome}!` : 'Olá!', corpo, DESLIGAR), texto };
  }

  // candidato
  const itens = (m.itens || []).map((it) => ({ ...it, ...textoStatus(it) }));
  const ordem = { aprovada: 0, entrevista: 1, em_analise: 2, recusada: 3 };
  itens.sort((a, b) => (ordem[a.status] ?? 9) - (ordem[b.status] ?? 9));
  const assunto = itens.length === 1 ? itens[0].titulo : `Novidades em ${itens.length} candidaturas`;
  const soRecusa = itens.length > 0 && itens.every((i) => i.recusada);
  const blocos = itens.map((i) => `<div style="border:1px solid #e3e8e4;border-radius:10px;padding:12px 14px;margin:10px 0">
    <p style="margin:0 0 4px;color:#003515"><b>${esc(i.titulo)}</b></p>
    <p style="margin:0;font-size:15px">${esc(i.texto)}</p>
  </div>`).join('');
  const corpo = `<p>Tem novidade nas suas candidaturas do <b>BuscAqui</b>:</p>
  ${blocos}
  ${soRecusa ? botao(SITE + '#/vagas', 'Ver vagas') : botao(SITE + '#/candidaturas', 'Ver minhas candidaturas')}`;
  const texto = `Olá${m.nome ? ', ' + m.nome : ''}!\n\nTem novidade nas suas candidaturas do BuscAqui:\n\n` +
    itens.map((i) => `* ${i.titulo}\n  ${i.texto}`).join('\n\n') +
    `\n\n${soRecusa ? 'Ver vagas: ' + SITE + '#/vagas' : 'Ver minhas candidaturas: ' + SITE + '#/candidaturas'}` +
    `\n\n${DESLIGAR}\nBuscAqui · Arcos - MG`;
  return { assunto, html: moldura(m.nome ? `Olá, ${m.nome}!` : 'Olá!', corpo, DESLIGAR), texto };
}
