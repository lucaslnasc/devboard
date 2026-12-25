# DevBoard: modelagem do banco

PostgreSQL 16, versionado com Flyway. O schema completo está em [`V1__schema_inicial.sql`](V1__schema_inicial.sql).
Coloque o arquivo em `backend/src/main/resources/db/migration/`.

## Diagrama ER

```mermaid
erDiagram
    users ||--o{ refresh_tokens : "tem"
    users ||--o{ board_members : "participa"
    boards ||--o{ board_members : "tem"
    boards ||--o{ invitations : "envia"
    boards ||--o{ board_columns : "tem"
    boards ||--o{ labels : "define"
    boards ||--o{ activities : "registra"
    board_columns ||--o{ cards : "contém"
    cards ||--o{ card_assignees : "atribuído a"
    users ||--o{ card_assignees : "responsável"
    cards ||--o{ card_labels : "marcado"
    labels ||--o{ card_labels : "usada em"
    cards ||--o{ comments : "tem"
    users ||--o{ comments : "escreve"
    comments ||--o{ comment_mentions : "menciona"
    users ||--o{ comment_mentions : "mencionado"
    cards ||--o{ attachments : "tem"
    cards |o--o{ activities : "histórico"
    users ||--o{ notifications : "recebe"

    users {
        uuid id PK
        bigint github_id UK
        varchar username UK
        varchar name
        varchar email
        varchar avatar_url
    }
    refresh_tokens {
        uuid id PK
        uuid user_id FK
        char token_hash UK
        timestamptz expires_at
        timestamptz revoked_at
    }
    boards {
        uuid id PK
        varchar name
        char color
        uuid created_by FK
        timestamptz archived_at
        bigint version
    }
    board_members {
        uuid board_id PK,FK
        uuid user_id PK,FK
        varchar role "OWNER | EDITOR | VIEWER"
    }
    invitations {
        uuid id PK
        uuid board_id FK
        varchar email
        varchar role "EDITOR | VIEWER"
        char token_hash UK
        varchar status "PENDING | ACCEPTED | ..."
        timestamptz expires_at
    }
    board_columns {
        uuid id PK
        uuid board_id FK
        varchar name
        varchar position "fractional index"
        int wip_limit
    }
    cards {
        uuid id PK
        uuid board_id FK
        uuid column_id FK
        varchar title
        text description
        varchar position "fractional index"
        date due_date
        bigint version
    }
    card_assignees {
        uuid card_id PK,FK
        uuid user_id PK,FK
    }
    labels {
        uuid id PK
        uuid board_id FK
        varchar name
        char color
    }
    card_labels {
        uuid card_id PK,FK
        uuid label_id PK,FK
    }
    comments {
        uuid id PK
        uuid card_id FK
        uuid author_id FK
        text content
        timestamptz deleted_at
    }
    comment_mentions {
        uuid comment_id PK,FK
        uuid user_id PK,FK
    }
    attachments {
        uuid id PK
        uuid card_id FK
        varchar file_name
        bigint size_bytes
        varchar storage_key UK
        varchar status "PENDING | UPLOADED"
    }
    activities {
        bigint id PK
        uuid board_id FK
        uuid card_id FK "nullable"
        uuid actor_id FK
        varchar type
        jsonb payload
    }
    notifications {
        bigint id PK
        uuid user_id FK
        varchar type
        jsonb payload
        timestamptz read_at
    }
```

## As 15 tabelas, por grupo

| Grupo | Tabelas | Para que serve |
|---|---|---|
| Autenticação | `users`, `refresh_tokens` | Usuário vindo do GitHub e sessões renováveis |
| Quadros e acesso | `boards`, `board_members`, `invitations` | Quem participa de cada quadro e com qual papel |
| Conteúdo | `board_columns`, `cards`, `card_assignees`, `labels`, `card_labels` | O Kanban em si |
| Colaboração | `comments`, `comment_mentions`, `attachments` | Conversa e arquivos dentro do card |
| Rastreio | `activities`, `notifications` | Histórico do quadro e o "sininho" de cada usuário |

## Decisões de modelagem (bom para explicar em entrevista)

### 1. UUID como chave primária
Os IDs aparecem na URL (`/boards/3f2a...`). Com ID sequencial, alguém troca `/boards/41` por `/boards/42` e descobre que o quadro existe.
A exceção são `activities` e `notifications`, que usam `BIGINT` sequencial: crescem muito, nunca aparecem na URL e o ID crescente serve para paginar por cursor (`WHERE id < :ultimoId`).

