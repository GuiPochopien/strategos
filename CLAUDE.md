# Strategos (nome provisório)

Jogo de estratégia por turnos, em texto e números, inspirado no antigo Eixo do Mal, com civilizações antigas (Cartago, Roma, Egito, China Han, Bizâncio, Macedônia, Esparta, Pérsia, Mongóis) e regras baseadas em A Arte da Guerra. Rounds de 30 dias (alfa: 14).

## Fontes de verdade

- `game_config.json`: **todos** os números das regras v0.3. Nenhum número de regra fica fixo no código.
- `simulador/simround.py` (+ `simulador/regras_v03.json`): simulador em Python que validou as regras. É a referência numérica para os testes do pacote de regras. Não editar sem combinar com o dono do projeto.
- Protótipo de telas (claude.ai, Design "Protótipo das telas do jogo", slug 56aa9edd-1cc2-4dda-8b13-a43b5ee1d653):
  **fonte do visual do app**. Telas Império, Exército, Atacar, Relatório, Ranking, Oponente; pergaminho
  (#F3EEE4), carmim (#8C2F23), ouro velho (#C9A24B), títulos em Cinzel, números em Inter. Tokens em `app/lib/tema.dart`.
- `LEIA-ME.md`: visão geral do kit, ordem das fases e pontos para observar no alfa.
- `PUBLICAR.md`: passo a passo da publicação no Supabase (plano gratuito) e do round de teste acelerado.

## Decisões fixas

- **App em Flutter** (web primeiro, celular depois, mesmo código). O dono do projeto sabe Flutter e revisa o código: escrever Dart idiomático e legível.
- **Supabase**: login (Auth), PostgreSQL e funções no servidor em TypeScript (Edge Functions, Deno).
- **Toda regra roda no servidor.** O app só mostra telas e envia pedidos (intenções, como "construir 5 mercados"). Nunca confiar em números vindos do app: custos, produção, turnos e resultados são sempre recalculados no servidor.
- **Nenhum número de regra fixo no código**: tudo vem do `game_config.json`, versionado no banco e associado a cada round.
- **Turnos pelo relógio**: calculados pela hora do último acesso (3 por hora, máximo acumulado 108), sem tarefa agendada.
- **Ações em lote** (construir N, governar N, explorar N), com o custo total mostrado antes de confirmar (prévia calculada pelo servidor).
- **Ataques em transação com trava**: dois ataques ao mesmo alvo nunca rodam ao mesmo tempo.
- **Toda ação registrada num histórico** (para investigar trapaças e desfazer erros).

## Estrutura do repositório (aprovada)

```
game_config.json        fonte única dos números
simulador/              Python, só referência (não muda)
ferramentas/            gerar_referencia.py (valores do simulador para os testes); criar_round.ts e
                        criar_treino.ts (admin); gerar_demo.ts (dados do modo demonstração);
                        simular_jogadores.ts (jogadores automáticos num round local);
                        copiar_regras.ts (cópia das regras para o deploy)
pacotes/regras/         TypeScript puro (Deno), sem banco: config, turnos, economia, ações em lote,
                        combate, espionagem, sabotagem, estratagemas, trégua, ranking,
                        tutorial, alianças, fim do round
supabase/               config.jsonc (CLI 3.x), migrations/, testes/ (banco e servidor num Postgres local)
  functions/jogo/       Edge Function única: /round, /estado, /previa, /acao, /entrar, /alvos, /relatorios, /ranking,
                        /noticias, /ausencia, /alianca, /encerramento
  functions/_shared/    deps.ts (único ponto de imports externos), regras/ (cópia gerada de pacotes/regras), http, servico, servico_combate,
                        servico_ranking, servico_noticias, servico_tutorial,
                        servico_ausencia, servico_estratagemas, servico_aliancas, servico_encerramento, repositorio, pedidos
app/                    Flutter (web + Android): lib/api (interfaces, Supabase, demo), lib/modelos*.dart,
                        lib/telas (uma tela por arquivo; combate_textos e folhas_combate), test/
```

Modelo de dados aprovado: `config_regras`, `rounds`, `jogadores`, `imperios`, `imperio_construcoes`,
`imperio_tropas`, `acoes` (histórico com estado antes/depois), `imperio_tutorial` (recompensas recebidas), `sabotagens` (com o relatório e a semente), `batalhas` (com a semente do sorteio e os
estados do defensor), `espionagens` (com o relatório e a semente). Impérios de treino: `treino = true`, sem dono.
Ações mutantes rodam numa transação Postgres com `SELECT … FOR UPDATE` na linha do império; ataques
travam atacante e defensor em ordem de id. Turnos inteiros; recursos e população fracionários
(exibidos arredondados para baixo); tropas, províncias e construções inteiros.

## Comandos

```
# Deno (se não estiver instalado: baixar o zip de github.com/denoland/deno/releases)
cd pacotes/regras
deno task test        # testes do pacote de regras
deno task check       # checagem de tipos
deno fmt && deno lint

# Regerar os valores de referência a partir do simulador (raiz do repositório)
python3 -I -B ferramentas/gerar_referencia.py

# Testes das migrações: Postgres local (no container: service postgresql start; senha local "postgres").
# Cria o banco strategos_teste do zero, aplica testes/stub_supabase.sql (papéis e auth.uid()) e as migrações.
cd supabase/testes && deno task test     # DATABASE_URL muda a conexão
# Servidor (supabase/functions não tem deno.json): deno fmt --line-width 120 && deno lint
# Regerar o modo demonstração do app (app/assets/demo/) com o servidor real e o Postgres local:
cd supabase/testes && deno run -A --config deno.json ../../ferramentas/gerar_demo.ts
npx supabase migration new <nome>        # nova migração
# Jogadores automáticos jogando um round inteiro no servidor real (Postgres local), com relatório em markdown:
cd supabase/testes && deno run -A --config deno.json ../../ferramentas/simular_jogadores.ts --dias 14 --saida rel.md
#   --jogadores 100 (quantos impérios) e --modo antigo (regras de antes da decisão 39)

# App Flutter (no container: /opt/flutter/bin). Material vem do pacote material_ui (Flutter 3.50+).
cd app && flutter analyze && flutter test
flutter run -d chrome   # sem --dart-define = modo demonstração (assets/demo/, respostas reais do servidor)
# com servidor: --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=<chave publishable/anon>

# Criar round (admin), a partir da raiz, com a conexão direta do projeto:
DATABASE_URL=... deno run --allow-net --allow-env --allow-read=game_config.json \
  ferramentas/criar_round.ts --nome "Alfa 1" --alfa --ativar --treino
# Round de teste acelerado (muda só a cópia do config deste round; versão "0.3-teste"):
#   ... criar_round.ts --nome "Teste 1" --ativar --treino --turnos-por-hora 30 --dias 3 --protecao-horas 2
# Depois de mudar pacotes/regras: atualizar a cópia do deploy (o teste copia_regras confere):
deno run --allow-read --allow-write ferramentas/copiar_regras.ts
# Impérios de treino (alvos para jogar sozinho) num round que já existe:
DATABASE_URL=... deno run --allow-net --allow-env ferramentas/criar_treino.ts --round 1
```

Servidor: toda escrita passa por `acaoEmLote`/`entrarNoRound` (servico.ts) numa transação; a linha do
império é travada com FOR UPDATE antes de ler. O app manda só a intenção ({acao, tipo, n}); qualquer
outro campo é ignorado (mas o pedido fica no histórico como chegou). Ler o estado não grava nada: os
turnos pelo relógio só são gravados quando uma ação é confirmada.
Config de round antigo: cada round guarda o game_config com que foi criado; ao ler, o servidor completa o que falta
nele com o atual (`completarConfig`, cópia em `_shared/regras/config_atual.ts`, gerada pelo copiar_regras), sem mudar os
números gravados. Bloco novo no config não pode quebrar um round em andamento.

Combate (servico_combate.ts): o app manda {acao: "atacar", alvo, tipo, tropas, formacao}, {acao: "espionar",
alvo}, {acao: "sabotar", alvo}, {acao: "tregua"} ou {acao: "formacao_defesa", formacao} pelas mesmas rotas /previa e /acao. O ataque
trava atacante e defensor em ordem de id; a semente é sorteada no servidor. A prévia nunca mostra nada novo
do alvo (a força estimada do próprio ataque usa só o relatório que o atacante já tem). /alvos mostra só o público (nome, civilização, províncias, prestígio) mais a espionagem válida.

Banco: o app só LÊ (RLS, só os próprios dados); escrita só pelas Edge Functions com conexão direta.
`acoes`, `batalhas` e `config_regras` são só de inclusão (gatilho recusa UPDATE/DELETE).

## Divergências entre simulador e config (decididas pelo dono do projeto)

1. População cresce `+2` fixo por turno além dos 2%: `populacao.crescimento_fixo_por_turno`.
2. Fome tira 0,2 de moral por turno: `populacao.fome.moral_por_turno`.
3. Riqueza bruta segue os pesos do config (a pedra das minas conta); o simulador a deixava de fora.
   O teste confere `regras = simulador + pedra das minas`.
4. Bônus de ouro de Cartago vale só para mercados: `civilizacoes.cartago.bonus.ouro_mercados`.
5. Taxa de imposto fixa em `taxa_padrao` (`taxa_ajustavel: false`) até o efeito de subir a taxa ser definido.
6. Testes de economia usam o estado inicial do simulador (config + recompensas do tutorial, 2 minas).

Fase 2 (militar), decididas pelo dono do projeto:

7. *(Substituída pela 39 nos rounds novos.)* Quartel: desconto no ouro das tropas com retorno decrescente, `maximo × n / (n + metade_em)` (12% e 14:
   1 quartel 0,8%, 10 → 5%, 50 → 9,4%); trocou o "10% com 1 ou mais" do início.
8. Exercício militar: no máximo `exercicio_militar.por_dia` (1) por dia do round; recusa sem ouro.
9. Muralha custa `50 × nível novo` de pedra (como no simulador).
10. Desgaste (prestígio, muralha, moral sem ação militar) nas viradas de dia do round (a cada 24 h
    desde o início), aplicado pelo relógio quando o império é lido; só é gravado junto com uma ação.
11. *(Substituída pela 39/40 nos rounds novos: treinar não gasta turnos.)* Espiões gastam turnos e seguem o limite por lote como as outras tropas (no simulador eram
    comprados sem turnos). Demolir não existe por enquanto (o config não tem regra de reembolso).

Fase 3 (combate), decididas pelo dono do projeto:

12. O atacante escolhe quantas tropas de cada tipo manda; o defensor luta com tudo o que tem no território
    (no simulador o exército inteiro atacava).
13. Invasão: das construções nas províncias tomadas, `construcoes_destruidas` (metade) é destruída e o
    resto passa ao atacante (no simulador o atacante recebia províncias vazias).
14. Tropa de cerco luta com o ataque normal; o efeito contra a muralha e o ataque do tipo cerco ficam
    para depois (não existem no simulador). Por enquanto, só invasão e saque.
15. Imortais (Pérsia) é formação de ataque, como no config (no simulador era bônus fixo da Pérsia).
16. Provisório, a confirmar: o R do prêmio de vitória fica limitado em `prestigio.vitoria_r_maximo` (2);
    sem isso, atacar quem não tem soldados daria prestígio sem fim (o simulador não limita).
17. Detalhes do combate fora do simulador (escolhas do código, conferir no alfa): contra quem não tem
    soldados a vantagem por tipo é neutra (no simulador a força do atacante virava zero); perdas
    arredondadas por tipo; se a invasão deixar mais construções que províncias, saem mais das mais
    numerosas; o ataque é recusado sem ouro para a formação ou sem comida para a marcha. Valem como
    no config, e não no simulador: cavalaria atacando em planície (×1,2), muralha de escudos no ataque
    (×0,85), fogo grego (destrói 15% do cerco antes da batalha) e ganhos ×0,25 contra quem tem bônus tardio.

18. Mongóis: `efeito_muralha` (0,7) passou de penalidade para bônus no config. No simulador e no combate ele
    sempre foi vantagem (as muralhas inimigas valem 70% contra eles); só a etiqueta estava errada.

Passada de regras (dezembro), decididas pelo dono do projeto (nada disso existe no simulador; os testes que comparam
com o simulador usam `configSimulador()`, com as regras da muralha desligadas):

19. Muralha: níveis acima de 15 valem metade (`bonus_reduzido`); manutenção de pedra por turno = nível × províncias ×
    0,02 (sem pedra, cai 1 nível por turno); o defensor derrotado perde 1 nível; o cerco derruba níveis antes da batalha
    (ataque × `ataque_contra_muralha_mult` × fator cerco da civilização, 40 pontos por nível). O relatório da batalha traz
    `muralha {antes, derrubadaCerco, perdidaDerrota, depois}`.
20. *(Substituída pela 39 nos rounds novos: sem ouro, as tropas desertam 0,5% por turno.)* Ouro nunca fica negativo: o turno que o deixaria negativo zera o ouro e cada tipo de tropa perde 5% (para cima).
    A prévia das ações traz `ouroPorTurnoDepois` para avisar antes.
21. *(Em parte substituída pela 39: nos rounds novos o efeito vale por turno automático, não por turno gasto.)* Imposto ajustável de 5% a 40%, de 5 em 5 ({acao: "imposto", n: 25}, sem turnos): com d = taxa − 15%, cada turno
    gasto tira d × 1 de moral e multiplica o crescimento da população por (1 − 2d). Coluna `imperios.taxa` (null = padrão).
22. *(Substituída pela 39 nos rounds novos: custos por obra e +1% por construção.)* Construções encarecem com as que o império já tem: ouro × (1 + 1% × n) e pedra × (1 + 30% × n)
    (`construcoes.custo.crescimento`), para o crescimento ficar mais difícil com o tempo. Números provisórios: nos
    jogadores automáticos a pedra ainda sobra (30 mil no dia 14) porque as minas rendem mais do que se gasta.

23. O saque leva a mesma fração de ouro, comida, pedra e ferro (`combate.ganhos.saque.recursos`); no simulador, só ouro e
    comida.

24. Clima do dia (`clima_do_dia.climas`): um por dia do round, o mesmo para todos, sorteado com o id do round e o dia
    (`climaDoDia`, nomes em ordem alfabética porque o jsonb do banco não guarda a ordem). Planície: cavalaria ataca ×1,2;
    floresta: defesa ×1,1; colina: minas ×1,5; montanha: ataques +1 turno. Entra no `Contexto.clima`; /estado traz só o de
    hoje (o de amanhã é surpresa, decisão do dono). App: faixa no topo do Império.

25. Terreno próprio desligado (`terreno_proprio: false`, decisão do dono): o terreno sorteado de cada império não tem
    efeito (defesa por terreno, minas em colina/montanha, cavalaria e carros contra planície); só vale o terreno do dia
    (24). Regras: `terrenoEfetivo`. Os testes que comparam com o simulador usam `configComTerreno()`/`configSimulador()`.
    App: o quadro Terreno mostra o terreno do dia.

26. Império de treino não encerra a proteção: atacá-lo (o passo 9 do tutorial) não tira a proteção de início de quem
    ataca (`SituacaoAtaque.defensorTreino`). Espionar ou sabotar um jogador encerra a proteção de início e a trégua de quem
    age (`espionagem.encerra_protecao_e_tregua`, regras `encerraAoEspionar`); contra treino, nunca. A prévia e a resposta
    trazem `encerraProtecao` e `encerraTregua`.

27. Retorno das tropas (`combate.retorno`, não existe no simulador): depois do ataque, os sobreviventes do que foi
    enviado e o saque voltam em marcha; o exército anda no passo do tipo mais lento (cavalaria 10 min; infantaria,
    lanceiros e arqueiros 20 min; cerco 40 min). Marcha forçada corta 25%; contra império de treino, metade do tempo.
    As províncias da invasão ficam na hora. Em marcha, as tropas não defendem nem atacam, mas pagam manutenção e contam
    no limite do exército e na força do ranking (`EstadoImperio.tropasFora`). Regras: `minutosDeRetorno`,
    `separarMarcha`; o espião vê a fração em marcha (`emMarcha`). Servidor: tabela `marchas`; a chegada é somada pelo
    relógio na leitura (`aplicarMarchas`) e gravada com a próxima ação (`salvarEstado` marca `entregue`). A prévia traz
    `minutosRetorno`, a resposta `voltaEm`, /estado `marchas`, /ausencia `exercitosVoltaram`. App: seção "Em marcha"
    no Exército. Ideia do dono para depois: prêmios de round como aceleradores de marcha.

28. *(O limite por lote não vale nos rounds novos: o limite é o do exército, decisão 39.)* Treino em conjunto (decisão do dono): {acao: "treinar", tropas: {lanceiros: 50, cavalaria: 100}} treina vários tipos de
    uma vez; os turnos contam o total de unidades em lotes de `treinoPorLote` (como se fosse um tipo só). O pedido antigo
    {tipo, n} continua valendo. Regras: `treinarVarios` (acoes.ts). App: a aba Exército lista as tropas e um botão
    "Treinar tropas" abre a folha com uma linha por tipo (treino_folha.dart); no tutorial, a folha já vem com 1 da tropa
    sugerida (`tipoDoTutorial`).
29. Ataques salvos (decisão do dono): `combate.predefinicoes_ataque` (3) posições com nome, tropas por tipo e formação
    ({acao: "predefinicao_ataque", posicao, nome, tropas, formacao} ou {…, apagar: true}, sem turnos; regras
    `validarPredefinicaoAtaque`). Coluna `imperios.predefinicoes_ataque`; /estado traz `predefinicoesAtaque` (null nas
    vazias). App: chips na montagem do ataque (um toque preenche, limitado ao que está em casa) e "Salvar este ataque";
    lista na aba Exército. A defesa continua uma só: todas as tropas em casa defendem com a formação de defesa salva; a
    folha avisa antes de salvar ("todos os ataques que você sofrer usam só …").
30. Estratagemas só com prestígio (decisão do dono): as folhas mostram o prestígio que custa e o estratagema que ganha.
31. Formações e predefinições (decisão do dono, revista): cada formação pede uma parte mínima de cada tropa
    (`requisitos` no config, ex.: testudo 60% de infantaria, cunha 30% de cavalaria) e só vale se as tropas que lutam a
    atendem. O jogador monta `combate.predefinicoes` = {ataque: 2, defesa: 2} composições ({acao: "predefinicao",
    papel, posicao, nome, tropas, formacao} ou {acao, papel, posicao, apagar: true}). A formação da civilização vem
    pronta, com todas as tropas em casa, e não ocupa posição (regras `formacaoDaCivilizacao`; as `so_defesa` não
    atacam). A defesa em uso ({acao: "formacao_defesa", posicao: null | "civilizacao" | n}): todas as tropas sem
    formação (null), todas com a formação da civilização (`defesa_ativa` = -1) ou uma defesa montada, e então só as
    tropas dela lutam e morrem (até o que há em casa; muda a decisão 12 para o defensor). Regras:
    `requisitosAtendidos`, `tropasQueDefendem`, `validarPredefinicao`, `SituacaoAtaque.tropasDefesa`. Banco:
    `imperios.predefinicoes` = {"ataque": [...], "defesa": [...]} e `defesa_ativa`. App (predefinicoes.dart): seções
    Defesa (um toque troca; "+ Criar defesa" nos espaços livres; "Editar") e Ataque no Exército; na aba Atacar o quadro
    "Sua defesa" abre a mesma escolha; na montagem do ataque, chips com os ataques montados e o da civilização.
32. *(Em parte substituída pela 39, como a 21.)* Imposto mais severo (decisão do dono): moral 4× por ponto (40% → −1 por turno, 5% → +0,4) e, acima de 15%, a
    população foge d × 4% por turno (40% → −1%), mesmo no máximo (`efeito_taxa.fuga_populacao_por_ponto`). App: quadro
    Impostos ao lado do Terreno, fora da folha do ouro.
33. Números inteiros (decisão do dono, `numeros_inteiros`): a produção por turno e os custos (construir, treinar,
    explorar, exercício, trégua, formação e marcha do ataque) e o saque são arredondados para baixo (40,23 → 40;
    49,5 → 49). Os testes que comparam com o simulador desligam (`configJson()` dos testes). O app nunca mostra frações
    de recursos (`variacao` arredonda para baixo).

34. Formações só da civilização (decisão do dono, `combate.formacoes_gerais: false`): saem as formações gerais (muralha
    de escudos, cunha, flanco, emboscada); a montagem é só de tropas (a formação do pedido é ignorada e gravada null) e a
    formação da civilização vale sozinha quando as tropas que lutam têm a parte pedida (regras `formacaoAutomatica`; no
    ataque o servidor a escolhe, e sem ouro para o custo dela, como os mercenários de Cartago, ataca sem ela; na defesa
    `formacaoDefesa` é sempre a da civilização e o combate confere os requisitos). Para defender, só as formações com
    efeito na defesa (os carros do Egito só atacam). O cartão da civilização é a montagem dela (`tropasDaCivilizacao`):
    todas as tropas dos tipos pedidos e, dos outros, só o que cabe sem cair abaixo do mínimo. /estado traz
    `tropasCivilizacao {ataque, defesa}` e `formacoesGerais`. Os bônus das civilizações continuam. Os testes que
    comparam com o simulador ligam as gerais (`configJson()`; `configJogoComFormacoesGerais()`).
    O topo do app diz "Round acaba em N dias" / "Último dia do round" no lugar de "Dia X de Y".

35. Alianças (decisão do dono; o bloco `aliancas` do config já existia e ganhou o resto): até `max_membros` (8), cargos
    líder, conselheiro (até 3) e membro, com o que cada um pode em `aliancas.permissoes` (o conselheiro convida, responde
    pedidos e expulsa só membros; o líder faz tudo). Entrada por convite ou pedido (valem 72 h); quem sai ou é expulso
    espera `espera_apos_sair_horas` (24) para entrar em outra; o líder só sai depois de passar a liderança (vira
    conselheiro); o último a sair dissolve. Aliados não se atacam, não se espionam nem se sabotam
    (`ataque_entre_membros: false`, recusa `aliado`); as espionagens de um valem para todos (em /alvos, com `por`, e na
    força estimada do ataque); o bônus de combate por ter espionado continua só com os próprios espiões (escolha do
    código, a confirmar). Inimigas: o líder marca até 3; vencer um império de aliança inimiga dá
    `prestigio_extra_contra_inimigo` (25%) a mais (regras `SituacaoAtaque.contraInimigo`; o relatório traz
    `contraInimigo`) e a notícia sai como "Guerra!". Mural de recados (280 letras). Envio de recursos fica para depois.
    Servidor: servico_aliancas.ts, {acao: "alianca", op: criar | convidar | pedir | responder | cancelar | sair | expulsar
    | cargo | lideranca | descricao | inimigo | mural | dissolver} por /previa e /acao (sem turnos, vale no tutorial),
    tudo em `alianca_eventos` (só inclusão); /alianca traz o painel (com `permissoes` do cargo) ou, sem aliança, os
    convites, pedidos, a espera e as alianças do round; /estado traz `alianca`; sigla nos alvos e nas notícias
    (`alianca_criada`, `alianca_entrada`, `alianca_inimiga`, batalha com `entreInimigos`). App: aba Aliança
    (alianca_tela.dart) com membros (um toque abre as ações do cargo), pedidos, convites, mural, inimigas, "Painel do
    líder" e Sair; sem aliança, convites recebidos, Fundar e a lista com "Pedir para entrar"; a sigla vai antes do nome
    no topo, nos alvos e na página do oponente.

36. Novos rankings (decisão do dono; sem ranking de espionagem): Alianças (soma do Domínio dos membros, empate pela
    média do Estratego, como o `aliancas.ranking` do config), Arrasados (vitórias que deixam o defensor com até
    `ranking.arrasado.soldados_max` soldados em casa e até `recursos_max` de ouro+comida+pedra+ferro; regras
    `deixouArrasado`), Defesas (ataques resistidos), Saque (os quatro recursos levados, somados) e Conquista
    (províncias tomadas). Os de batalha deixam de fora os impérios de treino e as batalhas contra eles
    (`ranking.batalhas_contra_treino_contam: false`, escolha do código para não contar o alvo fácil). /ranking traz
    `arrasados`, `defesas`, `saque`, `conquista` (mesmo formato) e `aliancas {lista, voce}`; cada linha traz `sigla`.
    App: chips das sete listas na aba Ranking.

37. Fim do round (decisão do dono, números em `fim_do_round` no config): sem tarefa agendada e sem nada gravado; o
    resultado é calculado com o estado no fim do round (depois dele nenhuma ação é aceita, então não muda). Os três
    primeiros de cada um dos sete rankings ganham medalha (ouro, prata, bronze), só com valor acima de zero, e o título
    do ranking (Domínio "Senhor do Mundo Antigo", Estratego "Grande Estratego", Alianças "Aliança Soberana", Arrasados
    "Flagelo dos Reinos", Defesas "Muralha Inquebrável", Saque "Rei dos Saqueadores", Conquista "Conquistador"; títulos
    aprovados pelo dono). Os impérios de treino ficam de fora do resultado (escolha do código). Regras:
    `medalhasDoRound` (fim_do_round.ts). Servidor: /encerramento (servico_encerramento.ts, com `calcularRanking` de
    servico_ranking.ts em `agora` = fim e `soJogadores`) traz o último round terminado do jogador: rankings (top
    `mostrados_por_ranking`), `medalhas`, `minhas` e `proximo` (o round ativo seguinte, com `temImperio`); `null` sem
    round terminado. `criar_round --ativar` encerra o round ativo de antes (estado `encerrado`; o fim vira agora se
    ainda corria). App (encerramento_tela.dart): abre sozinho uma vez por abertura depois do fim, faixa carmim "O round
    acabou" no topo e "Último resultado" no menu; sem império no round novo, o resultado do anterior vem antes da
    entrada, com "Entrar no <round>".

38. Ajustes do teste no celular (decisões do dono): espionar e sabotar só alvos no alcance do ataque
    (`espionagem.so_no_alcance`, regras `foraDoAlcanceDosEspioes`, recusa `fora_do_alcance`; /alvos traz
    `espionagemSoNoAlcance` e o app apaga os botões, `Alvo.espionavel`); sigla da aliança com 3 letras; as notícias começam
    na fundação do próprio império; as espionagens que falharam e as sabotagens feitas aparecem também na página do alvo,
    só para quem tentou; "inimigos" no lugar de "inimigas" no app; o quadro das ações com turnos mostra o custo (turnos e
    recursos), o que os turnos rendem e o saldo (`quadroDaAcao`); a aba Atacar traz "Seus ataques" (`AtaquesOpcoes`, a
    mesma grade do Exército); etiquetas curtas e de largura fixa nos alvos (`Alvo.etiqueta`); convites da aliança numa
    seção só, Recebidos e Enviados.

Melhorias do teste (PDF "Strategos: melhorias para o Code implementar", 27/12/2026, aprovado pelo dono). Valem só nos rounds
criados depois: os blocos `economia_relogio`, `energia`, `combate_novo` e `engano` do config (`BLOCOS_SO_EM_ROUND_NOVO`)
ligam o modo novo; `completarConfig` não os acrescenta a um round antigo, que continua com as regras de antes. Os testes que
comparam com o simulador e os antigos usam o config sem eles (`jsonModoAntigo()` em banco.ts).

39. Economia pelo relógio (Pacote A): a produção anda sozinha, um turno a cada 20 min (`economia_relogio.turnos_por_hora`),
    aplicado na leitura (`economiaAte`, regras `avancarEconomia`) e gravado com a próxima ação (`imperios.economia_em`,
    `economia_fracoes`). Governar sai. Cada obra tem custo próprio (+1% por construção que o império já tem), manutenção e
    precisa de 15 trabalhadores; casas abrigam 80; o exército vai até 10% da população (+20 por quartel). Armazém com teto
    por recurso (só para a produção). Sem comida: população, tropas, moral e obras caem; sem ouro, as tropas desertam.
    Explorar custa `base + a × províncias^b` de ouro e 2 de comida por província. Entrada no round só até a metade dele. /estado traz `economia`
    (saldo por turno, teto, a conta de cada recurso, trabalho, obras, avisos "acaba"/"cheio" com o prazo) e `energia`.
    Leituras de interpretação, a confirmar: o solo só no ouro das províncias livres; imposto e fuga por turno automático;
    espiões não contam como trabalhadores; desertores não saem da população; o teto do armazém só limita a produção.
40. *(Em parte substituída pela 45: construir, explorar, demolir, treinar, muralha e exercício também gastam.)* Energia (Pacote A): no lugar dos turnos guardados, até 100, 15 por hora, começa cheia (`estado.turnos` é a energia).
    Atacar 25 (+8 por turno de ataque da civilização acima de 3; montanha +8), sabotar 25, espionar 5, parecer fraco 20.
    Construir, treinar, explorar e demolir não gastam energia. A recompensa de turnos do tutorial vira energia (15).
41. Demolir e dispensar ({acao: "demolir" | "dispensar", tipo, n}, com prévia e histórico): demolir devolve 50% do custo;
    dispensar tira tropas na hora, sem custo. Combate novo: invasão leva até 8% das províncias (4% por ponto de R), um ataque
    sofrido por dia (recusa `alvo_atacado_demais`), moral +2 na vitória e recupera 4 por dia até 60; o defensor que vence
    faz prisioneiros (5% das tropas enviadas, até metade dos sobreviventes) e fica com 5% do ouro do atacante.
42. Parecer fraco ({acao: "parecer_fraco"}, 20 de energia, 24 h): os espiões inimigos veem metade da força, com erro maior;
    espiões com chance acima de 80% percebem. Se o atacante atacar com um relatório enganado, os dois sabem depois
    (`enganoFuncionou` no relatório e nas notícias dos dois; interpretação do código).
43. Alvos e rankings (Pacote B): /alvos mostra os 7 acima e os 7 abaixo no Domínio dentro do alcance (mais os de treino no
    alcance) e, com {busca}, até 20 impérios do round pelo nome (fora do alcance, sem ataque); a força só como `forca`
    "mais_fraco" | "parecido" | "mais_forte" (0,8 a 1,25 do seu exército é parecido; bloco `alvos`). Vale também nos rounds
    antigos. Ranking novo Inimigos Abatidos (`abatidos`: soldados inimigos mortos atacando ou defendendo, sem espiões e sem
    batalhas contra treino; título provisório "Terror dos Exércitos", a aprovar). Os impérios de treino saem de todos os
    rankings durante o round.
44. Telas (Pacote B): Império com saldo por turno, teto e avisos com prazo; o toque num recurso abre a conta (quem produz,
    quem gasta); trabalhadores, soldados e vagas sem gente; barra de energia com a hora em que enche; prévias com o saldo
    antes e depois (e quando o recurso acaba). Relatório de batalha com três linhas primeiro (o que aconteceu, por quê, o
    que fazer; `resumoBatalha`). Números maiores: recursos, população, tropas, custos e mortes aparecem ×100 só no app
    (`qtd`, `fatorExibicao`); tropas escolhidas de 100 em 100 e o pedido vai dividido (`unidadesDoCampo`). Tutorial em
    rolagem (`tutorial_rolagem.dart`): dez trechos com números do império e uma ação cada; descer até o fim e receber dá as
    recompensas que faltam (o mesmo que pular); fica no menu como "Tutorial e manual". O passo governar_em_lote_5 saiu; as
    boas-vindas usam a duração real do round.
    Conflito a confirmar com o dono: a recompensa de 50 infantarias do passo de treinar enche o limite do exército de um
    império novo (10% de 500); por isso dispensar vale nos passos da composição e do ataque (`acaoPermitidaNoTutorial`).

45. Etapa 1 do reteste (decisões do dono, 30/12/2026):
    - Criação do império só com o nome do império (na primeira entrada ele vale também como nome do jogador); "Fundar"
      vira "Criar" em todo o app (império e aliança).
    - Tutorial fora do app: sem guia, boas-vindas, passo concluído nem manual no menu (os arquivos do Velho General, do
      guia e do tutorial em rolagem ficam para uso futuro). `tutorial_obrigatorio: false` e `tutorial_na_entrada: true`
      (bloco só de round novo): as recompensas de todos os passos entram junto com a criação do império, como um "pular"
      com histórico (`entregarPresentesDaEntrada`). Num round antigo com o tutorial pendente, fica só o cartão no Império.
    - A energia se chama Turnos no jogo (mensagens do servidor também: "faltam turnos"); a produção aparece por hora
      ("+120/h", `porHora`), e Riqueza vira "Produção total" (como um PIB).
    - Turnos nas ações da economia (`energia.acoes`): construir 1 por obra, explorar 1 por província, demolir 1 por obra,
      muralha 1 por nível, exercício 1, treinar 1 a cada `energia.treino_por_turno` (10) unidades (1.000 na tela);
      dispensar não gasta. Esses turnos só diminuem o contador (não produzem). Ponto de partida do dono ("1 por 1"),
      a ajustar no teste. Num round sem o bloco `energia` nada muda; num round já criado com ele, as ações novas
      da lista entram pelo `completarConfig` (só chaves que faltam).
    - Demolir devolve 70% (`demolir_devolve`, para testes).
    - Ações militares mais baratas: atacar 10, sabotar 10, espionar 5, contraespionagem 10 (talvez 15 depois); o extra
      por turno de ataque da civilização e da montanha (`por_turno_antigo`) caiu de 8 para 4 (Mongóis atacam com 6; dia de montanha, 14).
    - "Parecer fraco" aparece como "Contraespionagem" no app (a ação do servidor continua `parecer_fraco`).
    - Armazém: o aviso só aparece quando já encheu ("o armazém de pedra está cheio; a pedra parou de entrar"; o servidor
      manda `cheio` com `msAte` 0).
    - Império: topo em duas linhas fixas; população e trabalho num quadro só, com aviso quando faltam trabalhadores.
    - Folha das ações: o custo (turnos e recursos) e a produção por hora depois, com no máximo um aviso, só o fato.
    - Muralha: a folha mostra nível atual → próximo, a defesa, a manutenção e o nível perdido na derrota; o máximo
      (20) fica até virar problema.

46. Etapa 2 do reteste (decisões do dono, 30/12/2026):
    - Nome do império até 16 letras (app e servidor; a nota não corta mais).
    - Escolha da civilização: a formação exclusiva em linhas (um efeito por linha, "Precisa de 60% de infantaria",
      "Só na defesa"/"Só no ataque"; `linhasFormacaoExclusiva`); etiqueta "Atacar custa N turnos" com o custo que o
      servidor calcula para a civilização (/round traz `custoAtaque` e, em cada formação, `ataque`/`defesa`); a China
      diz "Produção −10% nos 3 primeiros dias".
    - Composições: no lado em que a civilização não tem formação própria (as `so_defesa` não atacam; sem efeito na
      defesa, não defendem), o cartão travado some e o jogador ganha um espaço a mais (regras `espacosPredefinicao`;
      sem formações gerais).
    - Turnos: "15 por hora, até 100."; perde com uma ação por linha (só as que gastam). Demolir não gasta turnos
      (`energia.acoes.demolir: 0`). Explorar gasta 1 turno por província também na economia nova (faltava na Etapa 1).
    - Recursos: sem "toque para ver a conta" (setinha › nos quadros que abrem detalhe); o quadro mostra só a quantidade
      e o "+X/h"; na conta, "Armazém (máx.)". O máximo do armazém é o maior entre `armazem.minimo`, `armazem.turnos` da
      produção bruta e `armazem.exploracoes` × o ouro de uma exploração.
    - Imposto: a folha mostra "Ouro por hora" agora → depois, moral e fuga por hora.
    - Folha das ações: "Produção por hora" (agora → depois, só o que muda); explorar mostra "Ganha: N províncias
      livres"; demolir mostra "Devolve" no lugar de custo negativo; sem construções, Demolir avisa em vez de abrir a
      folha vazia (era o erro de valor nulo). O app não barra mais ações pelo tutorial (só o servidor, em round antigo).
    - "Produção total" vira "PIB" (provisório, decisão do dono; opções históricas: Erário, Censo).

47. Etapa 3 do reteste (decisões do dono, 31/12/2026):
    - Tutorial desligado no servidor em todos os rounds, também nos criados com `tutorial_obrigatorio: true`: a trava
      (`recusaDoTutorial`) só roda com `criarHandler({ travaDoTutorial: true })`, que só o teste do tutorial liga.
    - O "senão" das formações vira a exceção em linha própria (Macedônia: "Infantaria e lanceiros +30%" / "Mas −15% se
      mais de 30% do exército inimigo for cavalaria"; Mongóis: "Cavalaria +40%" / "Mas −10% se o defensor espionou você
      nas últimas 24 h").
    - O cartão do tutorial também sai do Império (`mostrarCartaoTutorial = false`), mesmo nos rounds antigos.
    - Turnos no topo: "+1 em 3:07" (quando entra o próximo turno, `relogio`), numa linha só, no lugar de "cheio em".
    - `criar_round` mostra os números principais do round criado (custo do ataque, demolir, tutorial obrigatório e
      presentes na entrada; `resumoDoRound`), para conferir na hora que o round saiu com o config certo.

48. Etapa 4 do reteste (decisões do dono, 31/12/2026):
    - Textos: pedra "Material das construções"; ferro "Usado para treinar tropas e construir quartéis"; população
      "Cresce sozinha a cada 20 min" (o tempo vem do servidor). Colina com outro ícone (a montanha fica como está).
    - Demolir tira o prestígio que a construção deu (construir e demolir não compra prestígio).
    - PIB = saldo líquido de um turno em valor de ouro na economia nova (regras `pib`, sem clima, sabotagem nem a
      penalidade da China); no modo antigo continua a riqueza bruta. O Domínio usa o PIB, com pesos novos medidos nos
      jogadores automáticos (dia 14: províncias ~70% → ~30%): províncias 5, PIB 2, exército 0,5, prestígio 1. Os testes
      que comparam com o simulador leem os pesos de `simulador/regras_v03.json`.
    - Domínio e Estratego no Império abrem o Ranking já na lista do quadro. ELO inicial 1000.
    - Treino: 1 turno a cada 5 unidades (500 na tela, `energia.treino_por_turno`); campos de tropas só de 100 em 100
      (98 ou 101 avisam e não pedem nada; `foraDoPasso`), no treino, no ataque e nas composições.
    - Composições: um cartão "Defender com todas" / "Atacar com todas" com a formação da civilização na linha de baixo
      (sem cartão próprio dela); um espaço montado a mais nos dois lados (`espacosPredefinicao`). Quando as tropas não
      atendem, o cartão e a montagem dizem quanto incluir ("inclua mais 1.500 de cavalaria"; `Formacao.falta`, contando
      que as novas entram no total; vale também para as condições de grupo, como a Muralha hoplita).
    - Estratagemas: no máximo 2 nas últimas 24 h, de qualquer tipo (`estratagemas.usos_por_24h`; recusa
      `limite_estratagemas`; /estado traz `usadosEm24h` e `liberaEm`). Contraespionagem continua como está.
    - Aba Atacar: "Seus ataques" antes de "Sua defesa". Alvos: 15 acima e 15 abaixo, com Domínio e Estratego (`dominio`,
      `elo` em /alvos) e chips Mais perto / Domínio / Estratego; no Ranking, quem está no alcance (`noAlcance`) tem
      "Atacar", que abre a página do império.
    - Império permanente com rounds como eventos: ideia aprovada para depois do reteste (documento com as opções).

49. Etapa 5 do reteste (decisões do dono, 31/12/2026):
    - Campos de tropas: ao terminar de digitar (ok do teclado ou toque fora), o número vai para a centena mais próxima
      (98 → 100, 150 → 200), sem passar do que há em casa no ataque e nas composições, com o aviso "98 virou 100. As
      tropas vão de 100 em 100." (`arredondado`, `CampoArredondado`). Enquanto digita, só uma nota.
    - Composições só com as tropas em casa: o app não passa do que há e o servidor recusa (`acimaDoQueTem`, na hora de
      salvar; depois, se morrerem tropas, luta o que houver em casa).
    - Grade das composições: "Ataque total" / "Defesa total" com "Bônus <formação> ativo" ou "Faltam N de <tropa> para
      ativar"; os espaços montados com o nome e a mesma linha (contando só o que há em casa); os vazios só "Espaço livre".
    - Estratagemas: "Usados em 24 h".
    - Sem a comparação de força (mais fraco, parecido, mais forte) na lista de alvos e no ranking: é trabalho do espião
      (o servidor ainda manda `forca` em /alvos; o app não mostra).

50. Etapa 6 do reteste (decisões do dono, 01/01/2027):
    - Construções: sexto quadro "Províncias livres" na grade.
    - Espiões fora do limite do exército, com limite próprio: `economia_relogio.espioes.fracao_populacao` (3% da
      população; regras `limiteEspioes`, recusa `limite_espioes`; /estado traz `militar.limiteEspioes`, null no modo antigo).
    - Estratagema: "Usar" aceso (carmim) quando dá; depois "Usado" apagado, com "Ativo até".
    - Faixa fixa no topo de todas as abas: "Trégua até HH:MM" ou "Proteção de novato até…".
    - Em trégua dá para atacar (invasão e saque): `tregua.atacar_encerra`; a trégua acaba na hora (prévia e resposta com
      `encerraTregua`) e o app pergunta antes ("Atacar encerra a sua trégua agora").
    - Os impérios de treino simulam jogadores: espionar, sabotar e atacar um deles também encerra a proteção e a trégua
      (`espionagem.vale_contra_treino`; trocou a decisão 26 nos rounds com a chave). Os testes antigos desligam as duas.
    - Folha do ataque: o custo vem sozinho (sem "Ver custo") e o botão "Atacar com N" fica sempre à vista.
    - Histórico: todas as espionagens de quem espionou (notícia `espionagem_feita`, além da `espionagem_falhou`);
      a página do alvo recarrega o histórico depois de espionar, sabotar ou atacar; o aviso da última falha some depois
      de um sucesso. A folha do resultado rola (a do espião estourava em telas baixas).
    - Alianças: os aliados veem só o resumo das minhas espionagens (a força da defesa, `resumo: true`, sem tropas, formação
      e marcha); a força estimada do ataque usa só os próprios espiões. Domínio mínimo para pedir entrada
      ({acao: "alianca", op: "minimo", dominio}, permissão da descrição; recusa `dominio_baixo`; coluna
      `aliancas.dominio_minimo`; a lista mostra o mínimo e o painel sem aliança traz `meuDominio`). Convidar lista todos os
      impérios do round sem aliança (`semAlianca` no painel de quem convida), com busca pelo nome.
    - Treino com custo crescente em turnos: cada lote de `treino_por_turno` paga 1 + (soldados que o exército já tem naquele
      ponto, em casa e em marcha) ÷ `energia.treino_crescimento` (100, 10.000 na tela); a soma é
      k × (1 + (a + (n − L)/2) ÷ S), arredondada para cima (regras `turnosTreino`). O custo depende só de onde o exército
      começa e termina: dispensar para treinar de novo e dividir em pedidos nunca barateiam. /estado traz
      `energia.treinoCrescimento`.
    - Invasão pela faixa (`combate_novo.invasao_faixa`, regras `invadirPelaFaixa`): a vitória atinge 5% das províncias por
      ponto de R (até 15%); nela, 10% (+10% × a fração de províncias vazias do defensor) são destruídas (a construção some
      e a província fica vazia com o defensor; a vazia é arrasada e o defensor a perde), 20% + 10% por ponto de R acima de 1
      (até 40%) vão ao atacante com a construção, e o resto fica com o defensor. Construídas e vazias entram na proporção
      do defensor. O relatório traz `provinciasArrasadas` e `provinciasPreservadas`. Os ganhos pela metade contra quem foi
      atacado nas últimas 6 h continuam.
    - Ataques sofridos por dia: 5 (`combate_novo.limite_ataques_sofridos_por_dia`, era 1; a rever no balanceamento).

51. Etapa 7 do reteste (checklist na planilha do dono, 02/01/2027):
    - O aviso "Proteção de novato" sai do Império (a faixa do topo já mostra).
    - Terreno: "Um terreno por dia, igual para todos os impérios. Troca em N h." e o quadro diz "Troca em N h"
      (`textoTrocaTerreno`).
    - Aviso de recurso acabando só quando faltam menos de 4 horas (`_avisoAcaba`, a reavaliar no teste).
    - Folha dos Turnos: "Treinar: 1 a cada 500 soldados. Fica mais caro conforme o exército cresce".
    - Recusa por falta de turnos ou de recursos diz o custo do pedido inteiro ("Faltam turnos. Custa 12, você tem 8.";
      "Falta ouro. Custa 3.000, você tem 1.000."): a prévia e a ação mandam `custoPedido {turnos, recursos}` (regras
      `custoDoPedido`, o mesmo pedido com turnos e recursos à vontade).
    - Demolir: o texto de ajuda não repete o quanto devolve (o quadro "Devolve" mostra); sem construções, o botão fica
      apagado com "Nada para demolir".
    - Composições: a falta diz a parte que a formação pede ("Faltam 1.500 de cavalaria (30%) para ativar").
    - Ranking: os chips numa linha só que rola para o lado.
    - Presentes da entrada: ficam para o tutorial, refeito no fim do projeto. Contraespionagem fica na aba Atacar.

Também explicitados no config: `moral.minimo/maximo` e a penalidade da China como
`producao_inicial: { fator, horas }`.

## Como trabalhar neste repositório

- Idioma: código, nomes de domínio, comentários e mensagens em português (como o `game_config.json`).
- Avançar uma parte por vez e rodar os testes a cada passo.
- Mudou uma fórmula? O teste correspondente compara com o simulador; divergências do simulador precisam ser decididas pelo dono do projeto, não "corrigidas" em silêncio.
- Commits pequenos, mensagens em português.

## Estado atual

- Feito: pacote de regras com config validado, turnos pelo relógio, economia e ações em lote
  (governar, construir, explorar) com prévia, conferidos com o simulador.
- Feito: migração do modelo de dados com RLS, testada num Postgres 16 local.
- Feito: Edge Function `jogo` (estado, prévia, ação em lote, entrar no round) e ferramenta criar_round,
  testadas contra Postgres local com autenticação falsa. Ainda não publicadas num projeto Supabase.
- Feito: app Flutter no visual do protótipo (login, entrada no round, aba Império com ações em lote
  numa folha com prévia), testes de widget com API falsa. Web compilada e conferida; build Android não testado aqui (sem SDK Android).
- Feito (fase 2): treinar, reforçar muralha, exercício militar e desgaste diário nas regras (conferidos
  com o simulador), no servidor e no app (aba Exército; aviso de desgaste no Império).
- Feito (fase 3, regras e servidor): combate, formações, espionagem e trégua nas regras (conferidos com o
  simulador) e no servidor (rotas, travas, histórico, impérios de treino), testados no Postgres local.
  Sabotagem e estratagemas ficam para depois.
- Feito (fase 3, app): aba Atacar (alcance, alvos públicos, formação de defesa em destaque, trégua),
  página do oponente (relatório do espião, espionar), montagem do ataque (tipo, tropas por tipo,
  formação, prévia do servidor; cerco aparece "em breve"), relatório de batalha e lista de relatórios.
  Formação de defesa também na aba Exército. Em vez da "chance estimada" do protótipo, a prévia do
  ataque traz `forcaAtaqueEstimada` (regras: `forcaAtaqueEstimada`), feita só com o que o atacante já
  sabe: as tropas enviadas, a formação e a composição do último relatório do espião dele (sem
  relatório, vantagem neutra; sem bônus de planície, porque o terreno do alvo não é público). O app
  compara com a defesa estimada pelo espião e mostra a faixa de ataque ÷ defesa. Modo demonstração com impérios de treino, um rival, espionagem e batalhas (sorteadas a
  cada vez que o gerar_demo roda; os testes não dependem dos números sorteados).
- Feito: Ranking. Regras: `dominio` e `forcaExercito` (ranking.ts, pesos em `ranking.dominio`), conferidos com o
  simulador (+ pedra das minas, divergência 3). Servidor: /ranking lista os impérios do round com Domínio (desgaste
  aplicado pelo relógio) e ELO, só os totais, top 50 e a linha do próprio império. App: aba Ranking (Domínio /
  Estratego, pódio em ouro, o próprio império em destaque e no fim da lista se ficar fora). Sem setas de variação
  (não há histórico de posições).
- Feito: Notícias e histórico público. Servidor: /noticias (com {imperio}: só o histórico público dele). Público:
  batalhas (atacante, defensor, tipo, quem venceu, províncias tomadas), entradas no round (não as de treino) e
  tréguas. Só para o próprio império: o prestígio dele em cada batalha e as espionagens fracassadas contra ele.
  Recursos saqueados, perdas e forças ficam só nos relatórios de quem lutou. App: seção Notícias no fim da aba
  Império (as 4 mais recentes, "Ver todas"), linha Domínio (posição) e Estratego no Império, como no protótipo,
  e "Histórico público" na página do oponente. Textos montados no app (noticias_tela.dart).
- Feito: Tutorial em passos. Regras (tutorial.ts): o requisito de cada passo sai do nome no config
  (`construir_X_e_Y`, `governar_em_lote_N`, `explorar`, `treinar_tropas`, `salvar_formacao`,
  `espionar_imperio_treino`, `montar_composicao`, `atacar_imperio_treino`; nome desconhecido é erro de config);
  a recompensa soma ao estado (turnos até o máximo; construção só em província livre). Servidor: {acao:
  "tutorial", passo} entrega a recompensa de um passo cumprido (conferido no histórico: ações aceitas, batalhas e
  espionagens), uma vez só; {acao: "pular_tutorial"} entrega tudo o que falta (linhas com `pulado`); /estado traz
  `tutorial` (passos, cumprido, recebido, estratagemas). Estratagemas ganhos ficam em `imperios.estratagemas`.
  App: cartão no topo do Império (a receber, próximo passo, pular), com prévia antes de confirmar.
  Guia (telas/guia.dart, só com o tutorial obrigatório): a tela escurece e só o botão do próximo passo responde
  (contorno dourado; `_Bloqueio` recusa os toques fora dele), com um balão (título do passo, o que fazer e a
  recompensa) e a pílula "TUTORIAL · PASSO N DE 9" com "Pular o tutorial" no alto. Nas folhas o balão fica no alto
  (`balaoNoTopo`) para não cobrir o custo; a construção e a quantidade do passo já vêm escolhidas; no passo de treinar,
  o guia aponta uma tropa que o império ainda não tem (o passo da composição pede dois tipos). Quando o estado novo
  traz passos recebidos (a recompensa vem sozinha com a ação), o app mostra o cartão "Passo concluído" (o que recebeu,
  progresso, próximo passo) e, no fim, a tela "Tutorial concluído" ou "Tutorial pulado" (tutorial_conclusao.dart).
  `GuiaEscopo` fica no `builder` do MaterialApp para alcançar folhas e páginas; o destaque só aparece na tela de cima.
  Sem o tutorial obrigatório (modo demonstração), fica só o cartão no Império.
  Velho General (aprovado pelo dono no canvas "Strategos: mentor e roteiro do tutorial", slug
  3a4851ca-1610-47ce-a592-36c20185035d): retrato em `assets/mentor/velho_general.png` (imagem escolhida pelo dono),
  `telas/velho_general.dart` (RetratoGeneral, a frase de cada passo em `fraseDoGeneral`, boas-vindas em três telas).
  As boas-vindas abrem uma vez por abertura do app enquanto o império não recebeu nenhum passo do tutorial obrigatório;
  "Pular" nelas abre a folha de pular o tutorial. O balão do guia traz o retrato e a fala; o passo concluído e a tela
  final também. As abas com alvos do guia montam a lista inteira (`telaInteira`): numa tela de celular o botão do
  passo ficava abaixo da dobra, a lista não o montava e a tela escura sumia.
  Ordem (decisão do dono): o tutorial segue a ordem do config; só o passo atual (o primeiro não recebido, regras
  `passoAtual`) pode ser recebido (recusa `fora_de_ordem`); uma ação feita antes ainda conta para o passo quando
  ele chegar. O app mostra um passo de cada vez.
  Obrigatório (decisão do dono, `tutorial_obrigatorio` no config): até terminar ou pular, o servidor só aceita a ação
  do passo atual (regras `acaoPermitidaNoTutorial`; recusa `tutorial` em /previa e /acao, antes de tudo, sem gravar).
  Sempre valem: receber e pular; governar só no passo dele (decisão do dono; o teste confere que um império novo faz
  o tutorial todo com o que tem); com o passo cumprido, explorar também (a mina da recompensa precisa de província livre); no passo da composição, treinar e
  espionar; no do ataque, espionar. O app avisa antes de abrir a folha (`GuiaControlador.permite`) e traz o guia
  de volta. Os testes das outras partes, o modo demonstração e os jogadores automáticos usam o config com a trava
  desligada.
  Recompensa automática (decisão do dono): depois de uma ação aceita, /acao entrega sozinha a do passo atual cumprido
  e dos seguintes já cumpridos (`entregarPassosCumpridos`, cada uma uma `acaoTutorial` com histórico) e a resposta traz
  `tutorial {passos, recompensa, concluido}`. Se a entrega for recusada (sem província livre), o passo fica cumprido e
  o app oferece receber; explorar continua liberado e entrega na ação seguinte.
  Escolhas a confirmar com o dono:
  "montar composição" = atacar com mais de um tipo de tropa; pular dá só as recompensas (1 mina; o simulador
  começa com 2 minas e sem os 2 turnos do explorar).
- Feito: Relatório de ausência. Servidor: /ausencia conta desde a última ação aceita do próprio império (ler não
  grava nada, então abrir o app não zera o relatório): turnos ganhos e perdidos por estar no máximo (regras:
  `turnosPerdidos`, a partir do relógio da última ação), desgaste dos dias que viraram (aplicado ao estado que a
  última ação deixou), ataques e espionagens fracassadas sofridos, fim da proteção ou da trégua. App: folha
  "Enquanto você esteve fora" ao abrir o jogo, só se houver novidade (turnos ganhos sozinhos não contam), com
  atalho para os relatórios; aparece uma vez por abertura do app.
- Feito: Sabotagem (não existe no simulador; escolhas do dono): chance como a da espionagem com
  `espionagem.sabotagem.peso_defensor`; a falha perde espiões como na espionagem e o alvo vê o nome de quem tentou; o
  sucesso corta `corte_producao` da produção do alvo por `duracao_horas` (× `duracao_sabotagem` da Pérsia) e o alvo
  não sabe quem foi; sabotagens não somam (uma nova só renova, nunca encurta). Regras: sabotagem.ts e
  `Contexto.sabotado` em `fatorProducao`. Servidor: `imperios.sabotada_ate`, tabela `sabotagens`; quem está protegido
  ou em trégua não pode ser sabotado (escolha do código, como no ataque); trava sabotador e alvo em ordem de id.
  App: botão Sabotar na página do oponente, aviso "Produção sabotada" no Império, seções nos relatórios, notícias
  (só para o alvo) e ausência. No modo demonstração, as prévias de espionar e sabotar valem para qualquer alvo.
- Feito: Estratagemas (escolhas do dono): comprados por `estratagemas.custo_prestigio` (50, acrescentado ao
  config, como o `turnos_ataque: -1` da marcha forçada) e usados sem gastar turnos, um de cada tipo ativo por vez.
  Marcha forçada e espiões duplos ficam guardados até serem consumidos (próximo ataque; próxima espionagem ou
  sabotagem sofrida, que falha); fortificar (muralha temporária só na força da defesa) e celeiros cheios (menos
  manutenção de comida das tropas) duram as horas do config. Regras: estratagemas.ts, `SituacaoAtaque.marchaForcada`
  e `muralhaTemporariaDefensor`, `Contexto.celeirosCheios`, parâmetro `espioesDuplos` em espionar/sabotar.
  Servidor: {acao: "comprar_estratagema", n} e {acao: "estratagema", tipo} pelas /previa e /acao; colunas
  `marcha_forcada`, `espioes_duplos`, `fortificado_ate`, `celeiros_ate` em `imperios`; /estado traz `estratagemas`.
  A espionagem agora trava espião e alvo (consome os espiões duplos). App: seção Estratagemas na aba Exército.
- Corrigido (achado pelos jogadores automáticos): com o ouro já negativo (manutenção maior que a renda, que o
  simulador permite), ações sem custo de ouro (governar) eram recusadas e o império travava. Agora só se confere o
  que o passo custa. A decidir com o dono: não há saída para quem fica com renda de ouro negativa (não existe
  dispensar tropas nem consequência para ouro negativo).
- Roteiro até o teste definitivo (sem publicação e sem outros jogadores): 1. Ranking (feito); 2. Notícias e
  histórico público (feito); 3. Tutorial em passos, com recompensas (feito); 4. Relatório de ausência (feito); 5. Sabotagem (feito);
  6. Estratagemas (feito); 7. Passada estética (com os prints do dono). Ao relatar progresso, terminar com
  "Faltam X passos para o teste definitivo".
- Feito: Retorno das tropas (decisão 27), nas regras, no servidor e no app (Em marcha, aviso na prévia do ataque,
  chegada no relatório da batalha e na ausência). O gerar_demo deixa um exército em marcha e o tutorial pela metade
  (tira, só no banco local, as entregas automáticas depois do 4º passo); o modo demonstração faz a marcha chegar
  sempre em 12 min.
- Passada estética (em andamento, aprovada pelo dono no canvas "Strategos: logo, escudos e escolha da civilização",
  slug e3f75754-91e8-402d-ab51-10aaf6a4d8b2): logo A (escudo com Σ e lanças, `assets/logo/logo.svg`, ícones do app), um
  escudo por civilização (`assets/escudos/<id>.svg`, widget `Brasao(civilizacao:)` com flutter_svg; Roma gládio e
  louros, Esparta Λ no hoplon, Mongóis soyombo), nomes das civilizações em maiúsculas (`civilizacaoExibida`), botão
  Fundar império fixo na área segura. Escolha da civilização no formato A (lista com etiquetas): /round manda `formacoes` exclusivas de
  cada civilização e `padroes` (nível máximo da muralha, turnos do ataque); textos em `civilizacao_textos.dart`.
  Quadros da aba Império: um toque abre uma folha simples (o que é, ganha com, perde com; `telas/explicacoes.dart`);
  os detalhes ficam para um manual. O imposto se ajusta pela folha do ouro (prévia do servidor com o ouro por turno).
  Padrão de texto e estilo (canvas "Padrão de texto, folhas e tutorial", slug 058decc7-5c9a-4c59-b64e-9f551e69b596,
  aprovado pelo dono): títulos de tela em Cinzel maiúsculo (`estiloTituloTela`), seções em Cinzel carmim
  (`TituloSecao`), linhas "rótulo … valor" com o número à direita (`LinhaValor`, ganho verde, perda vermelha),
  mensagens que começam com Feito/Atenção/Falta (`Mensagem`), botões com verbo e número ("Construir 5 minas",
  "Espionar Roma"; nunca "OK" ou "Confirmar"). Folha de ação (painel_acao.dart): opções numa grade de quadros
  iguais com ícone (`GradeOpcoes`), quantidade com − e + e atalhos 1/5/10/Máx. (Máx. pergunta ao servidor quantas
  cabem), custo pedido sozinho ao servidor a cada mudança (sem "Ver custo") numa tabela Custa / Você tem / Fica
  (`TabelaCusto`). Criação do império: o cartão da civilização escolhida abre com Vantagens, Desvantagens, a formação
  exclusiva numa linha e as etiquetas (muralha máxima, turnos do ataque); botão "Fundar <nome>". Império: quadro
  "Terreno do dia" (terreno_do_dia.dart: efeito para todos, "Muda em X h. Amanhã é surpresa.", o toque mostra os
  quatro).
  Segunda passada (prints do dono): botões de ação com título, uma linha curta e os números em itens que não quebram
  (`BotaoAcao.itens`); tabela de custo Custo / Tem / Depois, sem nota de rodapé; recusas no padrão por motivo
  (`textoRecusa`: "Faltam turnos. Você tem 543."), com o botão do máximo dizendo a ação ("Governar 543 turnos");
  grade de opções sem cortar nomes e com colunas equilibradas (`colunasEquilibradas`); trégua, espionar, sabotar e
  estratagemas com a tabela de custo.
  Terceira passada (pedido do dono): cartões de ação só com o nome, centralizados; quadro direto "Custo / Ganha / Perde"
  (`QuadroCusto`, `quadroDaAcao`) no lugar da tabela; treino com o custo de cada tropa em linhas; desgaste em linhas
  ("Em 6 horas", "Prestígio −1"); quadros Terreno e Impostos lado a lado; pedido_invalido vira um texto claro.
  Quarta passada (prints do dono): construir sem "tem N" e sem o ouro por turno (só o aviso se ficar negativo);
  tropas com a parte do exército (contando as em marcha); "Desgaste · em 3 h" contando para baixo; exercício militar com
  um toque (um por dia); resultado de espionar e sabotar numa folha, a última falha no quadro do espião e a notícia
  `espionagem_falhou` (só para quem espionou); pedido_invalido técnico ("campo …") vira o texto de versões diferentes
  também nas prévias. Sabotagem (decisão do dono): 3 turnos, 15% da produção por 6 horas.
  Quinta passada (prints do dono): o quadro das ações mostra o custo em turnos e o "Resultado" de cada recurso (o que
  paga somado ao que os turnos gastos produzem: "−50 ouro, +70 ferro"; `quadroDaAcao`), para não parecer que se gasta
  pedra para ganhar pedra; relatório do espião, resultado da sabotagem e exército em marcha em linhas "rótulo … valor"
  (`linhasEspionagem`, `linhasSabotagem`, `ListaLinhas`); notícia `sabotagem_feita` (só para quem sabotou, com o
  resultado); defesa e ataque numa grade de cartões, dois por linha (Todas as tropas, formação da civilização, os
  espaços montados com "Editar" ou "Espaço livre N", e "Mais espaços · em breve"); exercício em destaque (carmim)
  quando disponível e apagado depois de feito.
  Sexta passada (prints do dono): nada embaixo dos botões do celular (SafeArea embaixo no `builder` do MaterialApp, para
  todas as telas e folhas); nome do império inteiro no topo (a letra diminui se não couber); títulos de tela e de folha
  numa linha só (`TituloTela`, em tema.dart); a nota das construções explica que todas custam o mesmo e encarecem.
  Falta o login com Google.
- Feito: Alianças (decisão 35), nas regras, no servidor e no app, com o painel do líder; novos rankings (decisão 36);
  fim do round com medalhas (decisão 37). Ideias aprovadas para depois: painel de admin, dispensar tropas, mensagens entre
  jogadores, login com Google, notificações, manual; tradução automática do mural.
- Feito: melhorias do teste (decisões 39 a 44): Pacote A (regras e servidor) e Pacote B (telas); demo regerado no modo
  novo. Pacote C (chat, avisos no celular, prêmios, guerra de 120 dias, capítulos) fica para depois do reteste.
  A decidir com o dono: o título de Inimigos Abatidos, se as mortes entram no título principal da guerra e se o império
  continua entre os capítulos.
- Reteste em etapas (o dono apresenta, aprova e só então se corrige): Etapas 1 a 7 feitas (decisões 45 a 51). O tutorial será
  repensado depois.
- Publicação preparada (PUBLICAR.md): as regras vão para o deploy pela cópia em `_shared/regras/`
  (o deploy só empacota `supabase/functions`); `criar_round` com opções de teste acelerado; a chave publicável
  vem de SUPABASE_ANON_KEY, SUPABASE_PUBLISHABLE_KEYS ou CHAVE_PUBLICAVEL. Ainda não publicado pelo dono.
