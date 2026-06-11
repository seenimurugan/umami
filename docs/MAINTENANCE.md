# Umami — Maintenance

## Credentials

| Secret name | Key | Value |
|---|---|---|
| umami-secret | DATABASE_URL | postgresql://umami:<pwd>@shared-postgres.homelab.svc.cluster.local:5432/umami |
| umami-secret | APP_SECRET | random 32-byte base64 string |

Passwords are in the `.env` file on the deploying Mac (NOT committed — gitignored).

## Change admin password

Umami enforces a minimum password length of 8 characters via its UI and API. The homelab convention (admin/admin, 5 chars) must be bypassed via direct DB update using pgcrypto:

```bash
# Generate bcrypt hash for the desired password
kubectl exec -n homelab shared-postgres-0 -- psql -U postgres -d umami -c \
  "SELECT crypt('your-new-password', gen_salt('bf', 10));"

# Update the hash (replace the $2a$... string with the hash from above)
kubectl exec -n homelab shared-postgres-0 -- psql -U postgres -d umami -c \
  "UPDATE public.user SET password = '\$2a\$10\$...' WHERE username = 'admin';"
```

## Upgrade Umami version

Umami uses `postgresql-latest` tag. To upgrade:
1. `docker pull ghcr.io/umami-software/umami:postgresql-latest`
2. Restart the pod: `kubectl -n homelab rollout restart deployment/umami`
3. Watch logs to confirm Prisma migrations applied: `kubectl -n homelab logs -f deploy/umami`

## DB maintenance

```bash
# Connect to umami DB
kubectl exec -it -n homelab shared-postgres-0 -- psql -U umami -d umami

# Check table sizes
SELECT relname, pg_size_pretty(pg_total_relation_size(relid))
FROM pg_catalog.pg_statio_user_tables ORDER BY pg_total_relation_size(relid) DESC;

# Purge old events (Umami retains all data by default)
-- No built-in purge; use Umami's website Reset button or manual SQL
```

## Troubleshooting

### Pod not starting
Check logs: `kubectl -n homelab logs deploy/umami`
- If `DATABASE_URL` error: check umami-secret is correct
- If migration fails: check shared-postgres-0 is running

### Login fails
- If password forgotten: reset via direct DB update (see Change admin password above)
- If DATABASE_URL is wrong: `kubectl -n homelab describe secret umami-secret`
