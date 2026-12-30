# BuscAqui — status do projeto

> Atualizado em **13/12/2026**. Base: branch `main` (PR #32, app instalável) + PR #33 (notificações de candidaturas).
> Regras, arquitetura e como testar estão em **`CLAUDE.md`**.
> Legenda: ✅ confirmado no código · 🧪 testado pelo Rafael no site real · ⚠️ não confirmado (ver seção 9).

## 1. Situação geral
- Site **no ar** em https://www.buscaquiarcos.com.br/ (domínio próprio com HTTPS) — 🧪.
- **Ainda não aberto ao público.** O Rafael está testando e preparando a divulgação.
- Supabase configurado: `setup.sql` mais recente (com `feedbacks`) rodado no projeto real — 🧪 (Rafael confirmou
  "Success" antes do merge do PR #16).
- Documentação e testes automatizados (`CLAUDE.md`, `PROJECT_STATUS.md`, `README.md`, `tools/testes/`) entram
  na `main` pelo PR #17.

## 2. Funcionalidades implementadas
| Área | O que funciona | Status |
|---|---|---|
| Cadastro e login | E-mail/senha, escolha de perfil, nova senha por e-mail, sair | ✅ 🧪 |
| Página inicial | "Oportunidades de vagas e serviços em Arcos."; texto deixa claro o que é grátis (trabalhador, currículo, perfil do autônomo) e "Comece com 30 dias grátis" para empresas (sem dizer que tudo é gratuito); rodapé "Feito para Arcos - MG" e links legais | ✅ 🧪 |
| Candidato | Vagas com busca, categoria, salário e favoritas; detalhe; candidatura; Minhas candidaturas (status, entrevista); Currículo fácil; prévia; PDF grátis com rodapé em cada página A4; envio de PDF próprio | ✅ 🧪 |
| Empresa | Cadastro com CNPJ (BrasilAPI), logo encaixada no quadro, painel, vagas (Bairro, salário único), candidatos (aprovar/recusar/entrevista/WhatsApp), página pública | ✅ 🧪 |
| Empresa — serviços | `#/divulgar`: vários serviços (até 3 sem Profissional), etiqueta "Empresa", botão "Editar divulgação" no cartão e na página | ✅ 🧪 |
| Autônomo | Perfil em 4 etapas com CPF, lista "Encontrar profissional", pedidos de serviço, "Oferecer serviço" pelo WhatsApp, botão "Editar meu perfil" no cartão | ✅ 🧪 |
| Pedidos de serviço | Publicar, "Meus pedidos" no topo, "Já resolvi", excluir | ✅ 🧪 |
| Planos e Pix | Teste 30 dias por CNPJ, Básico, Profissional, Autônomo Destaque, pedido com código, confirmação pelo admin, renovação soma dias, vagas pausadas ao vencer | ✅ 🧪 (fluxo Básico testado) |
| Pacote 3 vagas | R$ 24,90, 3 vagas em 90 dias (publicar ou renovar), "Publicar usando o pacote", botões "com o pacote", vagas restantes em Planos/painel | ✅ (PR #25) |
| Vaga avulsa e renovação | R$ 9,90 por vaga (30 dias no ar), "Continuar para o pagamento" no formulário, "Ver Pix"/"Renovar" em Minhas vagas, cartão em Planos, pedidos `VA-` em Pagamentos | ✅ (PR #24) |
| Promoção de lançamento | Data em Admin › Configurações; vagas grátis 30 dias no ar; teste começa depois; avisos no painel/Planos/formulário; vaga "Vencida" | ✅ (PR #23) |
| Destaques | Selo e topo da lista com revezamento | ✅ |
| Admin | Visão geral, usuários (busca, duplicados por telefone, documento, verificar CNPJ, dar plano, bloquear), pagamentos, moderação, configurações (chave Pix cadastrada) | ✅ 🧪 |
| Sugestões | `#/sugestao` (menu lateral + quadro em Minha conta), `#/admin/sugestoes` com filtros, anotação e WhatsApp | ✅ 🧪 |
| Privacidade (LGPD) | CPF protegido (`user_docs`), páginas `#/privacidade` e `#/termos`, aceite gravado no cadastro, Excluir minha conta | ✅ 🧪 |
| App instalável (PWA) | `manifest.webmanifest` (ícone e cores do site), service worker `sw.js` (busca sempre na internet primeiro; sem internet mostra "Sem internet"), botão **Instalar o app** no Android/Chrome, tela **Como instalar** (`#/instalar`, passo a passo ilustrado para Android, iPhone e computador), convite discreto no celular com **Agora não** (some por 14 dias), quadro em Minha conta e links no rodapé/menu lateral | ✅ (PR #32) |
| Notificações de candidaturas | Número de **candidatos novos** em "Minhas vagas" (menu) e aviso no painel, zera ao abrir a lista da vaga (marca "Novo" em cada candidato novo); **e-mail para a empresa** (máx. 1 por hora, agrupado, só nome da vaga e quantidade); **e-mail para o candidato** quando a candidatura muda (em análise, entrevista, aprovado, não selecionado — texto gentil + "Ver vagas"); opção **Receber e-mails de avisos** em Minha conta (ligada por padrão). Envio: `pg_cron` a cada 10 min → Edge Function `avisos` → Gmail `buscaqui.arcos@gmail.com` | ✅ 🧪 (PR #33; Gmail e Edge Function configurados e e-mails testados no site real em 30/12/2026) |
| Cache | `?v=` em todos os arquivos (`tools/versao.py`) | ✅ |

## 3. Em desenvolvimento
**Site de teste e contas de teste** (PR #40, pedido do Rafael em 30/12/2026, para testar mudanças sem atrapalhar os
usuários). O plano grátis do Supabase só permite 2 projetos e os 2 já são usados (`buscaqui` e `ponto-equipe`), então
não há banco de teste separado. Solução grátis:
1. **Contas de teste** (`profiles.is_test`, só o admin marca em Admin › Usuários › "Marcar como teste"): contas de
   teste e contas reais não se enxergam (empresa, vagas, divulgação, pedidos de serviço; conta de teste não se candidata
   a vaga real). Garantido no banco (RLS, funções `can_see_owner`/`can_see_company`/`can_see_job`).
2. **Site de teste** no **Cloudflare Pages** (grátis), ligado ao GitHub (projeto `buscaqui-teste`, sem build, pasta
   raiz); a branch de trabalho tem endereço próprio de prévia (abaixo). Mostra a mudança ANTES do merge; usa o mesmo banco. Faixa no
   topo: amarela com conta de teste, vermelha com conta real ("o que você publicar aparece para todos"). `_headers`
   pede ao Google para não indexar o `*.pages.dev`.
   - [x] Conta no Cloudflare (`rafaelvbcosta@gmail.com`) e projeto **`buscaqui-teste`** (Pages, "Continue to Pages"
     no fim da tela "Create an app"; sem build) criados pelo Rafael em 30/12/2026. A lista de branches do Cloudflare
     deu erro, então a **branch de produção ficou `main`** (`buscaqui-teste.pages.dev` = cópia do site oficial) e a
     branch de trabalho sai como **prévia** do Cloudflare em **https://claude-sleepy-thompson-oqj14.buscaqui-teste.pages.dev** (o Cloudflare corta o nome
     da branch; o endereço aparece também na verificação "Cloudflare Pages" de cada commit no GitHub). Publicação
     conferida pelo Claude em 30/12 ("Deploy successful").
   - [x] Supabase › Authentication › URL Configuration › Redirect URLs: `https://claude-sleepy-thompson-oqj14.buscaqui-teste.pages.dev/**` (feito pelo Rafael em 30/12)
     (senão a confirmação de e-mail e "Esqueci minha senha" feitos no site de teste voltam para o site oficial).
   - Limite: mudança no banco ainda precisa do `setup.sql` no banco oficial **antes** do teste (escrever sempre de um
     jeito que não quebre a versão no ar).

**Notificações de candidaturas** (PR #33): **concluídas em 30/12/2026**. `setup.sql` rodado, segredo
`GMAIL_SENHA_APP` salvo pelo Rafael, Edge Function `avisos` publicada (Verify JWT desligado) e teste no site real
com e-mail da empresa ("1 candidato novo") e do candidato ("Convite para entrevista!") chegando. A empresa e a vaga
de teste (CNPJ fictício 99.999.999/0001-91) foram apagadas do banco; a conta `rafaelvbcosta+empresa@gmail.com` ficou
para outros testes (o Rafael apaga depois).

**Novos modelos de cobrança para empresas** (aprovado pelo Rafael em 07/11/2026, em etapas). Motivo: em cidade
pequena, muitas empresas contratam pouco e o plano mensal assusta.
1. ✅ **Promoção de lançamento** (PR #23, mexe no banco; no ar, ainda sem data): data escolhida pelo admin; vagas grátis para todas as
   empresas, 30 dias no ar cada; teste de 30 dias começa depois da promoção para quem entrar nela.
2. ✅ **Vaga avulsa R$ 9,90** (30 dias no ar) e **Renovar vaga R$ 9,90** (+30 dias), com Pix e código `VA-XXXX`,
   confirmação em Admin › Pagamentos (PR #24, mexe no banco; no ar). Vaga nova sem plano fica "Aguardando pagamento".
3. ✅ **Pacote de 3 vagas R$ 24,90** (usar em até 90 dias, 1 Pix só, código `P3-XXXX`), cada vaga usada = 30 dias no
   ar para publicar ou renovar; textos de Planos e Termos atualizados (PR #25, mexe no banco).
4. [ ] Atualizar a **apresentação para empresas** (artifact) com promoção, vaga avulsa e pacote — fora do site.
Planos mensais continuam: Básico R$ 29,90 (5 vagas/mês) e Profissional R$ 49,90. Escadinha: 1–2 vagas → avulsa;
3+ → Básico; muitas ou serviços → Profissional.
✅ Decisão do Rafael (07/11/2026): as **empresas reais cadastradas antes do lançamento** (3 em 07/11) também começam o
teste de 30 dias **depois da promoção**. Isso é feito **no dia do lançamento**, depois de salvar a data da promoção
(ver checklist da seção 4), com este SQL (só tem efeito com a promoção valendo):
`update public.trial_registry set started_at = public.promo_ends() where public.promo_active() and cnpj in (select public.only_digits(cnpj) from public.companies where owner_id is not null and created_at < '2026-11-08');`

**LGPD concluída no site** em 03/11/2026 (testada pelo Rafael no site real 🧪):
1. ✅ CPF protegido na tabela `user_docs` (só o dono e o admin leem) — PR #18.
2. ✅ Páginas **Política de privacidade** (`#/privacidade`) e **Termos de uso** (`#/termos`), contato
   `buscaqui.arcos@gmail.com`, links no cadastro/rodapé/menu/Minha conta, aceite gravado no cadastro
   (`profiles.terms_version` e `terms_accepted_at`; contas antigas ficam vazias) — PR #19.
3. ✅ **"Excluir minha conta"** em Minha conta (`delete_my_account()`; ficam só o CNPJ em `trial_registry` e as
   sugestões sem nome) — PR #20.
4. Decisões do Rafael: site **só para maiores de 18 anos**; reembolso em até 7 dias mantido (CDC, art. 49).

## 4. Checklist ANTES DE PUBLICAR OFICIALMENTE (lembrar o Rafael)
> **Lançamento planejado (dito pelo Rafael em 30/12/2026): segunda semana de janeiro de 2027.** Nessa data ele
> começa as preparações seguindo esta lista. O lembrete semanal de 04/01/2027 avisa que falta uma semana.
> O Rafael pediu (03/11/2026) para ser **lembrado destes itens antes do lançamento oficial**. Sempre que ele falar
> em abrir o site ao público, divulgar, lançar ou cadastrar as empresas fundadoras, mostre esta lista e confira
> item por item. Também entra no lembrete semanal de segunda-feira.
- [x] **Responsável nas páginas de Privacidade e Termos** (30/12/2026, PR #41): **Lydiane Claret Ribeiro da Costa,
      CPF** (informado pelo Rafael; constantes `RESPONSAVEL_NOME`/`RESPONSAVEL_DOC` em `js/ui.js`). Se abrir CNPJ,
      trocar ali.
- [ ] **Revisão dos textos** de Privacidade e Termos **por um advogado** (foram escritos pelo Claude a partir do
      código).
- [x] **E-mails do site pelo Gmail** (07/11/2026): o e-mail embutido do Supabase só entrega para a equipe do
      projeto, então "Esqueci minha senha" e a confirmação não chegavam aos usuários. Agora: Authentication → Emails →
      SMTP Settings com `smtp.gmail.com`, porta 465, usuário `buscaqui.arcos@gmail.com` e **senha de app** do Google
      (verificação em duas etapas ligada nessa conta). Limite do Gmail: ~500 e-mails/dia. Aviso do Supabase de que o
      Gmail é "pessoal" é esperado (pode cair no Spam às vezes; se crescer, trocar por Resend). Testado 🧪.
- [x] **Modelos de e-mail em português** (Confirm signup e Reset password), com botão verde. Testado 🧪.
- [x] **"Confirm email" ligado** (Authentication → Sign In / Providers → topo da página, "User Signups"). Cadastro
      novo testado do começo ao fim 🧪.
- [x] **Contas de teste apagadas** pelo botão Excluir minha conta (`+candidato`, `+profissional`, `+empresa`,
      `+teste2`) em 07/11/2026. Sobrou só `rafaelvbcosta+admin@gmail.com` e as contas de pessoas reais.
- [x] **Exemplos apagados** (`supabase/remover-exemplos.sql`, que agora também marca `exemplos_removidos` e impede
      o `setup.sql` de recriá-los) — PR #22.
- [ ] **Teste completo no site real antes da publicação** (pedido do Rafael em 07/11/2026), com contas novas
      `rafaelvbcosta+testeN@gmail.com`, apagadas no fim com "Excluir minha conta":
      cadastro com confirmação de e-mail e "Esqueci minha senha"; candidato (currículo, PDF, candidatar-se);
      empresa nova (CNPJ, publicar vaga no teste grátis, ver candidato); **vaga avulsa** (Pix com código VA-,
      confirmar em Admin › Pagamentos, vaga no ar, Renovar); **pacote 3 vagas** (comprar, confirmar, publicar e renovar
      com o pacote); **promoção** (salvar uma data, publicar grátis, apagar a data); autônomo (perfil com CPF, aparecer
      em "Encontrar profissional"); celular e computador.
- [ ] **No dia do lançamento:** (1) Admin › Configurações › preencher a data da promoção e Salvar; (2) pedir ao Claude
      para rodar o ajuste do teste das empresas antigas (SQL na seção 3) e conferir.
- [ ] Atualizar a **apresentação para empresas** com promoção, vaga avulsa (R$ 9,90) e pacote (R$ 24,90).
- [ ] **E-mails com o domínio do site** (recomendado antes do lançamento, decidido deixar para depois em 10/11/2026):
      os e-mails de confirmação estão caindo no **Spam** (remetente Gmail, link do Supabase, domínio novo). Solução:
      enviar por **Resend** (grátis, 3.000/mês) de `noreply@buscaquiarcos.com.br`, com **SPF, DKIM e DMARC** no
      Registro.br, e o link do botão apontando para o próprio site. Também simplifica as notificações. Por enquanto:
      textos novos dos e-mails (`supabase/emails/`) e aviso "olhe no Spam" nas telas (PR #28).
- [x] **Notificações de candidaturas**: feitas no PR #33 (aviso no site + e-mails), configuradas e testadas no
      site real em 30/12/2026.
- [ ] Empresas fundadoras: ideia aprovada em 07/11/2026, mas o Rafael pediu para **não implementar ainda** (detalhes
      no `CLAUDE.md`, seção 9, item 6). Lembrar.
- [ ] Marketing: preencher sobrenome, WhatsApp e e-mail no último slide da apresentação; confirmar a oferta de
      "empresa fundadora" e as metas da estratégia (ver seção 7).
- [x] Supabase gratuito **pausa após 7 dias sem uso**: aconteceu em 21/11/2026 (o Rafael reativou com "Restore project",
      nenhum dado perdido) e **de novo em 25/11** (reativado pelo Claude em 26/11): uma leitura a cada 3 dias não
      bastou — a documentação do Supabase pede "algumas consultas ao banco **todos os dias**". Agora o GitHub Actions
      `.github/workflows/manter-supabase-ativo.yml` roda **4 vezes por dia** com 3 leituras cada (PR #31). Se pausar
      de novo: painel → **Resume/Restore project** (até 90 dias depois da pausa, sem perder dados).

## 5. Bugs e pontos de atenção conhecidos
| # | Descrição | Onde | Gravidade |
|---|---|---|---|
| 2 | No celular, "Enviar sugestão" não está no menu de baixo (só no quadro de Minha conta, acessada pela foto no topo). Admin no celular também não tem "Sugestões" no menu de baixo (acessa pela Visão geral) | `js/app.js` | Baixa (decisão de espaço) |
| 4 | Sem aviso antes do plano vencer (o usuário só vê quando vence) | — | Média (ideia futura) |
| 5 | Datas de plano/teste exibidas na tela usam o relógio do aparelho; o banco é quem decide de verdade | `js/store.js` | Baixa |
| 6 | Filtros salvos antigos no navegador podem conter `mod` (modalidade, removida); é ignorado | `js/views/candidato.js` | Nenhuma |
| 7 | Ícone do app de 512 px foi ampliado do `icone.png` (192 px): fica um pouco menos nítido na tela de abertura do Android. Se houver o arquivo original da logo em alta resolução, trocar `assets/app-*.png` e `apple-touch-icon.png` | `assets/` | Baixa |
| 8 | No iPhone, o app instalado tem login separado do Safari (pede e-mail e senha na primeira vez; a tela "Como instalar" avisa). Links de e-mail (confirmar cadastro, nova senha) abrem no navegador, não no app | iOS | Nenhuma (limite do iPhone) |
| 9 | E-mails de avisos: saem a cada 10 minutos (não na hora) e no máximo 1 por hora por pessoa; se a candidatura mudar várias vezes nesse tempo, vai só a situação mais recente. Podem cair no Spam (remetente Gmail; ver checklist "E-mails com o domínio do site"). Limite do Gmail ~500 e-mails/dia somando os de login | `supabase/functions/avisos`, `setup.sql` | Baixa |

Nenhum bug de funcionamento foi relatado pelo Rafael em aberto.
Corrigidos: PR #18 — CPF do autônomo podia ser lido por empresas que recebiam a candidatura dele (falha de
privacidade). PR #19 — menu lateral do autônomo tinha dois itens "Meu perfil"; o de dados da conta (`#/perfil`) virou
**"Minha conta"** para todos os perfis (os números dos bugs acima foram mantidos).

## 6. Decisões tomadas (e por quê)
- Site estático + Supabase gratuito: custo zero e manutenção simples para iniciante.
- Regras de negócio no **banco** (RLS/gatilhos) para não serem burladas pelo navegador.
- **Pix manual** primeiro (sem taxa); pagamento automático só com muitos clientes.
- Teste grátis **por CNPJ** e documentos **únicos e travados** para evitar cadastro duplicado.
- Plano vencido **pausa** em vez de apagar (cliente volta com tudo ao pagar).
- **Um cartão por empresa** na lista de serviços (lista não fica poluída; destaque justo).
- PDF do currículo **grátis** com propaganda (cobrar seria fácil de burlar e afastaria o público).
- **Sem avisos "em breve"** no site (não criar expectativa).
- Admin dentro do próprio site (opção B), conta separada.
- Domínio `buscaquiarcos.com.br` com `www` como principal.

## 7. Materiais de marketing (fora do repositório)
Criados em 02-03/11/2026 como artifacts no claude.ai (privados; o Rafael compartilha pelo menu Compartilhar):
- Apresentação para empresas (11 slides): https://claude.ai/artifact/Bz6cjopoDYW6ReMpp3Q6kS
- Estratégia de divulgação e aquisição: https://claude.ai/artifact/D2memvvBDcQV3QWpXa5h2o
- Folder para redes sociais (3 posts 1080×1350 + 1 story 1080×1920): https://claude.ai/artifact/RbPWun8ubP9F7G39D3jbdL
- Guia do projeto (documento + .docx): https://claude.ai/artifact/ShY6BobY5zzKoB9sBahxaV (desatualizado desde o PR #8)
- Vídeos MP4 de 15 s (painel LED 1920×1080 e celular 1080×1920), entregues como arquivos na conversa; os arquivos
  ficaram só no ambiente temporário do Claude (o Rafael tem as cópias baixadas). Usam empresas fictícias.

## 8. Documentação × código (conferência de 03/11/2026)
- `CLAUDE.md` antigo dizia que funcionalidades futuras "aparecem como Em breve" → **corrigido** (não aparecem mais).
- `CLAUDE.md` antigo não listava `js/views/sugestoes.js` nem `PROJECT_STATUS.md` → **corrigido**.
- `README.md` estava desatualizado (filtro por modalidade, lista "Em breve", sem Admin/planos/Pix/CNPJ/sugestões)
  → **atualizado no PR #17**.
- Guia do projeto (artifact) também desatualizado.

## 9. Informações não confirmadas
- ⚠️ Chamada **real** à BrasilAPI nunca foi testada pelo Claude (ambiente sem internet); o Rafael não relatou teste
  com CNPJ real.
- ⚠️ Fluxos de planos **Profissional** e **Autônomo Destaque**, recusa de pagamento, bloqueio de conta, vaga
  pausando ao vencer e limite de 5 vagas/mês foram testados só no banco local, não no site real.
- ⚠️ Se a tarefa agendada de lembrete semanal continua ativa depende da conta do Rafael (id
  `trig_01WH61tmoqyXCDSifKYYvdrx`; última verificação em 03/11/2026: ativa).
- ⚠️ Regras atuais do Google Play (teste fechado, valores) não foram conferidas.
- ⚠️ Metas, orçamento (~R$ 600) e oferta de "empresa fundadora" do material de marketing são **sugestões** ainda
  não aprovadas pelo Rafael.
- ⚠️ Os textos de privacidade e termos foram escritos pelo Claude a partir do código; **não** foram revisados por
  advogado.

## 10. Histórico de alterações (PRs, todos com merge feito pelo Rafael)
| PR | Data | Mudança | Banco? |
|---|---|---|---|
| — | 01/11 | MVP + configuração (Supabase, Pages) | Sim |
| #1 | 01/11 | "Meus pedidos de serviço" | Não |
| #2 | 02/11 | Nova logo e ícone | Não |
| #3–#5 | 02/11 | Página inicial focada em Arcos (sem selo, sem sombreado) | Não |
| #6 | 02/11 | Um só campo de salário | Não |
| #7 | 02/11 | Empresas divulgam serviços | Sim |
| #8 | 02/11 | Admin, planos, Pix manual, CNPJ/CPF, teste por CNPJ, vagas pausadas | Sim |
| #9 | 02/11 | Vários serviços por empresa, botões do dono, `?v=` | Sim |
| #10–#11 | 02/11 | Rodapé do PDF (propaganda, pé de cada página) | Não |
| #12 | 02/11 | Docs do domínio próprio | Não |
| #13 | 02/11 | Logo encaixada no quadro | Não |
| #14 | 02/11 | Bairro na vaga, sem Cidade (candidato), sem filtro de modalidade | Não |
| #15 | 02/11 | Remove todos os "em breve" e o sino | Não |
| #16 | 02/11 | Sugestões e feedbacks | Sim |
| #17 | 03/11 | Documentação (`CLAUDE.md`, `PROJECT_STATUS.md`, `README.md`) e kit de testes `tools/testes/` (telas + banco). Sem mudança no site | Não |
| #18 | 03/11 | LGPD 1: CPF vai para a tabela protegida `user_docs` (empresa não vê mais o CPF de quem se candidata); CPF antigo migrado automaticamente | **Sim** |
| #19 | 03/11 | LGPD 2: páginas Política de privacidade e Termos de uso, links (cadastro, rodapé, menu, Minha conta), registro do aceite no cadastro; "Meu perfil" (conta) vira "Minha conta" | **Sim** |
| #20 | 03/11 | LGPD 3: botão "Excluir minha conta" (função `delete_my_account`, apaga arquivos e dados) | **Sim** |
| #21 | 03/11 | Documentação: checklist "antes de publicar oficialmente" (lembrete pedido pelo Rafael) | Não |
| #22 | 07/11 | Lançamento: `setup.sql` não recria os exemplos depois de `remover-exemplos.sql`; docs das configurações feitas no painel (Gmail, modelos de e-mail, Confirm email) e contas de teste apagadas | **Sim** (rodar `remover-exemplos.sql`) |
| #23 | 07/11 | Promoção de lançamento (etapa 1 dos novos modelos): `jobs.paid_until`, `promo_ate`, teste depois da promoção, avisos; ideia das empresas fundadoras nos lembretes | **Sim** |
| #24 | 07/11 | Vaga avulsa R$ 9,90 e renovação (etapa 2): `subscriptions.job_id`, plano `vaga_avulsa`, status de vaga `aguardando`, telas e Termos | **Sim** |
| #25 | 07/11 | Pacote de 3 vagas R$ 24,90 (etapa 3): `pacote3`, `credits_left`, `use_package_credit`; `jobs_protect` sem security definer; restrição de planos igual em todo o setup | **Sim** |
| #26 | 07/11 | Documentação: plano do dia do lançamento (data da promoção + teste das empresas antigas depois da promoção) | Não |
| #27 | 08/11 | Página inicial: tira o "gratuito" geral (só é grátis para candidatos/autônomos; empresas têm 30 dias grátis) e o "modalidade" (filtro removido no #14); item "teste completo no site real" no checklist | Não |
| #28 | 10/11 | Aviso "olhe também no Spam" na confirmação de cadastro, no Esqueci minha senha e no erro de e-mail não confirmado; textos novos dos e-mails em `supabase/emails/`; notificações de candidaturas e e-mail com domínio próprio anotados para depois | Não |
| #29 | 14/11 | Correções da bateria de testes do Rafael (partes 1–8): foto do PDF sem distorção; status real da candidatura no cartão e no detalhe da vaga (antes: sempre "Candidatado"); mensagens do login em português (senha igual à anterior etc.); pedido de serviço só com Bairro; autônomo sem campo Cidade, valor com R$ fixo + observação e, sem perfil, vai direto completar o perfil; atalho "Divulgar os serviços da minha empresa" em Serviços e em Empresa; "ativa até" em todas as vagas (no lugar de "no ar até"); contador de vagas do Básico (X de 5); Play Store nos lembretes | Não |
| #30 | 21/11 | "Despertador" do Supabase: GitHub Actions faz uma leitura pública no banco a cada 3 dias para o plano grátis não pausar (pausou em 21/11 por 7 dias sem uso) | Não |
| #31 | 26/11 | Despertador do Supabase passa de 1 leitura a cada 3 dias para 4 vezes por dia (3 leituras cada): o projeto pausou de novo em 25/11 | Não |
| #33 | 13/12 | Notificações de candidaturas (ideia 7): colunas de controle (`profiles.email_avisos`, `ultimo_aviso_em`, `jobs.candidates_seen_at`, `companies.avisado_ate`, `applications.aviso_status`/`aviso_interview_at`, antigas marcadas como já avisadas), funções `company_new_candidates`, `mark_candidates_seen`, `avisos_pendentes`/`avisos_enviado` (com senha interna em `avisos_config`), job `pg_cron` a cada 10 min, Edge Function `supabase/functions/avisos` (Gmail); número de candidatos novos no menu, aviso no painel e marca "Novo"; "Receber e-mails de avisos" em Minha conta; Política de privacidade (itens 3 e 5) e `TERMOS_VERSAO` 2026-12-13; campo de arquivo de "Trocar foto"/"Enviar logo" não aparece mais no computador; teste `tools/testes/emails-avisos.js` | **Sim** |
| #34 | 30/12 | Autônomo com **vários valores** (até 4, ex.: visita, diária, orçamento grátis): botão "+ Adicionar outro valor" no passo 4 do perfil, um por linha em `professionals.price`; cartão da lista mostra o 1º valor + "+N valores" e a página do autônomo mostra todos; telas novas no teste | Não |
| #35 | 30/12 | Botão **"Minha conta"** no topo do celular: antes era só a bolinha com as iniciais/foto, agora tem o texto "Minha conta" e borda (fica verde quando a tela está aberta). No computador continua com o primeiro nome | Não |
| #36 | 30/12 | iPhone: o menu de baixo ficava atrás da barrinha e dos cantos arredondados da tela no app instalado ("Pedidos" e "Candidaturas" cortados). `viewport-fit=cover` no `index.html` (estava com um valor inválido) e menu de baixo/topo respeitando a área segura da tela | Não |
| #37 | 30/12 | Sem internet: as telas mostravam o erro técnico em inglês ("TypeError: Load failed", visto no iPhone com modo avião). Agora aparece o quadro **"Sem internet"** com o botão **Tentar de novo** (`errorCard`/`isNetError` em `js/ui.js`), e as mensagens de erro de conexão saem em português; tela `sem-internet` no teste | Não |
| #38 | 30/12 | Aviso "Sem internet" do app: no iPhone o ícone aparecia quebrado (quadrado com "?"). O ícone agora vai embutido no próprio `sw.js` (não depende de buscar o arquivo sem internet); `CACHE` passa para `buscaqui-v2` | Não |
| #39 | 30/12 | Tela **Conta bloqueada** com o e-mail do suporte (`CONTATO_EMAIL`) à mostra e o botão **Escrever para o suporte** (abre o e-mail com assunto e o e-mail da conta já preenchidos); tela `conta-bloqueada` no teste | Não |
| #40 | 30/12 | **Contas de teste e site de teste**: `profiles.is_test` (só o admin marca, em Admin › Usuários, com filtro "Contas de teste"); conteúdo de conta de teste só aparece para contas de teste e vice-versa (RLS em `companies`, `jobs`, `professionals`, `service_requests` e no `applications_insert`); faixa "Site de teste"/"Conta de teste" no topo; `_headers` (não indexar o `*.pages.dev`); filtros em fileira (`.seg`) rolam para o lado no celular; testes de banco e 5 telas novas. **Também 30/12 (sem PR):** fim do roteiro de testes no site real; 6 contas de teste apagadas pelo Claude a pedido do Rafael e o teste grátis dos CNPJs 12.778.695/0001-16 e 41.136.544/0001-62 devolvido | **Sim** |
| #41 | 30/12 | **Responsável pelo site** nas páginas de Privacidade (item 1) e Termos (item 1): nome e CPF (`RESPONSAVEL_NOME`, `RESPONSAVEL_DOC` em `js/ui.js`); `TERMOS_VERSAO` 2026-12-30. Também vão neste PR as anotações do site de teste (endereço no Cloudflare e no Supabase) | Não |
| #32 | 13/12 | App instalável (PWA, ideia 5 parte 1): manifest, ícones do app (512, "maskable" e do iPhone com fundo branco), service worker com aviso "Sem internet", botão "Instalar o app", tela "Como instalar" (`#/instalar`), convite com "Agora não" por 14 dias, quadro em Minha conta; frase sobre o app na Política de privacidade (item 9); teste `tools/testes/app-instalavel.js` | Não |

## 11. Próximas etapas sugeridas
1. Configurações técnicas do lançamento **feitas** (07/11/2026). Faltam do checklist da seção 4: revisão jurídica e
   itens de marketing (responsável com CPF nas páginas legais desde 30/12/2026).
2. Corrigir os bugs da seção 5 que o Rafael quiser.
3. Cadastrar as 15–20 empresas fundadoras antes de divulgar (ver estratégia).
4. Ideias aprovadas (em ordem sugerida): ~~PWA "instalar app"~~ (feito, PR #32) → relatórios do Profissional →
   estatísticas do autônomo → pagamento automático → **Play Store (TWA, aproveita o PWA — o Rafael disse em
   13/12/2026 que é muito importante: não deixar esquecer)**. Notificações de candidaturas: feitas (PR #33).
   Notificações no celular: ficam para depois.
