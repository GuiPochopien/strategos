# Strategos (nome provisório): kit para começar a programar

Este kit leva o que foi decidido e testado para dentro do código. O documento de referência é o "Eixo do Mal — remake: escopo e plano", com as abas Plano, Livro de regras (v0.3), Jornada do jogador e Teste de balanceamento.

## O que tem aqui

| Arquivo | Para que serve |
| --- | --- |
| `game_config.json` | Todos os números das regras v0.3. O código lê daqui; nenhum número de regra fica fixo no código. |
| `simulador/simround.py` | Simulador de round (40 impérios, 30 dias, alianças). Vira a base dos testes automáticos das regras. |
| `simulador/regras_v03.json` | Parâmetros do simulador equivalentes à v0.3. |
| `simulador/analise.py`, `resumo.py`, `analise_ali.py` | Relatórios do simulador (perfis, civilizações, formações, alianças). |
| `PROMPT_INICIAL.md` | O primeiro pedido para colar no Claude Code. |

Rodar o simulador (Python 3, sem bibliotecas extras):

```
cd simulador
python3 simround.py 40 "$(cat regras_v03.json)" resultado.pkl
python3 analise.py resultado.pkl
python3 analise_ali.py resultado.pkl
```

## Decisões que valem para o código

- Flutter para o app (web e celular, mesmo código); Supabase para login, banco PostgreSQL e funções no servidor.
- Toda regra roda no servidor, em TypeScript. O app só mostra telas e envia pedidos.
- Turnos calculados pelo relógio (hora do último acesso), não por tarefa agendada.
- Ataques em transação com trava: dois ataques ao mesmo alvo nunca rodam ao mesmo tempo.
- Ações em lote desde a primeira versão.
- Registro de toda ação, para investigar trapaças e desfazer erros.

## Ordem das fases (do Plano)

1. Base técnica: projeto, banco, login, publicado online desde o primeiro dia.
2. Núcleo do império: turnos, economia, construções, explorar, treinar.
3. Combate, espionagem, formações, trégua.
4. Alianças, mensagens, notícias, rankings (Domínio e Estratego).
5. Rounds, tutorial, relatório de ausência, painel de administração.
6. Alfa fechado: 10 a 20 pessoas, round de 14 dias.

## Pontos para observar no alfa

- Agressão calculada vence quase sempre quando há alianças.
- Roma pode estar forte; Esparta e Egito foram reequilibrados.
- O novato sofre com alianças: tutorial e proteção inicial são críticos.
- Travas contra contas criadas no meio do round são provisórias.
