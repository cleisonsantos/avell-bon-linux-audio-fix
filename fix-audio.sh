#!/bin/bash
#
# fix-audio.sh — Corrige o áudio SoundWire (auto-falantes) em notebooks
# Intel Tiger Lake (ex.: Avell B.ON) rodando Linux.
#
# O que faz:
#   1. Detecta o hardware (8086:a0c8 = Tiger Lake HD Audio)
#   2. Força o driver SOF: options snd_intel_dspcfg dsp_driver=3
#      (dsp_driver=2 é SST em kernels recentes, NÃO SOF!)
#   3. Bloqueia o driver AVS para não disputar o device
#   4. Regenera o initramfs
#
# Uso: sudo bash fix-audio.sh
# Depois reinicie e rode: bash post-reboot.sh
#
set -euo pipefail

DSPCFG=/etc/modprobe.d/alsa-base.conf
BLACKLIST=/etc/modprobe.d/blacklist-avs.conf
TS=$(date +%Y%m%d%H%M%S)

echo "==> [1/4] Verificando hardware Intel Tiger Lake (HD Audio 8086:a0c8)"
if ! lspci -nn 2>/dev/null | grep -q '8086:a0c8'; then
  echo "    AVISO: device 8086:a0c8 nao encontrado no lspci."
  echo "    Este script foi feito para Tiger Lake; continue apenas se souber o que faz."
fi

echo "==> [2/4] Aplicando dsp_driver=3 (SOF)"
if [ -f "$DSPCFG" ]; then
  cp -a "$DSPCFG" "${DSPCFG}.bak.${TS}"
  echo "    Backup: ${DSPCFG}.bak.${TS}"
  # remove qualquer opcao antiga do snd_intel_dspcfg (dsp_driver=0/1/2/4...)
  sed -i '/^options snd_intel_dspcfg /d' "$DSPCFG"
else
  echo "    (arquivo $DSPCFG nao existia, criando novo)"
fi
echo 'options snd_intel_dspcfg dsp_driver=3' >> "$DSPCFG"
echo "    Conteudo final de $DSPCFG:"
sed 's/^/      /' "$DSPCFG"

echo "==> [3/4] Bloqueando driver AVS (evita disputa pelo device)"
if [ -f "$BLACKLIST" ]; then
  cp -a "$BLACKLIST" "${BLACKLIST}.bak.${TS}"
  echo "    Backup: ${BLACKLIST}.bak.${TS}"
fi
echo 'blacklist snd_soc_avs' > "$BLACKLIST"
echo "    $BLACKLIST: $(cat "$BLACKLIST")"

echo "==> [4/4] Regenerando initramfs"
update-initramfs -u

echo ""
echo "==========================================================="
echo " PRONTO! Reinicie o notebook:  sudo reboot"
echo " Depois do reboot, rode com seu usuario normal:"
echo "   bash post-reboot.sh"
echo "==========================================================="
