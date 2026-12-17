# Jolaju App — Gestão Windows

Aplicação de gestão em Flutter para Windows, com dados operacionais locais em
SQLite e autenticação centralizada na API Jolaju.

O login é obrigatório por padrão. Para desenvolvimento local sem autenticação,
executar com `--dart-define=JOLAJU_REQUIRE_LOGIN=false`. Quando o servidor está
indisponível ou recusa a sessão, contas autenticadas anteriormente neste
computador podem entrar em modo local se a palavra-passe corresponder ao
verificador guardado. Os registos ficam na base local e na fila de sincronização;
não são enviados até a conta voltar a ser aceite pelo servidor.

## Utilizadores

- O PostgreSQL é a fonte de verdade das contas e das credenciais.
- No primeiro arranque da API, o bootstrap cria o administrador configurado
  por `JOLAJU_ADMIN_USERNAME`, `JOLAJU_ADMIN_PASSWORD` e `JOLAJU_ADMIN_NAME`.
- Depois de um login válido, o perfil e um verificador PBKDF2-HMAC-SHA256 com
  salt aleatório são guardados na tabela SQLite `users`. A palavra-passe não é
  guardada. Se a API estiver sem ligação, esse verificador permite autenticar
  localmente; um login offline não dá acesso à API nem sincroniza dados.
- A autenticação offline fica válida até terminar sessão. O logout remove o
  verificador local; para voltar a entrar offline, é necessário autenticar-se
  online pelo menos uma vez nesse dispositivo.

Para testar localmente, iniciar o backend com `docker compose up -d` em
`jolajuBackend/` e entrar com as credenciais de administrador configuradas no
ficheiro `.env` do backend.

## Executar

```bash
flutter pub get
flutter run -d windows
```

## Gerar o instalador Windows

O executável Windows tem de ser compilado num runner Windows. Para publicar uma
versão assinada, configure os segredos `WINDOWS_SIGN_PFX` e
`WINDOWS_SIGN_PASSWORD` no GitHub e envie uma etiqueta de versão:

```bash
git tag gestao-win-v1.0.1 -m "Novidades da versão"
git push origin gestao-win-v1.0.1
```

O workflow **Instalador Windows** compila a aplicação, cria o instalador e
publica-o numa Release. No primeiro uso, os computadores devem confiar no
certificado incluído na Release (`confiar-certificado.cmd`); as atualizações
subsequentes são disponibilizadas pela própria aplicação.
