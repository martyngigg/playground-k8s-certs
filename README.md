# K8s Gateway API with in-cluster TLS

Deploy a simple whoami service using cert-manager for in-cluster TLS.

TLS is used on every hop, and the Gateway verifies the backend certificate via
`BackendTLSPolicy`, but this is one-way (server) authentication, not mTLS: no
client certificate is presented by the gateway to the backend.

## Prerequisites

- `mkcert`: Generate a host CA and certificates
- `nss`: To install CA into Firefox truststore (if not already done)
- A running K8s cluster with Gateway API enabled.
- `cmctl`: Cert-manager CLI tool

## Cert-manager

Generate local CA exernal to Kubernetes cluster to mimic real CA:

```sh
mkcert -install
```

Restart Firefox.

Generate `localhost` certificate and create kubernetes secret:

```sh
mkcert localhost
kubectl create secret tls gw-cert --cert=localhost.pem --key=localhost-key.pem -n kube-system
```

Install `cert-manager`:

```sh
>kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.21.3/cert-manager.yaml
>kubectl get pods --namespace cert-manager
>cmctl check api --wait=2m
```

Generate a root CA key and cert:

```sh
>openssl genrsa -out ca.key 4096
>openssl req -x509 -new -nodes -key ca.key -sha256 -days 3650 \
          -subj "/CN=cluster-ca" \
          -addext "basicConstraints=critical,CA:TRUE" \
          -out ca.crt
```

Deploy issuer:

```sh
>kubectl apply -k components/cert-manager
```

Create ConfigMap containing CA trust bundle for BackendTLSPolicy to verify trust chain.

```sh
>kubectl create configmap cluster-ca-trust-bundle \
           --from-file=ca.crt=ca.crt \
           -n demo \
           --dry-run=client -o yaml | kubectl apply -f -
```

Create app namespace and deploy:

```sh
>kubectl create namespace demo
>kubectl apply -k components/gateway
>kubectl apply -k components/whoami
```
