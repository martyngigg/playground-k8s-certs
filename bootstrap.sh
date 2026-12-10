#!/usr/bin/env bash
# Bootstrap the demo cluster Safe to re-run (idempotent).
set -euo pipefail

cd "$(dirname "$0")"

for cmd in kubectl mkcert; do
  command -v "$cmd" >/dev/null || { echo "missing required command: $cmd" >&2; exit 1; }
done

echo "==> 1. Browser-facing certificate (mkcert)"

if [ -f localhost.pem ] && [ -f localhost-key.pem ]; then
  echo "localhost cert already exists — skipping regeneration"
else
  mkcert localhost
fi

if kubectl -n kube-system get secret gw-cert >/dev/null 2>&1; then
  echo "gw-cert secret already exists — skipping"
else
  kubectl -n kube-system create secret tls gw-cert \
    --cert=localhost.pem --key=localhost-key.pem
fi

echo "==> 2. Install cluster CRDs + controllers"
# trust-manager is vendored as a plain manifest, so plain -k works (no --enable-helm).
kubectl apply -k components/0-crds
kubectl -n cert-manager rollout status deploy/cert-manager deploy/trust-manager --timeout=2m

echo "==> 3. Install in-cluster certificate authority"
kubectl apply -k components/1-incluster-ca
kubectl -n cert-manager wait --for=condition=Ready certificates/cluster-ca --timeout=2m

echo "==> 4. Deploy the gateway and the apps"
kubectl apply -k components/2-gateway
kubectl apply -k components/3-apps

echo
echo "==> Done. Verify with: curl https://localhost:50443/"
