# K8s Gateway API with in-cluster TLS

A `whoami` service exposed through a Gateway API `Gateway`, with TLS issued by an
in-cluster cert-manager CA.

TLS is used on every hop, and the Gateway verifies the backend certificate via
`BackendTLSPolicy`. This is one-way (server) authentication, **not** mTLS: the
gateway presents no client certificate to the backend.

```
browser ──HTTPS (gw-cert)──▶ Gateway ──HTTPS (whoami-tls)──▶ whoami pod
                                  └─ verifies cert against
                                     BackendTLSPolicy + cluster-ca-trust-bundle
```

## Layout

| Path                              | Contents                                                                |
| --------------------------------- | ----------------------------------------------------------------------- |
| `components/gateway/`             | Shared `Gateway` (`public`) with HTTP `8000` and HTTPS `8443` listeners |
| `components/whoami/`              | Deployment, Service, HTTPRoute, BackendTLSPolicy, Certificate           |
| `components/cert-manager/`        | ClusterIssuer backed by the root CA below                               |
| `kube-system/traefik-config.yaml` | Helm values enabling the Gateway API provider in k3s Traefik            |

## Prerequisites

- A k3s cluster with Gateway API enabled (Traefik bundled).
- `kubectl`, `kustomize` (bundled as `kubectl apply -k`).
- `mkcert` — generates the browser-facing CA and the `localhost` cert.
- `openssl` — generates the cluster CA.
- `cmctl` — cert-manager CLI, used to confirm the API is up.
- `nss` tools — only if you want the mkcert CA in Firefox's truststore.

## Setup

### 1. Browser-facing certificate

The Gateway terminates external TLS with the mkcert `localhost` cert.

```sh
mkcert -install          # adds mkcert's own CA to the system truststore
# Restart Firefox if you rely on its own truststore.

mkcert localhost
kubectl create secret tls gw-cert \
  --cert=localhost.pem --key=localhost-key.pem -n kube-system
```

> `*.pem`, `*.key` and `*.crt` are gitignored — regenerate these locally.

### 2. Install cert-manager

```sh
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.21.3/cert-manager.yaml
kubectl get pods -n cert-manager
cmctl check api --wait=2m
```

### 3. Create the cluster CA

To keep things simple we generate a CA key and certificate externally.
It is [possible](https://cert-manager.io/docs/configuration/ca/#deployment)
to use the `SelfSigned` issuer to bootstrap a root certificate but this is
not implemented yet.

```sh
openssl genrsa -out ca.key 4096
openssl req -x509 -new -nodes -key ca.key -sha256 -days 3650 \
  -subj "/CN=cluster-ca" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -out ca.crt
```

### 4. Make the CA available to cert-manager

The `ca-issuer` ClusterIssuer reads this secret, so it must exist first.

```sh
kubectl create secret tls ca-key-pair \
  --cert=ca.crt --key=ca.key -n cert-manager
kubectl apply -k components/cert-manager
kubectl get clusterissuer ca-issuer    # Ready=True
```

### 5. Publish the trust bundle

The `BackendTLSPolicy` validates the backend chain against this ConfigMap.

```sh
kubectl create namespace demo
kubectl create configmap cluster-ca-trust-bundle \
  --from-file=ca.crt=ca.crt -n demo \
  --dry-run=client -o yaml | kubectl apply -f -
```

### 6. Deploy the gateway and the app

```sh
kubectl apply -k components/gateway
kubectl apply -k components/whoami
```

## Verify

```sh
kubectl get gateway public -n kube-system          # PROGRAMMED=True
kubectl get httproute whoami -n demo               # Accepted, Attached
kubectl get certificate whoami-tls -n demo         # Ready=True
kubectl -n demo get secret whoami-tls \
  -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -text | grep -A1 'Alternative'

# End-to-end (on host where mkcert was run and assuming the Lima VM with 50443 (host) -> 443 (guest))
curl https://localhost:50443/
```

## Troubleshooting

| Symptom                              | Check                                                                                                                                           |
| ------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| 500 from the Gateway, empty pod logs | Port mismatch between the pod's `--port` and the Service/HTTPRoute `targetPort`. `kubectl -n demo logs deploy/whoami` prints the port it bound. |
| TLS handshake error in Traefik       | Certificate SAN vs. `BackendTLSPolicy` `validation.hostname`, or a missing/expired `cluster-ca-trust-bundle`.                                   |
| Certificate stuck `NotReady`         | `ca-key-pair` secret missing in `cert-manager`, or `ca-issuer` not `Ready`.                                                                     |
| HTTPRoute never attaches             | `parentRefs` name/namespace/`sectionName` must match the Gateway listener.                                                                      |

Traefik's log is where backend failures surface:

```sh
kubectl -n kube-system logs -l app.kubernetes.io/name=traefik --tail=100 | grep -i whoami
```
