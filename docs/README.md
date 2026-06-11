# Umami — Web Analytics

Self-hosted, privacy-focused web analytics. Tracks page views, sessions, and custom events for homelab apps.

## Access

| | |
|---|---|
| Tailnet URL | https://umami.stoat-perch.ts.net (tailnet-private, NO Funnel) |
| In-cluster URL | http://umami.homelab.svc.cluster.local:3000 |
| Port-forward (Mac) | `kubectl port-forward svc/umami 3000:3000 -n homelab` then http://localhost:3000 |
| Login | admin / admin |

## Database

| | |
|---|---|
| Host (in-cluster) | shared-postgres.homelab.svc.cluster.local:5432 |
| Database name | umami |
| DB user | umami |
| Credentials | umami-secret → DATABASE_URL (in homelab namespace) |

Connect interactively:
```bash
kubectl exec -it -n homelab shared-postgres-0 -- psql -U umami -d umami
```

Or from the Mac (port-forward Postgres first):
```bash
kubectl port-forward svc/shared-postgres 5432:5432 -n homelab
# Connect to localhost:5432 with user=umami, db=umami
```

## Tracked websites

| Name | Domain | Website ID |
|---|---|---|
| seeni-photos | seeni-photos.stoat-perch.ts.net | 72cd9142-19dc-4814-bcb7-e72fc19d0c29 |

Tracking script tag (use tailnet URL for injection into public sites):
```html
<script defer src="https://umami.stoat-perch.ts.net/script.js" data-website-id="72cd9142-19dc-4814-bcb7-e72fc19d0c29"></script>
```

## Source code

| | |
|---|---|
| Upstream | https://umami.is |
| Docker image | `ghcr.io/umami-software/umami:postgresql-latest` |
| Image pull | `imagePullPolicy: IfNotPresent` (pulled from GHCR, NOT local build) |
| Migrations | Prisma — runs automatically on container startup |
