# Umami — Architecture

## Deployment diagram

```
Tailnet devices
      │
      │  HTTPS (Tailscale Ingress — NO Funnel, tailnet-private)
      ▼
┌─────────────────────────┐
│  Tailscale Ingress      │  umami.stoat-perch.ts.net
│  (ts-umami pod)         │
└────────────┬────────────┘
             │  HTTP inside cluster
             ▼
┌────────────────────────────────────────────────────────┐
│  Namespace: homelab                                    │
│                                                        │
│  ┌──────────────────────────┐                          │
│  │  umami Deployment        │  ClusterIP :3000         │
│  │  (Next.js, port 3000)    │                          │
│  └──────────────┬───────────┘                          │
│                 │  TCP 5432 (Prisma/pg driver)         │
│                 ▼                                       │
│  ┌──────────────────────────┐                          │
│  │  shared-postgres-0       │  ClusterIP headless      │
│  │  database: umami         │  :5432                   │
│  └──────────────────────────┘                          │
└────────────────────────────────────────────────────────┘
```

## Components

| Component | Image | Port | Pull policy |
|---|---|---|---|
| umami | `ghcr.io/umami-software/umami:postgresql-latest` | 3000 | IfNotPresent |
| shared-postgres | `postgres:17-alpine` | 5432 | IfNotPresent |

## Kubernetes resources

| Resource | Name | Namespace |
|---|---|---|
| Deployment | umami | homelab |
| Service (ClusterIP) | umami | homelab |
| Ingress (Tailscale, no Funnel) | umami | homelab |
| Secret | umami-secret | homelab |
| DB user/database | umami / umami | shared-postgres-0 |

## Analytics injection wiring

Umami analytics are injected into the two public Funnel apps via `public-inject-proxy`. The
wiring is:

| App | Public hostname | Umami website-id env var | ConfigMap key |
|-----|----------------|--------------------------|---------------|
| immich-public-proxy | `seeni-photos.stoat-perch.ts.net` | `UMAMI_SEENI_PHOTOS_ID` | `public-inject-proxy/.env` |
| chores | `seeni-chores.stoat-perch.ts.net` | `UMAMI_SEENI_CHORES_ID` | `public-inject-proxy/.env` |

The `public-inject-proxy` deploy.sh reads these vars from `.env` and substitutes them
into the nginx ConfigMap via a scoped envsubst. To change or rotate a website-id: update
the value in `public-inject-proxy/.env` and re-run `./deploy.sh`.

The analytics **collection** endpoint (`/_umami/api/send`) is reachable on each public
domain via `public-inject-proxy`. The **dashboard** at `umami.stoat-perch.ts.net` is
tailnet-only — it is never Funnel'd and unreachable from the internet.

## Design decisions

- **Shared Postgres, not dedicated**: follows the established homelab pattern for small apps; Umami's schema is self-contained in its own database.
- **Prisma migrations**: Umami runs Prisma migrate on every startup; idempotent — safe to restart.
- **tailnet-private, no Funnel**: analytics dashboard must NOT be public; only tailnet devices can reach it.
- **imagePullPolicy: IfNotPresent**: Umami is a third-party GHCR image, not a locally built image — uses `IfNotPresent` (not `Never`).
- **Password minimum**: Umami enforces >=8-char passwords via UI/API. The 5-char homelab default (admin) must be set via direct bcrypt DB update using pgcrypto.
