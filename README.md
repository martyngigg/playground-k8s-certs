# K8s Gateway API with TLS

Deploy a simple whoami service. Mainly used for learning how TLS/mTLS works in K8s clusters.

## Prerequisites

- `mkcert`: Generate a local CA and certificates
- `nss`: To install CA into Firefox truststore
- A running K8s cluster with Gateway API enabled.

Generate local CA:

```sh
mkcert -install
```

Restart Firefox.

Generate `localhost` certificate:

```shell
mkcert localhost
```

Create Kubernetes secret:

```sh
kubectl create secret tls --cert=path/to/cert/file --key=path/to/key/file  -n demo
```

## Deploy

```sh
kubectl apply -f manifests/*.yaml
```
