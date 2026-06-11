#!/usr/bin/env bash
# deploy.sh — idempotent deploy for umami (web analytics)
# Usage: ./deploy.sh
# Safe to re-run; existing resources are patched, not replaced.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── 1. Load .env ─────────────────────────────────────────────────────────────
ENV_FILE="$SCRIPT_DIR/.env"
if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: .env not found."
  echo "       Copy .env.example to .env and fill in real values, then re-run."
  echo "         cp .env.example .env && \$EDITOR .env"
  exit 1
fi
# shellcheck disable=SC1090
set -a; source "$ENV_FILE"; set +a

# ── 2. Prereq checks ─────────────────────────────────────────────────────────
if ! command -v kubectl &>/dev/null; then
  echo "ERROR: kubectl not found in PATH."
  exit 1
fi
if ! command -v envsubst &>/dev/null; then
  echo "ERROR: envsubst not found. Install via: brew install gettext"
  exit 1
fi
if ! kubectl cluster-info &>/dev/null; then
  echo "ERROR: Cannot reach the Kubernetes cluster. Is OrbStack running?"
  exit 1
fi

# ── 3. Ensure namespace exists ───────────────────────────────────────────────
HOMELAB_NAMESPACE="${HOMELAB_NAMESPACE:-homelab}"
if ! kubectl get namespace "$HOMELAB_NAMESPACE" &>/dev/null; then
  echo "Namespace '$HOMELAB_NAMESPACE' not found — creating it."
  kubectl create namespace "$HOMELAB_NAMESPACE"
else
  echo "Namespace '$HOMELAB_NAMESPACE' already exists."
fi

# ── 4. Provision umami DB + user in shared-postgres (idempotent) ─────────────
# Pattern mirrors chores/reminders: one DB + user per app, all inside the
# shared-postgres StatefulSet. Each app owns its own database.
echo "Provisioning umami database + user in shared-postgres (idempotent)..."
kubectl exec -n "$HOMELAB_NAMESPACE" shared-postgres-0 -- \
  psql -U postgres -c "
    DO \$\$
    BEGIN
      IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '${UMAMI_DB_USER}') THEN
        CREATE USER ${UMAMI_DB_USER} WITH PASSWORD '${UMAMI_DB_PASSWORD}';
        RAISE NOTICE 'Created user ${UMAMI_DB_USER}';
      ELSE
        ALTER USER ${UMAMI_DB_USER} WITH PASSWORD '${UMAMI_DB_PASSWORD}';
        RAISE NOTICE 'Updated password for existing user ${UMAMI_DB_USER}';
      END IF;
    END
    \$\$;
  " 2>&1
kubectl exec -n "$HOMELAB_NAMESPACE" shared-postgres-0 -- \
  psql -U postgres -c "
    SELECT 'already exists' WHERE EXISTS (SELECT FROM pg_database WHERE datname = '${UMAMI_DB_NAME}')
    UNION ALL
    SELECT 'created' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '${UMAMI_DB_NAME}');
  " 2>&1
# Create database if it doesn't exist (no DO block for CREATE DATABASE)
kubectl exec -n "$HOMELAB_NAMESPACE" shared-postgres-0 -- \
  psql -U postgres -tc "SELECT 1 FROM pg_database WHERE datname = '${UMAMI_DB_NAME}'" | grep -q 1 || \
  kubectl exec -n "$HOMELAB_NAMESPACE" shared-postgres-0 -- \
    psql -U postgres -c "CREATE DATABASE ${UMAMI_DB_NAME} OWNER ${UMAMI_DB_USER};"
kubectl exec -n "$HOMELAB_NAMESPACE" shared-postgres-0 -- \
  psql -U postgres -c "GRANT ALL PRIVILEGES ON DATABASE ${UMAMI_DB_NAME} TO ${UMAMI_DB_USER};" 2>&1
echo "DB provisioning done."

# ── 5. Create / update umami-secret ──────────────────────────────────────────
# Stores the full DATABASE_URL (with password) and APP_SECRET.
# Per homelab pattern: dry-run + apply for idempotent upsert.
echo "Ensuring umami-secret..."
DATABASE_URL="postgresql://${UMAMI_DB_USER}:${UMAMI_DB_PASSWORD}@shared-postgres.${HOMELAB_NAMESPACE}.svc.cluster.local:5432/${UMAMI_DB_NAME}"
kubectl -n "$HOMELAB_NAMESPACE" create secret generic umami-secret \
  --from-literal=DATABASE_URL="${DATABASE_URL}" \
  --from-literal=APP_SECRET="${UMAMI_APP_SECRET}" \
  --dry-run=client -o yaml | kubectl apply -f -
echo "umami-secret applied."

# ── 6. Apply k8s manifests via scoped envsubst ───────────────────────────────
# Scoped to HOMELAB_NAMESPACE only — avoids clobbering ${} vars in other tools.
K8S_DIR="$SCRIPT_DIR/k8s"
echo "Applying k8s manifests (envsubst → kubectl apply)..."
for f in "$K8S_DIR"/10-deployment.yaml "$K8S_DIR"/20-service.yaml "$K8S_DIR"/30-ingress.yaml; do
  echo "  → $f"
  envsubst '${HOMELAB_NAMESPACE}' < "$f" | kubectl apply -f -
done

# ── 7. Wait for rollout ───────────────────────────────────────────────────────
echo "Waiting for umami rollout (Prisma migrations run on first start — allow up to 3m)..."
kubectl -n "$HOMELAB_NAMESPACE" rollout status deployment/umami --timeout=3m

# ── 8. Done ───────────────────────────────────────────────────────────────────
echo ""
echo "✓ umami deployed successfully."
echo ""
echo "  Access (on Tailnet):    https://umami.stoat-perch.ts.net"
echo "  In-cluster URL:         http://umami.${HOMELAB_NAMESPACE}.svc.cluster.local:3000"
echo "  Default login:          admin / umami"
echo ""
echo "  IMPORTANT: Change the admin password to 'admin' via"
echo "  Settings → Profile → Change password"
echo ""
echo "  Check migration logs:   kubectl -n ${HOMELAB_NAMESPACE} logs deploy/umami | head -40"
