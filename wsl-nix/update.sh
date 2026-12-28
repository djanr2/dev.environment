#!/usr/bin/env bash
# Actualiza este ambiente WSL con lo último del repo.
# Uso: ~/dev.environment/wsl-nix/update.sh
set -euo pipefail

GATEWAY=openclaw-gateway.service
RESTORE_GATEWAY=0

step() { printf '\n==> %s\n' "$*"; }

# Vuelve a arrancar el gateway aunque algún paso haya fallado
restore_gateway() {
  [ "$RESTORE_GATEWAY" = 1 ] || return 0
  RESTORE_GATEWAY=0
  step "Arrancando OpenClaw Gateway"
  systemctl --user restart "$GATEWAY" || true
  sleep 15
  if systemctl --user is-active --quiet "$GATEWAY"; then
    echo "OpenClaw Gateway activo."
  else
    echo "AVISO: OpenClaw Gateway no arrancó. Revisa: systemctl --user status $GATEWAY" >&2
  fi
}

# Todo va dentro de main para que bash lea el script completo antes de
# que 'git pull' pueda reemplazar este archivo.
main() {
  local dir reply
  dir="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"

  step "Descargando cambios"
  local before
  before="$(git -C "$dir" rev-parse HEAD)"
  git -C "$dir" pull --ff-only
  # Si llegaron cambios, se vuelve a ejecutar con la versión nueva del script
  if [ "$(git -C "$dir" rev-parse HEAD)" != "$before" ]; then
    exec "$dir/update.sh" "$@"
  fi

  # Podman 6 no funciona con cgroups v1
  if [ "$(stat -fc %T /sys/fs/cgroup)" != cgroup2fs ]; then
    echo "Este WSL usa cgroups v1 y Podman no funcionaría. No se aplicó nada." >&2
    echo "En PowerShell ejecuta: wsl --update   y después: wsl --shutdown" >&2
    echo "Luego vuelve a ejecutar este script." >&2
    exit 1
  fi

  # Actualizar OpenClaw mientras corre rompe el servicio
  if systemctl --user is-active --quiet "$GATEWAY"; then
    step "Deteniendo OpenClaw Gateway durante la actualización"
    RESTORE_GATEWAY=1
    trap restore_gateway EXIT
    systemctl --user stop "$GATEWAY"
  fi

  step "Aplicando Home Manager (puede pedir tu contraseña de sudo)"
  home-manager switch --flake "$dir#dev-environment"

  restore_gateway

  step "Actualización completa"
  echo "Para que las terminales usen la configuración nueva hay que reiniciar WSL."
  echo "Esto cierra TODAS las terminales y procesos de WSL."
  read -r -p "¿Reiniciar WSL ahora? [s/N] " reply || reply=""
  if [[ "$reply" =~ ^[sS]$ ]]; then
    wsl.exe --shutdown
  else
    echo "Cuando quieras, ejecuta en PowerShell: wsl --shutdown"
  fi
}

main "$@"; exit
