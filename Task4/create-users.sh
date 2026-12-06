#!/usr/bin/env bash
# =============================================================================
# create-users.sh — создание пользователей Kubernetes (X.509-сертификаты)
# Задание 4, PropDevelopment.
#
# Для каждого пользователя:
#   1. Генерируется закрытый ключ и CSR (CN=имя, O=группа).
#   2. Создаётся CertificateSigningRequest в кластере.
#   3. CSR одобряется, подписанный сертификат забирается обратно.
#   4. Пользователь и контекст добавляются в kubeconfig.
#
# Скрипт идемпотентен: пользователь, уже существующий в kubeconfig,
# пропускается и его данные не перезаписываются.
# Пути вычисляются относительно расположения самого скрипта.
#
# Зависимости: kubectl, openssl. Если kubectl нет в PATH (например,
# используется minikube), запустите так:
#   KUBECTL="minikube kubectl --" ./create-users.sh
# =============================================================================
set -euo pipefail

# Git Bash/MSYS конвертирует аргументы вида "/CN=..." в Windows-пути.
# Запрещаем конвертацию для аргументов, начинающихся с /CN (openssl -subj).
export MSYS2_ARG_CONV_EXCL="${MSYS2_ARG_CONV_EXCL:+$MSYS2_ARG_CONV_EXCL;}/CN"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KUBECTL="${KUBECTL:-kubectl}"
CERT_DIR="$SCRIPT_DIR/.certs"
mkdir -p "$CERT_DIR"

# Список пользователей: "имя:группа" (группа попадает в поле O сертификата)
USERS=(
  "ivan.petrov:devops-engineers"    # Инженеры и DevOps -> cluster-config
  "maria.sidorova:developers"       # Разработчики сервисов -> developer
  "alexey.volkov:iss-specialists"   # Специалисты по ИБ -> iss-secrets
  "elena.kim:analysts"              # Аналитики и аудиторы -> cluster-view
)

# Кластер берём из текущего контекста, чтобы не привязываться к имени
CLUSTER="$($KUBECTL config view --minify -o jsonpath='{.contexts[0].context.cluster}')"
echo "Целевой кластер: $CLUSTER"

for entry in "${USERS[@]}"; do
  USER_NAME="${entry%%:*}"
  GROUP="${entry##*:}"
  KEY="$CERT_DIR/$USER_NAME.key"
  CSR_FILE="$CERT_DIR/$USER_NAME.csr"
  CRT="$CERT_DIR/$USER_NAME.crt"
  CSR_NAME="csr-$USER_NAME"

  # Идемпотентность: не перезаписываем существующего пользователя
  if $KUBECTL config get-users 2>/dev/null | grep -qx "$USER_NAME"; then
    echo "[skip] Пользователь '$USER_NAME' уже есть в kubeconfig — пропускаю"
    continue
  fi

  echo "[create] Пользователь '$USER_NAME', группа '$GROUP'"

  openssl genrsa -out "$KEY" 2048 2>/dev/null
  openssl req -new -key "$KEY" -out "$CSR_FILE" -subj "/CN=$USER_NAME/O=$GROUP"

  # CSR — ресурс одноразовый: удаляем возможный остаток прошлого запуска
  $KUBECTL delete csr "$CSR_NAME" --ignore-not-found >/dev/null

  BASE64_CSR="$(base64 -w0 "$CSR_FILE" 2>/dev/null || base64 "$CSR_FILE" | tr -d '\n')"
  cat <<EOF | $KUBECTL apply -f - >/dev/null
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: $CSR_NAME
spec:
  request: $BASE64_CSR
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: 31536000
  usages:
    - client auth
EOF

  $KUBECTL certificate approve "$CSR_NAME" >/dev/null
  $KUBECTL wait --for=condition=Approved "csr/$CSR_NAME" --timeout=60s >/dev/null
  $KUBECTL get csr "$CSR_NAME" -o jsonpath='{.status.certificate}' | base64 -d > "$CRT"

  $KUBECTL config set-credentials "$USER_NAME" \
    --client-key="$KEY" --client-certificate="$CRT" --embed-certs=true >/dev/null
  $KUBECTL config set-context "$USER_NAME" \
    --cluster="$CLUSTER" --user="$USER_NAME" >/dev/null

  echo "[ok] '$USER_NAME' добавлен в kubeconfig (контекст '$USER_NAME')"
done

echo
echo "Готово. Список пользователей: $KUBECTL config get-users"
echo "Переключение на пользователя: $KUBECTL config use-context <имя>"
