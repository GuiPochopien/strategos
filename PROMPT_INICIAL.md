# Primeiro pedido para o Claude Code

Cole o texto abaixo no Claude Code, dentro de uma pasta vazia onde estejam `game_config.json` e a pasta `simulador/`.

---

Vamos construir o Strategos (nome provisório), um jogo de estratégia por turnos, em texto e números, inspirado no antigo Eixo do Mal, com civilizações antigas e regras baseadas em A Arte da Guerra. As regras completas estão em `game_config.json` (regras v0.3) e foram validadas com o simulador em `simulador/simround.py`.

Decisões fixas:
- App em Flutter (web primeiro, celular depois, mesmo código).
- Supabase: autenticação, PostgreSQL e funções no servidor em TypeScript.
- Toda regra do jogo roda no servidor. O app só mostra telas e envia pedidos; nunca confia em números vindos do app.
- Nenhum número de regra fixo no código: tudo vem de `game_config.json`, carregado e versionado no banco por round.
- Turnos calculados pela hora do último acesso (3 por hora, máximo 108).
- Ações em lote (construir N, governar N, explorar N) com custo total mostrado antes de confirmar.
- Ataques em transação com trava, para que dois ataques ao mesmo alvo nunca rodem ao mesmo tempo.
- Toda ação registrada num histórico.

Primeira etapa (fase 1 e início da fase 2):
1. Proponha a estrutura do repositório (app Flutter, funções do servidor, migrações do banco, pacote de regras) e o modelo de dados: jogador, império, construções, tropas, rounds, ações.
2. Crie um pacote de regras em TypeScript, sem dependência de banco, com as fórmulas de economia (produção por turno, capacidade de população, eficiência, custo de explorar) lendo `game_config.json`.
3. Escreva testes automáticos para esse pacote, conferindo os mesmos números do simulador (por exemplo: custo de explorar com 20, 300 e 700 províncias; capacidade inicial de população igual a 500).
4. Configure o login e a tela inicial do império no Flutter, ainda com dados de exemplo.

Antes de escrever código, me mostre o plano e as decisões de estrutura para eu aprovar. Depois avance uma parte por vez, rodando os testes a cada passo.