### 2. `position` com fractional indexing e `COLLATE "C"`
Cada card guarda uma posição em texto (`"a0"`, `"a0V"`, `"a1"`). Para colocar um card entre `a0` e `a1`, gera-se uma chave no meio (`a0V`) e **só uma linha é atualizada**, em vez de renumerar a coluna inteira.

- Use a mesma lógica nos dois lados: a lib [`fractional-indexing`](https://www.npmjs.com/package/fractional-indexing) no Angular e uma porta dela no Java. O backend deve recalcular ou validar a posição, sem confiar no front.
- `COLLATE "C"` é obrigatório. A collation padrão (`pt_BR`, `en_US`) ignora maiúsculas e minúsculas e embaralha a ordem.
- `UNIQUE (column_id, position)`: se dois usuários soltarem um card no mesmo lugar ao mesmo tempo, o segundo recebe erro de unicidade. O backend gera uma nova chave e tenta de novo.

### 3. Lock otimista com `version`
`cards`, `board_columns` e `boards` têm `version` (mapeado com `@Version` no JPA). O front envia a versão que conhece; se outra pessoa alterou antes, o Hibernate lança `OptimisticLockException`, que vira **409 Conflict** (veja o diagrama 04).

### 4. `board_id` repetido em `cards`
Em tese daria para chegar no quadro pela coluna. Repetir o `board_id` deixa a checagem de permissão (a mais executada do sistema) sem JOIN e facilita carregar o quadro inteiro em uma consulta.

### 5. Regras garantidas pelo banco, não só pelo Java
| Regra | Como |
|---|---|
| Só um OWNER por quadro | índice único parcial `WHERE role = 'OWNER'` |
| Sem convite pendente duplicado (ignorando maiúsculas) | índice único parcial em `lower(email)` |
| Anexo de no máximo 10 MB | `CHECK (size_bytes <= 10485760)` |
| Papéis e status válidos | `CHECK (role IN (...))` |
| Cor em hexadecimal | `CHECK (color ~ '^#[0-9A-Fa-f]{6}$')` |

### 6. Tokens guardados como hash
`refresh_tokens.token_hash` e `invitations.token_hash` guardam o SHA-256, nunca o token puro. Se o banco vazar, os links de convite e as sessões continuam seguros.

### 7. O que apagar e o que manter
- Apagar o **quadro** apaga tudo em cascata (colunas, cards, comentários, histórico).
- Apagar um **card** mantém o histórico: `activities.card_id` vira `NULL` e o `payload` JSON guarda o título para exibir "Ana apagou o card *Login*".
- **Comentários** usam soft delete (`deleted_at`) para mostrar "comentário removido" sem quebrar a conversa.
- Quadros e cards têm `archived_at`: arquivar é diferente de apagar e pode ser desfeito.

### 8. `payload` em JSONB no histórico
Cada tipo de atividade tem dados diferentes (`CARD_MOVED` tem origem e destino; `MEMBER_JOINED` tem o papel). Uma coluna JSONB evita criar uma tabela por tipo de evento.

## Índices e as consultas que eles atendem

| Índice | Consulta |
|---|---|
| `idx_board_members_user` | Tela inicial: quadros de que eu participo |
| `idx_cards_board_column_pos` | Abrir o quadro com os cards já ordenados |
| `idx_activities_board` | Histórico do quadro, paginado |
| `idx_notifications_unread` | Contador de notificações não lidas |
| `idx_attachments_pending` | Job que limpa uploads abandonados |

## Exemplo de entidade JPA

```java
@Entity
@Table(name = "cards")
public class Card {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "board_id", nullable = false)
    private UUID boardId;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "column_id")
    private BoardColumn column;

    @Column(nullable = false, length = 200)
    private String title;

    private String description;

    @Column(nullable = false, length = 64)
    private String position;

    private LocalDate dueDate;

    @ManyToMany
    @JoinTable(name = "card_assignees",
        joinColumns = @JoinColumn(name = "card_id"),
        inverseJoinColumns = @JoinColumn(name = "user_id"))
    private Set<User> assignees = new HashSet<>();

    private Instant archivedAt;

    @Version
    private Long version;

    @CreationTimestamp private Instant createdAt;
    @UpdateTimestamp   private Instant updatedAt;
}
```

Dicas para o JPA:
- Use `spring.jpa.hibernate.ddl-auto=validate`. Quem cria as tabelas é o Flyway; o Hibernate só confere se as entidades batem com elas.
- Enums (`Role`, `InvitationStatus`) com `@Enumerated(EnumType.STRING)`.
- Para `payload` JSONB: `@JdbcTypeCode(SqlTypes.JSON)` em um `Map<String, Object>` (Hibernate 6).
- Desative `spring.jpa.open-in-view` e carregue o quadro com `JOIN FETCH` ou DTO projection para evitar N+1.
