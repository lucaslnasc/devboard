# DevBoard: fluxos do sistema

## 1. Arquitetura geral

```mermaid
flowchart LR
    U(["👤 Usuário<br/>(navegador)"])

    subgraph FE["Frontend · Angular"]
        direction TB
        UI["Componentes<br/>Board · Column · Card"]
        ST["Estado com Signals<br/>(BoardStore)"]
        HTTP["HttpClient<br/>+ JWT Interceptor"]
        WS["Cliente STOMP<br/>(WebSocket)"]
        UI <--> ST
        ST --> HTTP
        WS --> ST
    end

    subgraph BE["Backend · Spring Boot"]
        direction TB
        SEC["Spring Security<br/>OAuth2 Login + JWT"]
        API["REST Controllers<br/>/api/boards, /cards..."]
        SVC["Services<br/>regras de negócio"]
        PERM["BoardPermissionService<br/>OWNER · EDITOR · VIEWER"]
        AUD["ActivityService<br/>(audit log)"]
        BRK["STOMP Broker<br/>/topic/boards/{id}"]
        SEC --> API --> SVC
        SVC --> PERM
        SVC --> AUD
        SVC --> BRK
    end

    DB[("PostgreSQL<br/>+ Flyway")]
    S3[("MinIO / S3<br/>anexos")]
    GH["GitHub<br/>OAuth2"]

    U --> UI
    HTTP -- "REST (JSON)" --> SEC
    BRK -- "eventos em tempo real" --> WS
    SVC --> DB
    SVC -- "URL pré-assinada" --> S3
    UI -. "upload direto" .-> S3
    SEC <-- "login" --> GH
```

## 2. Jornada do usuário

```mermaid
flowchart TD
    A([Acessa o DevBoard]) --> B{Está logado?}
    B -- Não --> C[Tela de login]
    C --> D[Entrar com GitHub]
    D --> E[Lista de quadros]
    B -- Sim --> E

    E --> F{O que fazer?}
    F -- Criar quadro --> G[Novo quadro<br/>usuário vira OWNER]
    F -- Abrir quadro --> H
    F -- Aceitar convite --> I[Entra como<br/>EDITOR ou VIEWER]
    G --> H
    I --> H

    H[Quadro aberto<br/>conecta no WebSocket] --> J{Ação no quadro}

    J -- "Criar / renomear / mover coluna" --> K[Gerenciar colunas]
    J -- "Criar card" --> L[Novo card na coluna]
    J -- "Arrastar card" --> M[Mover card<br/>drag & drop]
    J -- "Abrir card" --> N[Detalhe do card]
    J -- "Configurações" --> O[Membros e papéis<br/>só OWNER]

    N --> N1[Editar título e descrição]
    N --> N2["Comentar e mencionar @usuario"]
    N --> N3[Anexar arquivo]
    N --> N4[Ver histórico de atividades]

    O --> O1[Convidar por e-mail]
    O --> O2[Alterar papel]
    O --> O3[Remover membro]

    K & L & M & N1 & N2 & N3 --> P[Salva no backend]
    P --> Q[Registra no audit log]
    Q --> R[Transmite evento para<br/>todos conectados no quadro]
    R --> H
```

## 3. Login com GitHub (OAuth2 + JWT)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuário
    participant A as Angular
    participant S as Spring Boot
    participant G as GitHub
    participant DB as PostgreSQL

    U->>A: Clica em "Entrar com GitHub"
    A->>S: GET /oauth2/authorization/github
    S->>G: Redireciona para tela de autorização
    U->>G: Autoriza o app
    G->>S: Callback com "code"
    S->>G: Troca code por access token
    G-->>S: Dados do perfil (id, nome, avatar, e-mail)
    S->>DB: Busca usuário por githubId
    alt Primeiro acesso
        S->>DB: Cria usuário
    end
    S->>S: Gera JWT (access) + refresh token
    S-->>A: Redireciona para /auth/callback com o token
    A->>A: Guarda token e carrega /api/me
    Note over A,S: Toda requisição seguinte leva<br/>Authorization: Bearer <JWT>
