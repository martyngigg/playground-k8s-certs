# K8s Gateway API with in-cluster TLS

A `whoami` service exposed through a Gateway API `Gateway`, with TLS issued by an
in-cluster cert-manager CA.

TLS is used on every hop, and the Gateway verifies the backend certificate via
`BackendTLSPolicy`. This is one-way (server) authentication, **not** mTLS: the
gateway presents no client certificate to the backend.

```
browser ──HTTPS (gw-cert)──▶ Gateway ──HTTPS (whoami-tls)──▶ whoami pod
                                  └─ verifies cert against
                                     BackendTLSPolicy + ca-trust-bundle ConfigMap
```

## Layout

The stages are applied in order, because kustomize has no dependency
ordering — resources referencing not-yet-installed CRDs would fail.

| Stage                        | Contents                                                                               |
| ---------------------------- | -------------------------------------------------------------------------------------- |
| `components/0-crds/`         | cert-manager CRDs + controllers (release manifest v1.21.3)                             |
| `components/1-cert-manager/` | trust-manager (helmChart) + bootstrap CA + `ca-issuer` ClusterIssuer                   |
| `components/2-gateway/`      | Shared `Gateway` (`public`) + Traefik HelmChartConfig                                  |
| `components/3-apps/`         | `demo` namespace, whoami Deployment, Service, HTTPRoute, BackendTLSPolicy, Certificate |

## Prerequisites

- A k3s cluster with Gateway API enabled (Traefik bundled).
- `kubectl`, `kustomize` (bundled as `kubectl apply -k`).
- `mkcert` — generates the browser-facing CA and the `localhost` cert.
- `cmctl` — cert-manager CLI, used to confirm the API is up.
- `nss` tools — only if you want the mkcert CA in Firefox's truststore.

Run `mkcert -install` to add mkcert's own CA to the system truststore. If
you use Firefox restart the browser to pick up the changes.

## Bootstrap

Run `./bootstrap.sh`.

## Verify

```sh
curl https://localhost:50443/
```
