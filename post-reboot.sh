#!/bin/bash
#
# post-reboot.sh — ajustes finais depois do reboot com o SOF ativo.
# Rode com seu usuario normal (nao com sudo):
#   bash post-reboot.sh
#
# O que faz:
#   1. Confere se a placa sof-soundwire existe
#   2. Desmuta Speaker e os DACs do amplificador RT1308
#   3. Reinicia o WirePlumber para detectar a placa (cria o sink)
#   4. Salva o estado do mixer (alsactl store)
#   5. Mostra as saidas disponiveis
#
set -euo pipefail

echo "==> [1/5] Verificando placa sof-soundwire"
if ! aplay -l 2>/dev/null | grep -q 'sof-soundwire'; then
  echo "    ERRO: placa sof-soundwire nao encontrada."
  echo "    O dsp_driver=3 foi aplicado e o notebook reiniciado?"
  echo "    Veja: cat /proc/asound/cards"
  exit 1
fi
echo "    OK: placa sof-soundwire presente"

echo "==> [2/5] Desmutando auto-falantes (amp RT1308)"
amixer -c 0 sset 'Speaker' on 2>/dev/null && echo "    Speaker: ON" || echo "    (Speaker: controle nao encontrado)"
amixer -c 0 sset 'rt1308-1 DAC L' on 2>/dev/null && echo "    rt1308-1 DAC L: ON" || echo "    (DAC L: controle nao encontrado)"
amixer -c 0 sset 'rt1308-1 DAC R' on 2>/dev/null && echo "    rt1308-1 DAC R: ON" || echo "    (DAC R: controle nao encontrado)"

echo "==> [3/5] Reiniciando WirePlumber (detecta a placa nova)"
systemctl --user restart wireplumber
sleep 2
echo "    WirePlumber reiniciado"

echo "==> [4/5] Salvando estado do mixer (pede senha)"
sudo alsactl store
echo "    Estado salvo"

echo "==> [5/5] Saidas de audio disponiveis:"
if command -v wpctl >/dev/null 2>&1; then
  wpctl status 2>/dev/null | sed -n '/Sinks:/,/Sources:/p' | head -10
else
  aplay -l
fi

echo ""
echo "==========================================================="
echo " PRONTO! Ajuste o volume no painel de som se necessario."
echo " Teste: aplay -D plughw:0,2 /usr/share/sounds/alsa/Front_Center.wav"
echo "==========================================================="
