#!/usr/bin/env bash
# Creates a local kind cluster and deploys the dev overlay (databases included).
# Usage: POSTGRES_PASSWORD=... ./scripts/k8s-deploy-kind.sh
set -euo pipefail
CLUSTER="${CLUSTER:-skillfyme}"
NS="${NS:-skillfyme-dev}"
: "${POSTGRES_PASSWORD:?Set POSTGRES_PASSWORD}"

kind get clusters | grep -qx "$CLUSTER" || kind create cluster --name "$CLUSTER" --wait 120s
kubectl config use-context "kind-$CLUSTER"

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "$NS" create configmap mongo-init --from-file=mongo-init.js=scripts/mongo-init.js --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "$NS" create configmap postgres-init --from-file=init.sql=scripts/postgres-init.sql --dry-run=client -o yaml | kubectl apply -f -
./scripts/create-k8s-secrets.sh "$NS"

kubectl apply -k k8s/overlays/dev
kubectl -n "$NS" rollout status deployment --timeout=600s
kubectl get pods,svc,hpa -n "$NS"
