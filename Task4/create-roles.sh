#!/usr/bin/env bash
# =============================================================================
# create-roles.sh — создание ролей RBAC в соответствии с roles-table.md
# Задание 4, PropDevelopment.
#
# Применяет манифест rbac/roles.yaml (namespaces dev/prod, две Role,
# две ClusterRole). kubectl apply идемпотентен: повторный запуск не
# создаёт дубликатов и не затирает посторонние изменения кластера.
#
# Если kubectl нет в PATH: KUBECTL="minikube kubectl --" ./create-roles.sh
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KUBECTL="${KUBECTL:-kubectl}"

echo "Применяю роли из: $SCRIPT_DIR/rbac/roles.yaml"
$KUBECTL apply -f "$SCRIPT_DIR/rbac/roles.yaml"

echo
echo "Созданные роли:"
$KUBECTL get roles -n dev
$KUBECTL get roles -n prod
$KUBECTL get clusterroles cluster-config cluster-view
