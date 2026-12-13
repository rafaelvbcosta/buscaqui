// BuscAqui — Edge Function "avisos" (Supabase › Edge Functions).
// Quem chama: o agendador do banco (pg_cron, a cada 10 minutos, só quando há aviso pendente).
// O que faz: pega os avisos pendentes (avisos_pendentes), envia cada e-mail pelo Gmail do BuscAqui
// e marca como enviado (avisos_enviado). Sem a senha interna (x-avisos-token) o banco recusa tudo.
//
// Configuração no painel do Supabase (o Rafael faz; nunca pela conversa nem no repositório):
//   - segredo GMAIL_SENHA_APP = senha de app do Gmail buscaqui.arcos@gmail.com
//   - publicar com "Verify JWT" DESLIGADO (quem protege é o x-avisos-token)
// Usa só a chave PÚBLICA (publishable), igual ao site. Nunca a secret/service_role.

import { createClient } from 'npm:@supabase/supabase-js@2.49.4';
import nodemailer from 'npm:nodemailer@6.9.16';
import { montar } from './emails.js';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL') ?? 'https://tjfzpobrqqoecktotlzy.supabase.co';
const CHAVE_PUBLICA = 'sb_publishable_WyWjrMPiFsQPdk-i68fDIg_ldIibDYG'; // a mesma do js/config.js
const REMETENTE = 'buscaqui.arcos@gmail.com';

const resposta = (status: number, corpo: unknown) =>
  new Response(JSON.stringify(corpo), { status, headers: { 'Content-Type': 'application/json' } });

Deno.serve(async (req) => {
  if (req.method !== 'POST') return resposta(405, { erro: 'use POST' });
  const token = req.headers.get('x-avisos-token') ?? '';
  if (!token) return resposta(401, { erro: 'sem token' });

  const senha = Deno.env.get('GMAIL_SENHA_APP');
  if (!senha) return resposta(500, { erro: 'falta o segredo GMAIL_SENHA_APP' });

  const db = createClient(SUPABASE_URL, CHAVE_PUBLICA, { auth: { persistSession: false } });
  const { data: lista, error } = await db.rpc('avisos_pendentes', { p_token: token });
  if (error) return resposta(error.message?.includes('TOKEN_INVALIDO') ? 401 : 500, { erro: error.message });

  const gmail = nodemailer.createTransport({
    host: 'smtp.gmail.com', port: 465, secure: true,
    auth: { user: REMETENTE, pass: senha.replace(/\s+/g, '') },
  });

  let enviados = 0;
  const falhas: string[] = [];
  for (const m of (lista ?? []) as Record<string, unknown>[]) {
    try {
      const { assunto, html, texto } = montar(m);
      await gmail.sendMail({ from: `BuscAqui <${REMETENTE}>`, to: String(m.email), subject: assunto, html, text: texto });
      const { error: e2 } = await db.rpc('avisos_enviado', { p_token: token, p_msg: m });
      if (e2) throw e2;
      enviados++;
    } catch (e) {
      // não para os outros e-mails; o que falhou volta na próxima rodada
      falhas.push(`${m.tipo}: ${(e as Error)?.message ?? e}`);
    }
  }
  return resposta(200, { pendentes: (lista ?? []).length, enviados, falhas });
});