```

## 4. Mover card em tempo real

```mermaid
sequenceDiagram
    autonumber
    actor U1 as Usuário A
    participant A1 as Angular (A)
    participant S as Spring Boot
    participant DB as PostgreSQL
    participant B as Broker STOMP
    participant A2 as Angular (B)
    actor U2 as Usuário B

    Note over A1,A2: Os dois estão inscritos em /topic/boards/42

    U1->>A1: Solta o card entre "X" (pos a0) e "Y" (pos a1)
    A1->>A1: Atualização otimista na tela<br/>calcula nova posição = a0V
    A1->>S: PATCH /api/cards/7/move<br/>{columnId: 3, position: "a0V", version: 5}
    S->>S: Valida JWT e papel (EDITOR ou OWNER)
    alt Sem permissão
        S-->>A1: 403 Forbidden
        A1->>A1: Desfaz movimento e mostra aviso
    else Versão desatualizada (outro usuário mexeu antes)
        S-->>A1: 409 Conflict
        A1->>S: Recarrega o quadro
    else OK
        S->>DB: UPDATE card (coluna, posição, version+1)
        S->>DB: INSERT activity "A moveu card 7 para Doing"
        S-->>A1: 200 OK (card atualizado)
        S->>B: Publica CARD_MOVED
        B-->>A1: Evento (ignorado: foi ele quem fez)
        B-->>A2: Evento CARD_MOVED
        A2->>A2: Atualiza o Signal do quadro
        A2-->>U2: Card aparece na nova coluna
    end
```

## 5. Regra de autorização por papel

```mermaid
flowchart TD
    R([Requisição chega na API]) --> T{JWT válido?}
    T -- Não --> E401[401 Unauthorized]
    T -- Sim --> M{Usuário é membro<br/>do quadro?}
    M -- Não --> E404["404 Not Found<br/>(não revela que o quadro existe)"]
    M -- Sim --> P{Qual o papel?}

    P -- VIEWER --> V{Ação é só leitura?}
    V -- Sim --> OK([Executa])
    V -- Não --> E403[403 Forbidden]

    P -- EDITOR --> ED{Ação mexe em<br/>membros ou apaga o quadro?}
    ED -- Não --> OK
    ED -- Sim --> E403

    P -- OWNER --> OK

    OK --> L[Registra no audit log]
    L --> W[Publica evento no WebSocket]
```

## 6. Convite de membro

```mermaid
flowchart TD
    C1[OWNER informa e-mail e papel] --> C2[Backend gera token único<br/>validade de 7 dias]
    C2 --> C3[Salva Invitation<br/>status PENDING]
    C3 --> C4[Envia e-mail com link /invite/token]
    C4 --> C5[Convidado clica no link]
    C5 --> C6{Token válido<br/>e não expirado?}
    C6 -- Não --> C7[Mostra convite expirado]
    C6 -- Sim --> C8[Login com GitHub<br/>se necessário]
    C8 --> C9[Cria BoardMember<br/>com o papel definido]
    C9 --> C10[Status ACCEPTED<br/>+ evento MEMBER_JOINED]
```

## 7. Upload de anexo (URL pré-assinada)

```mermaid
flowchart TD
    U1[Usuário escolhe arquivo] --> U2["Angular pede URL de upload<br/>POST /cards/{id}/attachments/upload-url"]
    U2 --> U3{Tipo e tamanho permitidos?<br/>até 10 MB}
    U3 -- Não --> U4[400 Bad Request]
    U3 -- Sim --> U5[Backend gera URL<br/>pré-assinada do MinIO]
    U5 --> U6[Angular envia o arquivo<br/>direto para o MinIO]
    U6 --> U7["Angular confirma<br/>POST /attachments/confirm"]
    U7 --> U8[Salva metadados no banco<br/>+ evento ATTACHMENT_ADDED]
```

