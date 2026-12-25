# DevBoard: frontend

Kanban colaborativo em tempo real, no estilo Trello, feito como **projeto de portfólio**.
O desenvolvedor implementa o projeto para aprender: explique o porquê das decisões, não só o código.

**Responda sempre em português do Brasil.** Nomes de arquivos, classes, métodos e variáveis ficam em inglês. Textos exibidos na tela ficam em português.

## Stack

- Angular (versão atual do projeto, veja `package.json`), standalone components, Signals
- Angular Material + CDK (Drag & Drop)
- RxJS para fluxos assíncronos (HTTP, WebSocket); Signals para estado
- `@stomp/rx-stomp` para tempo real (a partir da etapa 4)
- Backend: Spring Boot em `../backend`, servido em `http://localhost:8080`

## Comandos

```bash
npm start                       # ng serve com proxy: /api → localhost:8080
npx ng build                    # build de produção
npx ng test --watch=false       # testes unitários (runner configurado no projeto)
npx ng generate component features/boards/board-list
```

- App em http://localhost:4200
- O backend precisa estar rodando (`./mvnw spring-boot:run` em `../backend`) para as chamadas `/api` funcionarem
- O proxy está em `proxy.conf.json`. Mudou o `angular.json` ou o proxy? Reinicie o `ng serve`

## Documentação do projeto (fora de `frontend/`)

Leia o documento relevante antes de implementar uma funcionalidade:

- `../docs/roadmap/ROADMAP.md`: etapas, checklists e critério de "pronto" de cada uma
- `../docs/diagramas/`: jornada do usuário (02), login (03), mover card em tempo real (04), convite (06), upload (07)
- `../backend/CLAUDE.md`: regras da API (status de erro, permissões, formato dos eventos)
- Contrato da API: os `record` DTOs e controllers em `../backend/src/main/java/`, e o Swagger em http://localhost:8080/swagger-ui.html

## Estrutura de pastas

```
src/app/
├── core/                    singletons usados no app inteiro
│   ├── auth/                AuthService, authGuard, authInterceptor, tela de callback
│   ├── api/                 serviços HTTP e modelos (interfaces dos DTOs)
│   ├── realtime/            RealtimeService (STOMP)
│   └── layout/              toolbar, shell
├── features/                uma pasta por tela/funcionalidade
│   ├── login/
│   ├── boards/              lista "Meus quadros"
│   ├── board/               quadro aberto: colunas, cards, BoardStore
│   ├── card-detail/         modal do card: descrição, comentários, anexos, histórico
│   ├── members/             painel de membros e convites
│   └── invite/              página /invite/:token
└── shared/                  componentes de UI reutilizáveis, pipes, diretivas
```

- `features/` não importa de outra feature. O que for compartilhado sobe para `shared/` ou `core/`.
- Siga o padrão de nomes de arquivo que o Angular CLI do projeto gera.

## Regras de código Angular

1. **Standalone components.** Nada de `NgModule`.
2. **`inject()`** para injeção de dependência, em vez de parâmetros no construtor.
3. **`ChangeDetectionStrategy.OnPush`** em todos os componentes.
4. **Signals para estado:** `signal`, `computed`, `effect` (com moderação). Para converter Observables, use `toSignal`. Evite `subscribe` manual em componente; quando for inevitável, use `takeUntilDestroyed()`.
5. **API de componentes com funções:** `input()`, `input.required()`, `output()`, `model()`, em vez de `@Input`/`@Output`.
6. **Controle de fluxo novo no template:** `@if`, `@for` (sempre com `track`), `@switch`, `@defer`. Nada de `*ngIf`/`*ngFor`.
7. **Componentes não chamam `HttpClient`.** Toda chamada HTTP fica num serviço em `core/api/`.
8. **Tipagem estrita, sem `any`.** Cada DTO do backend tem uma `interface` correspondente em `core/api/models/`, com os mesmos nomes de campo.
9. **Componentes de tela vs. de apresentação:** a página (smart) fala com store e serviços; os componentes filhos (dumb) só recebem `input()` e emitem `output()`.
10. **Formulários reativos** (`FormBuilder` tipado) com validação espelhando o backend (tamanhos máximos e campos obrigatórios).

