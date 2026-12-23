# Publicar no Supabase (plano gratuito) e jogar no celular

Passo a passo para o dono do projeto. Leva uns 20 minutos. Quem roda os comandos é você, no seu
computador: a senha do banco e as chaves secretas nunca vão para o chat nem para o código. Só a
chave **publicável** vai no app.

Você precisa de: Node.js (para usar `npx`), o Flutter que já usa no Android Studio e este repositório
atualizado (`git pull` no branch `claude/adoring-ramanujan-x4gn36`).

## 1. Criar o projeto

1. Em supabase.com, crie uma conta e clique em **New project**, no plano Free.
2. Escolha a região **South America (São Paulo)** e defina uma senha do banco. Guarde a senha num
   lugar seguro.
3. Quando o projeto estiver pronto, anote o **Project ref**. É o código que aparece na URL do
   painel, `supabase.com/dashboard/project/<ref>`.

## 2. Login sem confirmação por e-mail (só para o teste)

Abra **Authentication → Sign In / Providers → Email** e desligue **Confirm email**. Assim a conta
criada no app entra direto. O plano gratuito manda poucos e-mails por hora.

## 3. Banco e servidor

Rode no terminal, na raiz do repositório:

```bash
npx supabase login
```

```bash
npx supabase link --project-ref SEU_REF
```

O `link` pede a senha do banco.

```bash
npx supabase db push
```

O `db push` aplica as migrações (tabelas, RLS, gatilhos).

```bash
npx supabase functions deploy jogo
```

O deploy publica a Edge Function `jogo`. As regras vão junto, pela cópia em
`supabase/functions/_shared/regras/`.

## 4. Criar o round de teste acelerado

Pegue a conexão do banco no painel: botão **Connect** (no topo) → **Session pooler** → URI. Use o
*Session pooler* e não a conexão direta: a direta só funciona com IPv6, e muitas redes não têm.
Troque `[YOUR-PASSWORD]` pela senha do banco.

No macOS ou Linux:

```bash
DATABASE_URL="postgresql://postgres.SEU_REF:SENHA@aws-0-sa-east-1.pooler.supabase.com:5432/postgres" npx deno run --allow-net --allow-env --allow-read=game_config.json ferramentas/criar_round.ts --nome "Teste 1" --ativar --treino --turnos-por-hora 30 --dias 3 --protecao-horas 2
```

No Windows (PowerShell), são dois comandos:

```powershell
$env:DATABASE_URL="postgresql://postgres.SEU_REF:SENHA@aws-0-sa-east-1.pooler.supabase.com:5432/postgres"
```

```powershell
npx deno run --allow-net --allow-env --allow-read=game_config.json ferramentas/criar_round.ts --nome "Teste 1" --ativar --treino --turnos-por-hora 30 --dias 3 --protecao-horas 2
```

O que cada opção faz:

- `--turnos-por-hora 30` dá 10× mais turnos que o normal (3 por hora). O máximo acumulado sobe na
  mesma proporção (1.080), então continua enchendo em 36 h.
- `--dias 3` faz o round durar 3 dias.
- `--protecao-horas 2` deixa a proteção de quem entra em 2 h, em vez de 72 h.
- `--treino` cria os impérios de treino, os alvos para jogar sozinho.

Só a cópia do config **deste round** muda: o `game_config.json` fica igual, e a versão gravada
aparece como `0.3-teste`. As viradas de dia continuam a cada 24 h: desgaste e o exercício militar
(1 por dia).

Para um round novo depois, encerre o atual (só pode haver um ativo). No painel, abra
**SQL Editor** e rode:

```sql
update rounds set estado = 'encerrado' where estado = 'ativo';
```

Depois rode o `criar_round` de novo, com outro `--nome`.

## 5. Rodar o app ligado ao servidor

A chave publicável fica em **Project Settings → API Keys → Publishable key** (`sb_publishable_...`).
Ela pode ir no app. A *secret key* nunca vai.

No Android Studio: **Run → Edit Configurations… → main.dart → Additional run args**:

```
--dart-define=SUPABASE_URL=https://SEU_REF.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_...
```

Rode no celular como você já faz. Sem esses dois valores, o app abre no modo demonstração.

No navegador, rode o mesmo de dentro da pasta `app`:

```bash
flutter run -d chrome --dart-define=SUPABASE_URL=https://SEU_REF.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_...
```

## 6. Jogar

Crie a conta no app (e-mail e senha), funde o império e jogue. Anote ou tire print do que achar
estranho ou feio: é a matéria do passo 7 (passada estética).

## Se algo der errado

- **O app mostra "sessão inválida" ou erro 401 em tudo**: publique de novo com
  `npx supabase functions deploy jogo --no-verify-jwt`. O servidor confere o login por conta própria,
  então essa checagem extra do Supabase não faz falta.
- **Erro "variável de ambiente CHAVE_PUBLICAVEL não definida"** (em **Edge Functions → jogo →
  Logs**): rode `npx supabase secrets set CHAVE_PUBLICAVEL=sb_publishable_...`.
- **O `criar_round` não conecta**: confira se usou a URI do *Session pooler* e trocou a senha.
- **"Nenhum round ativo" no app**: o `criar_round` ficou sem `--ativar`, ou o round já terminou.

## Custos

O plano Free não cobra nada. O projeto pausa depois de 7 dias sem uso; no painel, há um botão para
reativar. O banco tem limite de 500 MB, muito mais do que o teste vai usar.
