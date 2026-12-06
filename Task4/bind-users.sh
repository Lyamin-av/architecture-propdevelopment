#!/usr/bin/env bash
# =============================================================================
# bind-users.sh — связывание групп пользователей с ролями RBAC
# Задание 4, PropDevelopment.
#
# Применяет манифест rbac/bindings.yaml (два RoleBinding, два
# ClusterRoleBinding), затем проверяет права пользователей через
# kubectl auth can-i. kubectl apply идемпотентен.
#
# Если kubectl нет в PATH: KUBECTL="minikube kubectl --" ./bind-users.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KUBECTL="${KUBECTL:-kubectl}"

echo "Применяю привязки из: $SCRIPT_DIR/rbac/bindings.yaml"
$KUBECTL apply -f "$SCRIPT_DIR/rbac/bindings.yaml"

echo
echo "Созданные привязки:"
$KUBECTL get rolebindings -n dev
$KUBECTL get rolebindings -n prod
$KUBECTL get clusterrolebindings cluster-config-binding cluster-view-binding

# --- Проверка доступа от имени пользователей (kubectl auth can-i) -----------
echo
echo "Проверка доступа (ожидаем: yes / no по модели RBAC):"

check() { # описание, ожидание, аргументы can-i...
  local desc="$1" expect="$2"; shift 2
  local result
  result="$($KUBECTL auth can-i "$@" 2>/dev/null || echo error)"
  if [ "$result" = "$expect" ]; then
    echo "  [OK]   $desc -> $result"
  else
    echo "  [FAIL] $desc -> $result (ожидалось: $expect)"
  fi
}

check "developer: create deployments в dev (maria.sidorova)"  yes --as=maria.sidorova create deployments -n dev
check "developer: get secrets в dev (maria.sidorova)"         no  --as=maria.sidorova get secrets -n dev
check "developer: create pods в prod (maria.sidorova)"        no  --as=maria.sidorova create pods -n prod
check "iss-secrets: get secrets в prod (alexey.volkov)"       yes --as=alexey.volkov get secrets -n prod
check "iss-secrets: delete secrets в prod (alexey.volkov)"    no  --as=alexey.volkov delete secrets -n prod
check "iss-secrets: get secrets в dev (alexey.volkov)"        no  --as=alexey.volkov get secrets -n dev
check "cluster-config: create namespace (ivan.petrov)"        yes --as=ivan.petrov create namespaces
check "cluster-view: get pods везде (elena.kim)"              yes --as=elena.kim get pods -A
check "cluster-view: get secrets (elena.kim)"                 no  --as=elena.kim get secrets -A
