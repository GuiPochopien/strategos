# Strategos: app Flutter

Web primeiro, Android com o mesmo código. O app não tem nenhuma regra de jogo: mostra o que a
Edge Function `jogo` responde e envia pedidos (intenções, como "construir 5 mercados").

## Rodar

Sem configuração, o app abre no **modo demonstração**: telas com respostas reais do servidor
gravadas em `assets/demo/` (nenhuma ação é executada).

```
flutter run -d chrome
```

Ligado a um projeto Supabase (a chave é a anon/publishable, que é pública):

```
flutter run -d chrome --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co --dart-define=SUPABASE_KEY=CHAVE
```

No Android Studio, os mesmos `--dart-define` vão em Run > Edit Configurations > Additional run args.

## Estrutura

- `lib/api/`: `JogoApi` e `Sessao` (interfaces), implementações Supabase e demonstração
- `lib/modelos.dart`: respostas do servidor e pedidos de ação
- `lib/telas/`: login, entrada no round, império, painel de ações em lote
- `test/`: testes com API falsa que usa as respostas reais de `assets/demo/`

## Testes

```
flutter analyze && flutter test
```
