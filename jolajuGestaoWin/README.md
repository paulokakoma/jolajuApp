# Jolaju App — Gestão Windows

Aplicação de gestão em Flutter para Windows, com dados operacionais locais em
SQLite e autenticação centralizada na API Jolaju.

O login está desativado por padrão temporariamente; a aplicação abre diretamente
no modo local. Para voltar a exigir autenticação, executar com
`--dart-define=JOLAJU_REQUIRE_LOGIN=true`.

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
