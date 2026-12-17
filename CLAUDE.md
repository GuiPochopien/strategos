# Strategos (nome provisório)

Jogo de estratégia por turnos, em texto e números, inspirado no antigo Eixo do Mal, com civilizações antigas (Cartago, Roma, Egito, China Han, Bizâncio, Macedônia, Esparta, Pérsia, Mongóis) e regras baseadas em A Arte da Guerra. Rounds de 30 dias (alfa: 14).

## Fontes de verdade

- `game_config.json`: **todos** os números das regras v0.3. Nenhum número de regra fica fixo no código.
- `simulador/simround.py` (+ `simulador/regras_v03.json`): simulador em Python que validou as regras. É a referência numérica para os testes do pacote de regras. Não editar sem combinar com o dono do projeto.
- `LEIA-ME.md`: visão geral do kit, ordem das fases e pontos para observar no alfa.

## Decisões fixas

- **App em Flutter** (web primeiro, celular depois, mesmo código). O dono do projeto sabe Flutter e revisa o código: escrever Dart idiomático e legível.
- **Supabase**: login (Auth), PostgreSQL e funções no servidor em TypeScript (Edge Functions, Deno).
- **Toda regra roda no servidor.** O app só mostra telas e envia pedidos (intenções, como "construir 5 mercados"). Nunca confiar em números vindos do app: custos, produção, turnos e resultados são sempre recalculados no servidor.
- **Nenhum número de regra fixo no código**: tudo vem do `game_config.json`, versionado no banco e associado a cada round.
- **Turnos pelo relógio**: calculados pela hora do último acesso (3 por hora, máximo acumulado 108), sem tarefa agendada.
- **Ações em lote** (construir N, governar N, explorar N), com o custo total mostrado antes de confirmar (prévia calculada pelo servidor).
- **Ataques em transação com trava**: dois ataques ao mesmo alvo nunca rodam ao mesmo tempo.
- **Toda ação registrada num histórico** (para investigar trapaças e desfazer erros).

## Como trabalhar neste repositório

- Idioma: código, nomes de domínio, comentários e mensagens em português (como o `game_config.json`).
- Avançar uma parte por vez e rodar os testes a cada passo.
- Mudou uma fórmula? O teste correspondente compara com o simulador; divergências do simulador precisam ser decididas pelo dono do projeto, não "corrigidas" em silêncio.
- Commits pequenos, mensagens em português.

## Estado atual

- Kit inicial: regras v0.3, simulador, LEIA-ME.
- Próximo passo: aprovação da estrutura do repositório e do modelo de dados; depois, o pacote de regras em TypeScript (economia) com testes conferindo os números do simulador.
