-- =====================================================================
-- DevBoard: schema inicial
-- Coloque em: backend/src/main/resources/db/migration/V1__schema_inicial.sql
-- Requer PostgreSQL 13+ (gen_random_uuid() nativo)
-- =====================================================================

-- ---------------------------------------------------------------------
-- USUÁRIOS E AUTENTICAÇÃO
-- ---------------------------------------------------------------------
CREATE TABLE users (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    github_id   BIGINT       NOT NULL UNIQUE,
    username    VARCHAR(100) NOT NULL UNIQUE,   -- login do GitHub, usado nas @menções
    name        VARCHAR(150),
    email       VARCHAR(255),
    avatar_url  VARCHAR(500),
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE TABLE refresh_tokens (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash  CHAR(64)    NOT NULL UNIQUE,    -- SHA-256 do token, nunca o token puro
    expires_at  TIMESTAMPTZ NOT NULL,
    revoked_at  TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_refresh_tokens_user ON refresh_tokens(user_id);

-- ---------------------------------------------------------------------
-- QUADROS E MEMBROS
-- ---------------------------------------------------------------------
CREATE TABLE boards (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name        VARCHAR(100) NOT NULL,
    description VARCHAR(500),
    color       CHAR(7)      NOT NULL DEFAULT '#0079BF' CHECK (color ~ '^#[0-9A-Fa-f]{6}$'),
    created_by  UUID         NOT NULL REFERENCES users(id),
    archived_at TIMESTAMPTZ,
    version     BIGINT       NOT NULL DEFAULT 0,  -- lock otimista (@Version)
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE TABLE board_members (
    board_id    UUID        NOT NULL REFERENCES boards(id) ON DELETE CASCADE,
    user_id     UUID        NOT NULL REFERENCES users(id)  ON DELETE CASCADE,
    role        VARCHAR(10) NOT NULL CHECK (role IN ('OWNER', 'EDITOR', 'VIEWER')),
    joined_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (board_id, user_id)
);
-- "Quais quadros eu participo?" (tela inicial)
CREATE INDEX idx_board_members_user ON board_members(user_id);
-- Garante exatamente no máximo 1 OWNER por quadro
CREATE UNIQUE INDEX uq_board_single_owner ON board_members(board_id) WHERE role = 'OWNER';

CREATE TABLE invitations (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    board_id    UUID         NOT NULL REFERENCES boards(id) ON DELETE CASCADE,
    email       VARCHAR(255) NOT NULL,
    role        VARCHAR(10)  NOT NULL CHECK (role IN ('EDITOR', 'VIEWER')),
    token_hash  CHAR(64)     NOT NULL UNIQUE,
    status      VARCHAR(10)  NOT NULL DEFAULT 'PENDING'
                CHECK (status IN ('PENDING', 'ACCEPTED', 'REVOKED', 'EXPIRED')),
    invited_by  UUID         NOT NULL REFERENCES users(id),
    accepted_by UUID         REFERENCES users(id),
    expires_at  TIMESTAMPTZ  NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);
-- Impede dois convites pendentes para o mesmo e-mail no mesmo quadro
CREATE UNIQUE INDEX uq_invitation_pending
    ON invitations(board_id, lower(email)) WHERE status = 'PENDING';

-- ---------------------------------------------------------------------
-- COLUNAS E CARDS
-- position usa fractional indexing ("a0", "a0V", "a1"...).
-- COLLATE "C" é obrigatório: compara byte a byte, igual à biblioteca
-- do front. Com a collation padrão (pt_BR/en_US) a ordem sai errada.
-- ---------------------------------------------------------------------
CREATE TABLE board_columns (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    board_id    UUID        NOT NULL REFERENCES boards(id) ON DELETE CASCADE,
    name        VARCHAR(60) NOT NULL,
    position    VARCHAR(64) COLLATE "C" NOT NULL,
    wip_limit   INT         CHECK (wip_limit > 0),
    version     BIGINT      NOT NULL DEFAULT 0,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_column_position UNIQUE (board_id, position)
);

CREATE TABLE cards (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    board_id    UUID         NOT NULL REFERENCES boards(id) ON DELETE CASCADE, -- desnormalizado: checagem de permissão sem JOIN
    column_id   UUID         NOT NULL REFERENCES board_columns(id) ON DELETE CASCADE,
    title       VARCHAR(200) NOT NULL,
    description TEXT,
    position    VARCHAR(64) COLLATE "C" NOT NULL,
    due_date    DATE,
    created_by  UUID         NOT NULL REFERENCES users(id),
    archived_at TIMESTAMPTZ,
    version     BIGINT       NOT NULL DEFAULT 0,  -- usado no 409 Conflict ao mover
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT uq_card_position UNIQUE (column_id, position)
);
-- Carregar o quadro inteiro já ordenado
CREATE INDEX idx_cards_board_column_pos ON cards(board_id, column_id, position)
    WHERE archived_at IS NULL;

CREATE TABLE card_assignees (
    card_id     UUID NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
    user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (card_id, user_id)
);
CREATE INDEX idx_card_assignees_user ON card_assignees(user_id);

CREATE TABLE labels (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    board_id    UUID        NOT NULL REFERENCES boards(id) ON DELETE CASCADE,
    name        VARCHAR(40) NOT NULL,
    color       CHAR(7)     NOT NULL CHECK (color ~ '^#[0-9A-Fa-f]{6}$'),
    CONSTRAINT uq_label_name UNIQUE (board_id, name)
);

CREATE TABLE card_labels (
    card_id     UUID NOT NULL REFERENCES cards(id)  ON DELETE CASCADE,
    label_id    UUID NOT NULL REFERENCES labels(id) ON DELETE CASCADE,
    PRIMARY KEY (card_id, label_id)
);

-- ---------------------------------------------------------------------
-- COMENTÁRIOS, MENÇÕES E ANEXOS
-- ---------------------------------------------------------------------
CREATE TABLE comments (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    card_id     UUID        NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
    author_id   UUID        NOT NULL REFERENCES users(id),
    content     TEXT        NOT NULL CHECK (length(content) BETWEEN 1 AND 5000),
    edited_at   TIMESTAMPTZ,
    deleted_at  TIMESTAMPTZ,              -- soft delete: mostra "comentário removido"
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_comments_card ON comments(card_id, created_at);

CREATE TABLE comment_mentions (
    comment_id  UUID NOT NULL REFERENCES comments(id) ON DELETE CASCADE,
    user_id     UUID NOT NULL REFERENCES users(id)    ON DELETE CASCADE,
    PRIMARY KEY (comment_id, user_id)
);

CREATE TABLE attachments (
    id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    card_id      UUID         NOT NULL REFERENCES cards(id) ON DELETE CASCADE,
    uploaded_by  UUID         NOT NULL REFERENCES users(id),
    file_name    VARCHAR(255) NOT NULL,
    content_type VARCHAR(100) NOT NULL,
    size_bytes   BIGINT       NOT NULL CHECK (size_bytes > 0 AND size_bytes <= 10485760), -- 10 MB
    storage_key  VARCHAR(300) NOT NULL UNIQUE,  -- ex: boards/{boardId}/cards/{cardId}/{uuid}
    status       VARCHAR(10)  NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'UPLOADED')),
    created_at   TIMESTAMPTZ  NOT NULL DEFAULT now()
);
CREATE INDEX idx_attachments_card ON attachments(card_id);
-- Job de limpeza: anexos que ficaram PENDING (upload abandonado)
CREATE INDEX idx_attachments_pending ON attachments(created_at) WHERE status = 'PENDING';

-- ---------------------------------------------------------------------
-- HISTÓRICO (AUDIT LOG) E NOTIFICAÇÕES
-- ---------------------------------------------------------------------
CREATE TABLE activities (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,  -- sequencial: paginação por cursor
    board_id    UUID        NOT NULL REFERENCES boards(id) ON DELETE CASCADE,
    card_id     UUID        REFERENCES cards(id) ON DELETE SET NULL,  -- histórico sobrevive ao card
    actor_id    UUID        NOT NULL REFERENCES users(id),
    type        VARCHAR(40) NOT NULL,   -- CARD_CREATED, CARD_MOVED, COMMENT_ADDED, MEMBER_JOINED...
    payload     JSONB       NOT NULL DEFAULT '{}'::jsonb,  -- ex: {"from":"To Do","to":"Doing","cardTitle":"..."}
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_activities_board ON activities(board_id, id DESC);
CREATE INDEX idx_activities_card  ON activities(card_id, id DESC) WHERE card_id IS NOT NULL;

CREATE TABLE notifications (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id     UUID        NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type        VARCHAR(40) NOT NULL,   -- MENTIONED, ASSIGNED, INVITED...
    payload     JSONB       NOT NULL DEFAULT '{}'::jsonb,
    read_at     TIMESTAMPTZ,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Contador do sininho: "quantas não lidas?"
CREATE INDEX idx_notifications_unread ON notifications(user_id, id DESC) WHERE read_at IS NULL;
