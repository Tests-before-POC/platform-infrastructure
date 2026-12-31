#!/usr/bin/env bash
# Builds everything from this folder on an empty cluster and checks that the rules really work.
# Usage: trial.sh <kubectl context>. Refuses the permanent cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
CTX=$1; [ "$CTX" = kind-trial ] || { echo "Only for the kind-trial cluster"; exit 1; }
k() { kubectl --context "$CTX" "$@"; }
ok() { echo "OK   $*"; }
bad() { echo "::error::$*"; exit 1; }
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
cp -r ./*.tf removals.txt .terraform.lock.hcl modules orders "$WORK"; cp -r tests/orders/. "$WORK/orders"

# Argo CD itself is not needed here, only its object types.
for t in application applicationset appproject; do
  curl -sfL --retry 3 "https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.7/manifests/crds/$t-crd.yaml" | k apply --server-side -f - > /dev/null
done
k create namespace argocd > /dev/null; k create namespace platform-system > /dev/null
k config view --raw --minify --flatten > "$WORK/kubeconfig"; export KUBE_CONFIG_PATH=$WORK/kubeconfig KUBECONFIG=$WORK/kubeconfig
cd "$WORK"
terraform init -input=false -no-color > /dev/null
timeout 240 terraform apply -input=false -auto-approve -no-color > apply.log 2>&1 || { tail -40 apply.log; k get pods -A; k get events -A --field-selector type=Warning | tail -20; bad "Terraform could not build the infrastructure"; }
grep -E "^(Apply|  .* = )" apply.log
terraform plan -input=false -detailed-exitcode -no-color > /dev/null || bad "A second run wants to change something again"
ok "a second run changes nothing"

NS=team-test-sample-test; IMAGE=$(k -n $NS get sts postgres -o jsonpath='{.spec.template.spec.containers[0].image}')
client() { # client <pod name> <app label> <command>
  k -n $NS apply -f - > /dev/null <<Y
apiVersion: v1
kind: Pod
metadata: { name: $1, labels: { app: $2 } }
spec:
  restartPolicy: Never
  securityContext: { runAsNonRoot: true, runAsUser: 70, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: c
      image: $IMAGE
      command: [sh, -c, "$3"]
      env: [{ name: PGPASSWORD, valueFrom: { secretKeyRef: { name: sample-db, key: sample } } }, { name: PGCONNECT_TIMEOUT, value: "4" }]
      resources: { limits: { cpu: 100m, memory: 64Mi } }
      securityContext: { allowPrivilegeEscalation: false, capabilities: { drop: [ALL] } }
Y
}
result() { local p; for _ in $(seq 40); do p=$(k -n $NS get pod "$1" -o jsonpath='{.status.phase}'); case $p in Succeeded|Failed) break;; esac; sleep 1; done; echo "$p"; }
client allowed api "psql -h postgres -U sample sample -c 'create table t(id int)'"
client stranger other "psql -h postgres -U sample sample -c 'select 1'"
[ "$(result allowed)" = Succeeded ] || { k -n $NS logs allowed; bad "The service cannot use its database"; }; ok "the service uses its own database"
[ "$(result stranger)" = Failed ] || bad "Another service reached the database"; ok "another service cannot reach the database"
if k -n $NS run root --image=nginx > "$WORK/out" 2>&1; then bad "A container without limits and with root was accepted"; fi
grep -q 'violates PodSecurity' "$WORK/out" || bad "$(cat "$WORK/out")"; ok "a container running as root is refused"

k -n platform-gateway port-forward deploy/gateway 18000:8000 > /dev/null & PF=$!; trap 'kill $PF; rm -rf "$WORK"' EXIT
code() { curl -s -o /dev/null -w '%{http_code}' --retry 10 --retry-delay 1 --retry-connrefused -H "Host: $1" http://127.0.0.1:18000/; }
[ "$(code unknown.localhost)" = 404 ] || bad "The gateway answers for an unknown address"
k -n $NS apply -f - > /dev/null <<Y
apiVersion: v1
kind: Service
metadata: { name: api }
spec: { selector: { app: api, run: web }, ports: [{ port: 80, targetPort: 8080 }] }
---
apiVersion: v1
kind: Pod
metadata: { name: web, labels: { app: api, run: web } }
spec:
  securityContext: { runAsNonRoot: true, runAsUser: 65532, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: c
      image: traefik/whoami:v1.11.0@sha256:200689790a0a0ea48ca45992e0450bc26ccab5307375b41c84dfc4f2475937ab
      args: [--port, "8080"]
      resources: { limits: { cpu: 100m, memory: 64Mi } }
      securityContext: { allowPrivilegeEscalation: false, capabilities: { drop: [ALL] } }
Y
k -n $NS wait pod/web --for=condition=Ready --timeout=60s > /dev/null
for _ in $(seq 15); do C=$(code sample-test.localhost); [ "$C" = 200 ] && break; sleep 1; done
[ "$C" = 200 ] || { k -n platform-gateway logs deploy/gateway --tail=20; bad "The gateway answers $C instead of 200 for an ordered address"; }
[ "$(k -n platform-gateway get deploy gateway -o jsonpath='{.spec.template.spec.automountServiceAccountToken}')" = false ] || bad "The gateway must not have access to Kubernetes"
ok "the gateway leads to the ordered service and to nothing else"
