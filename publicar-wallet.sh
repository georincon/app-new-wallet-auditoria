#!/usr/bin/env bash
# Compila la wallet (variante dev/debug, la del ecosistema) y comprueba que el panel de control ya la ofrece.
# El QR del panel apunta siempre a /descargas/wallet.apk, que sirve el APK más reciente de app/build/outputs/apk:
# no hay nada que "actualizar" en el QR; basta con compilar bien. Este script compila con los parámetros del ecosistema.
#
#   ./app-new-wallet/publicar-wallet.sh                  # compila con los dominios del ecosistema (civica1 / civica2)
#   VERIFICAR_PANEL=1 ./app-new-wallet/publicar-wallet.sh   # además comprueba que el panel local ofrezca este APK
#   INSTALAR=1 ./app-new-wallet/publicar-wallet.sh       # además instala en el celular conectado por adb
#
# Cada servicio tiene su dominio (variables, con estos valores por defecto):
#   D_CIVICA1  listas de confianza, emisor Registraduría y onboarding   https://civica1.avance.org.co
#   D_CIVICA2  wallet provider (Spartans), auditoría y emisor UIS      https://civica2.avance.org.co
#   D_CIVICA3  emisor Tránsito, notaría, banco y firma remota (andes-scd)  https://civica3.avance.org.co
#   D_OTROS    lo que aún no se migró (hoy nada)                            https://civica-desarrollo.avance.org.co
# DOMINIO=<url> fuerza UN solo dominio para todo (comportamiento anterior).
set -euo pipefail
cd "$(dirname "$0")"
D_CIVICA1="${DOMINIO:-${D_CIVICA1:-https://civica1.avance.org.co}}"
D_CIVICA2="${DOMINIO:-${D_CIVICA2:-https://civica2.avance.org.co}}"
D_CIVICA3="${DOMINIO:-${D_CIVICA3:-https://civica3.avance.org.co}}"
D_OTROS="${DOMINIO:-${D_OTROS:-https://civica-desarrollo.avance.org.co}}"
PANEL="${PANEL:-https://localhost}"

# Un APK viejo o de otra variante en la carpeta de compilación podría ganarle al nuevo por fecha: se borran antes.
rm -rf app/build/outputs/apk

# Centro de auditoría centralizado: la wallet reporta cada actividad a $D_CIVICA2/srv-auditoria con esta clave (la del .env de la raíz).
CLAVE_AUDITORIA="${AUDITORIA_CLAVE_WALLET:-$(grep -s '^AUDITORIA_CLAVE_WALLET=' ../.env | cut -d= -f2-)}"

./gradlew :app:assembleDevDebug \
  -PappIdSuffix=.dev.auditoria -PappNameSuffix="" \
  -PbackendUrl="$D_CIVICA1/onboarding" \
  -Pnw.walletprovider.url="$D_CIVICA2/spartans-wallet-provider" \
  -Pnw.issuer.url="$D_CIVICA1/pid-registraduria" \
  -Pnw.uis.url="$D_CIVICA2/uis-issuer" \
  -Pnw.tl.wp="$D_CIVICA1/tl-publisher/LoTE/WP/current.jwt" \
  -Pnw.tl.pid="$D_CIVICA1/tl-publisher/LoTE/PID/current.jwt" \
  -Pnw.tl.pubeaa="$D_CIVICA1/tl-publisher/LoTE/PUBEAA/current.jwt" \
  -Pnw.tl.wrpac="$D_CIVICA1/tl-publisher/LoTE/RPREG/current.jwt" \
  -Pnw.rqes.url="$D_CIVICA3/andes-scd" \
  -Pnw.rqes.client.id=wallet-client \
  -Pnw.rqes.client.secret=andes-secreto-de-pruebas \
  -Pnw.banco.url="$D_CIVICA3/banco" \
  -Pnw.auditoria.url="$D_CIVICA2/srv-auditoria" \
  -Pnw.auditoria.clave="$CLAVE_AUDITORIA"

APK=app/build/outputs/apk/dev/debug/app-dev-debug.apk
LOCAL=$(sha256sum "$APK" | cut -d' ' -f1)
echo "APK compilado: $APK ($(du -h "$APK" | cut -f1)) sha256=$LOCAL"

if [ "${VERIFICAR_PANEL:-0}" = 1 ]; then
  # El panel local monta el repositorio y calcula la huella al pedirla: debe coincidir con la del archivo recién compilado.
  PANEL_SHA=$(curl -sk "$PANEL/descargas/apk.json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["sha256"])')
  if [ "$PANEL_SHA" = "$LOCAL" ]; then
    echo "✔ El panel ($PANEL/descargas/qr.svg) ya ofrece esta versión."
  else
    echo "✘ El panel ofrece otra versión ($PANEL_SHA). Revise que el panel esté arriba y que monte este repositorio." >&2
    exit 1
  fi
fi

# Panel de control (servidor): deja el APK nuevo en ~/civica/panel-control/apk del servidor y borra los anteriores; el panel
# expone siempre el ultimo en $D_CIVICA1/panel-control/descargas/wallet.apk (con QR). Necesita `ssh $PANEL_SSH` (tu ~/.ssh/config).
#   SUBIR_PANEL=0 ./publicar-wallet.sh   no sube nada      PANEL_SSH=civica-2   otro servidor     SSH_CMD / SCP_CMD   otros clientes
if [ "${SUBIR_PANEL:-1}" = 1 ]; then
  PANEL_SSH="${PANEL_SSH:-civica-1}"; PANEL_URL="${PANEL_URL:-$D_CIVICA1/panel-control}"
  echo "Subiendo el APK al panel de control ($PANEL_SSH)…"
  ${SCP_CMD:-scp} -q "$APK" "$PANEL_SSH:civica/panel-control/apk/.subiendo.tmp"
  ${SSH_CMD:-ssh} "$PANEL_SSH" 'cd ~/civica/panel-control/apk && chmod a+r .subiendo.tmp && mv -f .subiendo.tmp "wallet-$(date +%Y%m%d%H%M%S).apk" && ls -t *.apk | tail -n +2 | xargs -r rm -f'
  EXPUESTO=$(curl -s "$PANEL_URL/descargas/apk.json" | python3 -c 'import sys,json;print(json.load(sys.stdin)["sha256"])' 2>/dev/null || true)
  if [ "$EXPUESTO" = "$LOCAL" ]; then echo "✔ $PANEL_URL/descargas/wallet.apk ya ofrece esta versión (los anteriores se borraron)."
  else echo "✘ El panel ofrece otra versión ($EXPUESTO). Revisa el contenedor panel-control en $PANEL_SSH." >&2; exit 1; fi
fi

if [ "${INSTALAR:-0}" = 1 ]; then adb install -r "$APK"; fi
