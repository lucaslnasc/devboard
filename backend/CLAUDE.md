# DevBoard: backend

Kanban colaborativo em tempo real, no estilo Trello, feito como **projeto de portfólio**.
O desenvolvedor implementa o projeto para aprender: explique o porquê das decisões, não só o código.

**Responda sempre em português do Brasil.** Nomes de classes, métodos, variáveis, tabelas e colunas ficam em inglês.

## Stack

- Java 25, Spring Boot 4.2.x, Maven (use sempre o wrapper `./mvnw`)
- PostgreSQL 16 via `compose.yaml`, que o Spring Docker Compose Support sobe sozinho ao rodar a aplicação. A porta está em `compose.yaml`
- Flyway para o schema, Spring Data JPA (Hibernate) só para acesso aos dados
- Spring Security: login com GitHub (OAuth2 Client) e API stateless com JWT (OAuth2 Resource Server, sem JJWT)
- WebSocket com STOMP para tempo real
- Testes: JUnit 5, AssertJ, Mockito, Testcontainers

## Comandos

```bash
./mvnw spring-boot:run          # sobe Postgres + Mailpit (compose.yaml) e a API em :8080
./mvnw test                     # testes unitários
./mvnw verify                   # testes de integração (precisa do Docker rodando)
docker compose ps               # estado dos containers
docker compose logs postgres    # logs do banco
```

- Health check: `GET /api/health` e `GET /actuator/health`
- Mailpit (e-mails de dev): http://localhost:8025

## Documentação do projeto (fora de `backend/`)

Leia o documento relevante antes de implementar uma funcionalidade:

- `../docs/roadmap/ROADMAP.md`: etapas, checklists e critério de "pronto" de cada uma
- `../docs/banco/README.md`: decisões de modelagem; `../docs/banco/V1__schema_inicial.sql` é o schema
- `../docs/diagramas/`: fluxos de login, mover card, autorização, convite e upload

## Estrutura: pacotes por funcionalidade

Pacote base: `com.devboard`. Se o projeto usar outro, siga o que estiver no código.

```
config/      Security, WebSocket, CORS, OpenAPI
common/      tratamento de erros (ProblemDetail), utilitários
auth/        login GitHub, JWT, refresh token
user/  board/  card/  comment/  invitation/  attachment/  activity/  notification/
```

Cada funcionalidade tem as próprias camadas: `XController`, `XService`, `XRepository`, entidade e DTOs.
**Não** crie pacotes por tipo, como `controllers/` e `services/`.

## Regras de arquitetura

1. **Controller → Service → Repository.** Controller só recebe, valida (`@Valid`) e devolve. Regra de negócio fica no service.
2. **Nunca exponha entidade JPA na API.** Entrada e saída são `record` DTOs.
3. **`@Transactional` fica no service**, e `readOnly = true` nas consultas.
4. **Toda operação em quadro passa por `BoardPermissionService`**, antes de qualquer leitura ou escrita.
   - Quem não é membro recebe **404** (não revela que o quadro existe)
   - Membro sem o papel necessário recebe **403**
   - Papéis: `OWNER` > `EDITOR` > `VIEWER`. A tabela de permissões fica no enum `Action`, num lugar só
5. **Erros** saem como `ProblemDetail` (RFC 9457) a partir de um único `@RestControllerAdvice`.
6. **Concorrência:** `cards`, `board_columns` e `boards` usam `@Version`. `OptimisticLockException` vira **409**.
7. **Ordenação:** quem calcula `position` (fractional indexing) é o **backend**. O cliente informa entre quais itens o card ficou, nunca a posição.
8. **Tempo real:** eventos de WebSocket são publicados com `@TransactionalEventListener(phase = AFTER_COMMIT)`, nunca de dentro da transação.
9. **Histórico:** toda alteração em quadro, coluna, card, comentário ou membro registra uma linha via `ActivityService`.
10. **Sem `open-in-view`:** carregue o necessário com `JOIN FETCH` ou projeção, para evitar N+1 e `LazyInitializationException`.

## Banco de dados

- O schema muda **só por migration Flyway**: `src/main/resources/db/migration/V{n}__descricao.sql`, com dois underscores
- **Nunca edite uma migration já aplicada.** Para corrigir algo, crie a próxima versão
- `ddl-auto: validate`: o Hibernate só confere o schema, nunca altera
- Chaves primárias `UUID` (`gen_random_uuid()`), exceto `activities` e `notifications`, que usam `BIGINT IDENTITY` para paginar por cursor
- Colunas `position` usam `COLLATE "C"`; sem isso, a ordenação quebra
- Regras críticas também ficam no banco: `CHECK`, `UNIQUE` e índices únicos parciais
- Tokens (refresh e convite) são salvos como hash SHA-256, nunca o valor puro
- Enums do Java são mapeados com `@Enumerated(EnumType.STRING)`; JSONB com `@JdbcTypeCode(SqlTypes.JSON)`

## Segurança

- Nenhum segredo no código ou em arquivo versionado: use `${VARIAVEL:padrao-de-dev}` no `application.yml` e variáveis de ambiente em produção
- API stateless: CSRF desligado, sem sessão
- Todo DTO de entrada tem Bean Validation (`@NotBlank`, `@Size`...)
- WebSocket: o JWT é validado no `CONNECT` e a participação no quadro é checada no `SUBSCRIBE`
- Uploads: validar tipo e tamanho (até 10 MB) antes de gerar a URL pré-assinada

## Testes

- **Unitários** para regras puras: `BoardPermissionService`, `FractionalIndex`, services com Mockito
- **Integração** com `@SpringBootTest` + Testcontainers (PostgreSQL real, **nunca H2**)
- Todo endpoint novo tem pelo menos um teste de integração do caminho feliz e um do acesso negado
- Nome dos testes descrevendo o comportamento, em inglês: `viewerCannotCreateColumn()`
- AssertJ (`assertThat`) em vez dos asserts do JUnit

## Git

- Conventional Commits com descrição em português: `feat(card): mover card entre colunas`
- Prefixos: `feat`, `fix`, `test`, `refactor`, `docs`, `chore`, `ci`
- Uma branch por tarefa (`feat/drag-and-drop`), com merge via Pull Request
- Não faça commit nem push sem o desenvolvedor pedir

## Situação atual

> Atualize esta seção ao concluir cada etapa do roadmap.

- [x] Etapa 0 (backend): projeto gerado, `compose.yaml`, migration V1 aplicada, `SecurityConfig` liberando o health check, `HealthController`
- [ ] Etapa 0 (restante): `environment.ts` do frontend, CI no GitHub Actions, deploy
- [ ] Etapa 1: login com GitHub + JWT

## Quando perguntar

Termine o que foi pedido sem pedir confirmação a cada passo; efeitos colaterais pequenos vão no resumo final. Pergunte antes só se houver um risco que o desenvolvedor talvez não conheça (perder dados ou arquivos, mexer fora do pedido) ou uma escolha que mude o resultado. Commit e push continuam só quando pedidos.