## Estado e tempo real

- O quadro aberto vive no **`BoardStore`** (serviço com Signals, fornecido no componente da rota do quadro). Componentes leem do store; só o store altera o estado.
- **Atualização otimista:** ao mover ou editar, altere o estado na hora, chame a API e **desfaça** se ela recusar.
  - `403`: desfaz e avisa "Você não tem permissão para isso"
  - `409`: desfaz, avisa que alguém alterou antes, e recarrega o quadro
- O frontend **não calcula a posição final** do card: envia entre quais cards ele ficou (`beforeCardId`/`afterCardId`) e usa a posição devolvida pelo backend.
- **Eventos do WebSocket** são aplicados no `BoardStore`. Eventos com o `clientMutationId` da própria aba são ignorados (já foram aplicados de forma otimista).
- Ao **reconectar** o WebSocket, recarregue o quadro inteiro: eventos podem ter sido perdidos durante a queda.
- Desconecte o WebSocket ao sair da tela do quadro.

## Erros e experiência

- Um interceptor HTTP trata `401` (tenta o refresh uma vez e, se falhar, vai para o login). Os outros erros sobem para quem chamou.
- O backend devolve erros como `ProblemDetail` (`title`, `detail`, `status`). Mostre o `detail` em um snackbar quando fizer sentido.
- Toda tela tem os quatro estados: **carregando** (skeleton), **vazio** (com chamada para ação), **erro** (com "tentar de novo") e **conteúdo**.
- Esconda ou desabilite ações que o papel do usuário não permite (VIEWER não vê "Novo card"). Isso é só experiência: quem garante a permissão é o backend.

## Segurança

- Nunca use `[innerHTML]` com texto do usuário sem sanitização. A descrição em Markdown passa por um renderizador que sanitiza (ex.: `ngx-markdown`).
- Não registre tokens em `console.log` nem os coloque em URLs além do callback do login.
- Prefira manter o access token em memória (Signal no `AuthService`). Se precisar persistir algo, documente o motivo.
- Nenhuma chave ou segredo no código do frontend: tudo que está aqui é público.

## Acessibilidade e responsividade

- Botões só com ícone têm `aria-label`.
- Foco visível e navegação por teclado (o modal do card fecha com `Esc`).
- Contraste mínimo WCAG AA, inclusive nas cores escolhidas para quadros e etiquetas.
- Layout funciona a partir de 360 px de largura; no celular, as colunas rolam na horizontal.

## Testes

- Serviços e store: testes unitários com `HttpTestingController` para as chamadas HTTP.
- Componentes: teste o comportamento visível (o que aparece, o que é emitido), não detalhes internos.
- Use o runner que o projeto já tem configurado; não troque de ferramenta sem o desenvolvedor pedir.
- E2E com Playwright entra na etapa 9.

## Git

- Conventional Commits com descrição em português: `feat(board): arrastar cards entre colunas`
- Prefixos: `feat`, `fix`, `test`, `refactor`, `style`, `docs`, `chore`, `ci`
- Uma branch por tarefa, com merge via Pull Request
- Não faça commit nem push sem o desenvolvedor pedir

## Situação atual

> Atualize esta seção ao concluir cada etapa do roadmap.

- [x] Etapa 0 (backend): API com health check, Flyway e Docker Compose
- [x] Etapa 0 (frontend): projeto criado, proxy para `/api`, tela mostrando "API online" (`HealthService` + `HealthStatus`, com testes)
- [x] Etapa 0 (frontend): Angular Material (tema azure) e layout base com toolbar (`core/layout/toolbar`)
- [x] Etapa 0 (frontend): `environment.ts` com a URL da API (`/api`; rever no deploy)
- [ ] Etapa 0 (restante): CI no GitHub Actions, deploy
- [ ] Etapa 1: login com GitHub, `AuthService`, interceptor e guard

## Quando perguntar

Termine o que foi pedido sem pedir confirmação a cada passo; efeitos colaterais pequenos vão no resumo final. Pergunte antes só se houver um risco que o desenvolvedor talvez não conheça (perder dados ou arquivos, mexer fora do pedido) ou uma escolha que mude o resultado. Commit e push continuam só quando pedidos.
