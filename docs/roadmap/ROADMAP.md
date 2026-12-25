# DevBoard: roadmap de implementação

![Cronograma](cronograma.png)

**Premissa:** cerca de 10 a 15 horas por semana, trabalhando sozinho. Se tiver mais tempo, as etapas encolhem; se tiver menos, mantenha a ordem e estique os prazos.

**Regra de ouro:** toda etapa termina com algo **funcionando e no ar**. Um projeto pela metade com deploy vale mais que um projeto "quase pronto" só na sua máquina.

Cada etapa tem:
- **Backend / Frontend:** o que construir
- **Testes:** o mínimo para não acumular dívida
- **Pronto quando:** como saber que a etapa terminou

Os números entre parênteses, como (diagrama 04), apontam para os fluxos em `docs/diagramas/`.

---

## Etapa 0: Setup, CI e deploy vazio (semana 1)

O objetivo é ter o "esqueleto" no ar antes de escrever qualquer regra de negócio. Problemas de deploy aparecem cedo, quando ainda são baratos.

**Estrutura do repositório (monorepo)**
```
devboard/
├── backend/          Spring Boot
├── frontend/         Angular
├── docs/             diagramas, banco, roadmap
├── docker-compose.yml
└── .github/workflows/
```

**Backend**
- [ ] Projeto no [start.spring.io](https://start.spring.io) com Java 25 (LTS) e a versão estável atual do Spring Boot: Web, Security, OAuth2 Client, Data JPA, Validation, Flyway, PostgreSQL, WebSocket, Actuator
- [ ] Migration `V1__schema_inicial.sql` em `src/main/resources/db/migration/`
- [ ] `spring.jpa.hibernate.ddl-auto=validate` e `spring.jpa.open-in-view=false`
- [ ] Perfis `dev` e `prod` com configuração vinda de variáveis de ambiente (nada de senha no código)
- [ ] Springdoc OpenAPI (Swagger em `/swagger-ui.html`)
- [ ] Tratamento global de erros com `@RestControllerAdvice` devolvendo `ProblemDetail` (RFC 9457)

**Frontend**
- [ ] `ng new frontend` com standalone components, SCSS e roteamento
- [ ] Angular Material (ou Tailwind, se preferir) e um layout base com toolbar
- [ ] `environment.ts` com a URL da API

**Infraestrutura**
- [ ] `docker-compose.yml` com PostgreSQL 16, MinIO e Mailpit (para ver os e-mails de convite no navegador)
- [ ] GitHub Actions: build e testes do backend (`./mvnw verify`) e do frontend (`ng build` + `ng test`) a cada push
- [ ] Deploy do backend (Render, Railway ou Fly.io), do banco (Neon ou Supabase) e do front (Vercel ou Netlify)

**Pronto quando:** abrir a URL pública do front mostra uma página que chama `GET /api/health` no backend publicado e exibe "API online".

---

## Etapa 1: Login com GitHub + JWT (semana 2)

Base de tudo: sem saber quem é o usuário, não existe permissão. (diagrama 03)

**Backend**
- [ ] Criar um OAuth App no GitHub (um para dev e outro para produção, com callbacks diferentes)
- [ ] `oauth2Login()` no Spring Security; no sucesso, criar ou atualizar o `User` pelo `github_id`
- [ ] Gerar JWT de acesso (15 min) e refresh token (7 dias, salvo como hash em `refresh_tokens`)
- [ ] Redirecionar para `{front}/auth/callback` levando o token
- [ ] API sem sessão (`STATELESS`) validando o JWT em cada requisição (`oauth2ResourceServer().jwt()`)
- [ ] Endpoints `GET /api/me`, `POST /api/auth/refresh` e `POST /api/auth/logout`
- [ ] CORS liberando só a origem do front

**Frontend**
- [ ] Tela de login com o botão "Entrar com GitHub"
- [ ] Rota `/auth/callback` que guarda o token e redireciona para os quadros
- [ ] `AuthService` com Signals (`currentUser`, `isLoggedIn`)
- [ ] Interceptor HTTP que adiciona `Authorization: Bearer` e, ao receber 401, tenta o refresh uma vez
- [ ] `authGuard` nas rotas privadas
- [ ] Toolbar com avatar, nome e botão de sair

**Testes**
- [ ] Teste de integração: `/api/me` sem token devolve 401 e com token válido devolve 200

**Pronto quando:** você faz login com o GitHub no site publicado e vê o seu avatar na toolbar.

---

## Etapa 2: Quadros, colunas e permissões (semana 3)

A peça mais importante desta etapa é o `BoardPermissionService`, que vai ser usado em todas as outras. (diagrama 05)

**Backend**
- [ ] `BoardPermissionService.require(boardId, userId, Action)`: responde 404 para quem não é membro e 403 para quem não tem o papel necessário
- [ ] Enum `Action` (`VIEW`, `EDIT_CONTENT`, `MANAGE_MEMBERS`, `DELETE_BOARD`) com o papel mínimo de cada ação, num lugar só
- [ ] CRUD de quadros: criar (quem cria vira OWNER), listar os meus, renomear, arquivar e apagar
- [ ] CRUD de colunas, com reordenação por `position`
- [ ] `GET /api/boards/{id}` devolvendo quadro, colunas e cards numa resposta só, para a tela carregar com uma requisição
- [ ] DTOs como `record` e mapeamento manual ou com MapStruct (nunca expor a entidade JPA)

**Frontend**
- [ ] Tela "Meus quadros" em grade, com botão "Novo quadro" e escolha de cor
- [ ] Tela do quadro com as colunas lado a lado e rolagem horizontal
- [ ] Criar, renomear e apagar coluna
- [ ] `BoardStore` com Signals: o estado do quadro aberto mora aqui, e os componentes só leem

**Testes**
- [ ] Testes unitários do `BoardPermissionService` cobrindo a tabela de papéis inteira
- [ ] Teste de integração com Testcontainers: um VIEWER tentando criar coluna recebe 403

**Pronto quando:** você cria um quadro com 3 colunas, recarrega a página e tudo continua lá.

---

## Etapa 3: Cards + drag and drop (semanas 4 e 5)

O coração do produto. Vale caprichar: é o que o recrutador vai testar primeiro. (diagrama 04)

**Backend**
- [ ] CRUD de cards (título obrigatório, descrição e prazo opcionais)
- [ ] Classe `FractionalIndex` com `between(a, b)`, portada da lib `fractional-indexing`, coberta por testes
- [ ] `PATCH /api/cards/{id}/move` recebendo `{ columnId, beforeCardId, afterCardId, version }`. O backend calcula a posição; o front só diz entre quem o card ficou
- [ ] `OptimisticLockException` vira 409 Conflict
- [ ] Violação de `uq_card_position` (duas pessoas soltando no mesmo lugar) gera uma nova chave e tenta de novo
- [ ] Arquivar card

**Frontend**
- [ ] `cdkDropListGroup` + `cdkDropList` por coluna + `cdkDrag` por card
- [ ] Atualização otimista: move na tela na hora e desfaz se o servidor recusar
- [ ] Criação rápida de card no rodapé da coluna (digita e aperta Enter)
- [ ] Indicador do limite WIP quando a coluna passa de `wip_limit`
- [ ] Toasts de erro para 403 e 409

**Testes**
- [ ] Testes unitários do `FractionalIndex`: entre dois valores, no início, no fim, e 1000 inserções seguidas no mesmo ponto
- [ ] Teste de integração: mover com `version` antiga devolve 409

**Pronto quando:** você arrasta cards entre colunas, recarrega a página e a ordem continua a mesma.

### 🚩 Marco: MVP no ar
Neste ponto o projeto **já pode ir para o currículo**. Faça um README provisório com GIF e o link. Todo o resto é evolução.

---

## Etapa 4: Tempo real com WebSocket (semana 6)

O diferencial do projeto: duas abas abertas, mexe numa e a outra atualiza sozinha.

**Backend**
- [ ] STOMP com broker simples em `/topic` e endpoint `/ws`
- [ ] Autenticação no frame `CONNECT` (o JWT vai no header do STOMP, porque o navegador não manda `Authorization` no handshake)
- [ ] `ChannelInterceptor` que, no `SUBSCRIBE` em `/topic/boards/{id}`, confere se o usuário é membro. Sem isso, qualquer pessoa logada escuta qualquer quadro
- [ ] Publicar eventos (`CARD_CREATED`, `CARD_MOVED`, `COLUMN_RENAMED`...) com `@TransactionalEventListener(phase = AFTER_COMMIT)`. Assim nenhum evento sai se a transação falhar
- [ ] Cada evento leva `actorId` e um `clientMutationId` para o autor ignorar o próprio eco

**Frontend**
- [ ] `RealtimeService` com `@stomp/rx-stomp`: conecta ao abrir o quadro e desconecta ao sair
- [ ] Aplicar cada evento no `BoardStore`
- [ ] Ao reconectar, recarregar o quadro inteiro (eventos perdidos durante a queda)
- [ ] Indicador discreto de "conectado / reconectando"

**Testes**
- [ ] Teste de integração com cliente STOMP: um não membro tenta se inscrever e é recusado

**Pronto quando:** com duas janelas abertas (uma delas anônima, com outro usuário), mover um card numa aparece na outra em menos de 1 segundo.

---

## Etapa 5: Membros e convites (semana 7)

(diagrama 06)

**Backend**
- [ ] `POST /api/boards/{id}/invitations` (só OWNER): gera token aleatório, salva o hash e envia o e-mail
- [ ] E-mail com Spring Mail: Mailpit em dev; em produção, um serviço com plano gratuito (Resend, Brevo...)
- [ ] `GET /api/invitations/{token}` (mostra quadro e quem convidou) e `POST .../accept`
- [ ] Alterar papel e remover membro; o OWNER não pode remover a si mesmo
- [ ] Job `@Scheduled` diário marcando convites vencidos como `EXPIRED`
- [ ] Evento `MEMBER_JOINED` / `MEMBER_REMOVED` no WebSocket. Quem foi removido é desconectado do quadro

**Frontend**
- [ ] Painel "Membros" com lista, papel editável e botão de convidar
- [ ] Página `/invite/:token` com "Você foi convidado para o quadro X" e botão de aceitar
- [ ] Esconder ou desabilitar botões de edição para VIEWER (o backend continua barrando; isso é só experiência)

**Testes**
- [ ] Convite vencido, convite já usado e convite de outro quadro são recusados

**Pronto quando:** você convida outra conta do GitHub, ela aceita pelo link do e-mail e passa a ver e editar o quadro.

---

## Etapa 6: Detalhe do card (semana 8)

**Backend**
- [ ] Responsáveis (`card_assignees`) e etiquetas (`labels` + `card_labels`)
- [ ] Comentários: criar, editar (só o autor) e apagar com soft delete
- [ ] Menções: extrair `@username` do texto, conferir se é membro do quadro e gravar em `comment_mentions`
- [ ] `ActivityService.record(...)` chamado nos services de card, coluna, comentário e membro
- [ ] `GET /api/boards/{id}/activities?before={id}` com paginação por cursor

**Frontend**
- [ ] Modal do card (rota `/boards/:id/cards/:cardId`, para o link poder ser compartilhado)
- [ ] Descrição em Markdown com preview (`ngx-markdown`)
- [ ] Seletor de responsáveis e etiquetas
- [ ] Lista de comentários com autocomplete de `@`
- [ ] Aba "Histórico" com rolagem infinita
- [ ] Ícones na miniatura do card: prazo, número de comentários, avatares dos responsáveis

**Pronto quando:** você comenta "@fulano dá uma olhada" e o histórico mostra a ação com data e autor.

---

## Etapa 7: Anexos (semana 9)

(diagrama 07)

**Backend**
- [ ] AWS SDK v2 apontando para o MinIO em dev e para o Cloudflare R2 (compatível com S3 e com plano gratuito) em produção, trocando só a configuração
- [ ] `POST .../attachments/upload-url`: valida tipo e tamanho, cria o registro `PENDING` e devolve a URL pré-assinada (expira em 5 min)
- [ ] `POST .../attachments/{id}/confirm`: confere no storage que o arquivo existe e muda para `UPLOADED`
- [ ] Download também por URL pré-assinada (o bucket nunca fica público)
- [ ] Job que apaga anexos `PENDING` com mais de 1 hora

**Frontend**
- [ ] Área de arrastar e soltar arquivo no modal do card
- [ ] Barra de progresso (`HttpClient` com `reportProgress`)
- [ ] Miniatura para imagens e ícone para os outros tipos

**Pronto quando:** você anexa uma imagem, outro usuário vê o anexo aparecer em tempo real e consegue baixar.

---

## Etapa 8: Notificações e polimento (semana 10)

**Backend**
- [ ] Criar `notifications` ao ser mencionado, atribuído a um card ou convidado
- [ ] Fila pessoal no WebSocket (`/user/queue/notifications`)
- [ ] `GET /api/notifications` e `POST /api/notifications/read-all`

**Frontend**
- [ ] Sininho com contador e lista; clicar leva ao card
- [ ] Estados vazios ("Nenhum quadro ainda. Crie o primeiro!"), skeletons de carregamento e páginas de erro
- [ ] Layout responsivo: no celular, uma coluna por vez com rolagem lateral
- [ ] Atalhos de teclado (`n` para novo card, `Esc` para fechar o modal)
- [ ] Acessibilidade: foco visível, `aria-label` nos botões de ícone e contraste
- [ ] (Opcional) Tema escuro

**Pronto quando:** você navega pelo app inteiro no celular sem nada quebrado e é avisado quando alguém te menciona.

---

## Etapa 9: Testes E2E, README e deploy final (semanas 11 e 12)

O que transforma "um projeto" em "um projeto de portfólio".

**Qualidade**
- [ ] Testes E2E com Playwright para os 3 fluxos principais: login, criar quadro e card, mover card
- [ ] Teste E2E de tempo real: dois navegadores, um move e o outro vê
- [ ] JaCoCo no backend; mire em mais de 70% nos services (não precisa de 100%)
- [ ] Rodar os E2E no GitHub Actions

**Vitrine**
- [ ] **Conta de demonstração:** um quadro de exemplo já preenchido. Opcional: botão "Entrar como visitante" para quem não quer usar o GitHub
- [ ] README na raiz com:
  - GIF de 15 segundos mostrando duas janelas sincronizando
  - Link do app no ar e do Swagger
  - Stack e diagrama de arquitetura
  - Como rodar localmente com `docker compose up`
  - Seção "Decisões técnicas" (copie do `docs/banco/README.md`)
  - Badges do CI e da cobertura
- [ ] 3 ou 4 ADRs curtos em `docs/adr/` (por que fractional indexing, por que STOMP, por que URL pré-assinada)
- [ ] Rate limit básico nos endpoints de convite e upload
- [ ] Logs em JSON e health check do Actuator no provedor de deploy

**Pronto quando:** alguém que nunca viu o projeto abre o README, entende o que é em 30 segundos e consegue testar sem pedir ajuda.

---

## Como trabalhar no dia a dia

- **Uma branch por tarefa** (`feat/drag-and-drop`, `fix/refresh-token`) e um Pull Request para você mesmo. O histórico de PRs mostra organização.
- **Conventional Commits:** `feat:`, `fix:`, `test:`, `docs:`, `refactor:`.
- **Issues no GitHub** com os checkboxes deste roadmap, num GitHub Project em formato Kanban. Usar um Kanban para construir um Kanban é um bom detalhe para comentar em entrevista.
- **Atualize o deploy ao fim de cada etapa**, não só no final.

## Se o tempo apertar, corte nesta ordem

1. Tema escuro e atalhos de teclado
2. Etiquetas (labels)
3. Notificações (mantenha só as menções no histórico)
4. Anexos

**Não corte:** tempo real, permissões, testes de integração e README. São eles que diferenciam este projeto de um "CRUD de tarefas".

## Atenção aos planos gratuitos

- Alguns provedores **desligam o backend depois de alguns minutos sem acesso**. A primeira requisição pode levar de 30 a 60 segundos. Avise isso no README ou use um serviço de ping.
- Confira se o provedor escolhido **aceita WebSocket** no plano gratuito antes de fazer o deploy da etapa 4.
- Bancos gratuitos costumam ter limite de armazenamento e podem pausar sem uso; consulte as condições atuais de cada um.
