# Correção de áudio — Avell B.ON / Intel Tiger Lake + SoundWire (Linux)

**Problema:** os auto-falantes internos (e às vezes todo o áudio) não funcionam no Linux em notebooks Intel **Tiger Lake** cujo áudio interno é conectado via **SoundWire** — como o **Avell B.ON** — enquanto no Windows tudo funciona.

**Solução:** forçar o driver **SOF** (`dsp_driver=3`) em vez do valor errado que a maioria dos tutoriais indica (`dsp_driver=2`, que **não é SOF** em kernels recentes).

---

## ✅ Solução rápida (2 comandos)

```bash
# 1) Baixe e rode o script de correção (pede senha)
curl -sSL https://raw.githubusercontent.com/cleisonsantos/avell-bon-linux-audio-fix/main/fix-audio.sh -o /tmp/fix-audio.sh
sudo bash /tmp/fix-audio.sh

# 2) Reinicie
sudo reboot
```

Depois do reboot, rode (com seu usuário normal):

```bash
curl -sSL https://raw.githubusercontent.com/cleisonsantos/avell-bon-linux-audio-fix/main/post-reboot.sh -o /tmp/post-reboot.sh
bash /tmp/post-reboot.sh
```

O script `fix-audio.sh` faz backup dos arquivos antes de alterar e é seguro rodar mais de uma vez.

---

## 🔍 Sintomas

- `aplay -l` mostra **apenas saídas HDMI** (ou nenhuma placa), nunca "Speaker";
- O mixer (`amixer`) não tem controles analógicos, só `IEC958`;
- `ls /sys/bus/soundwire/devices/` vazio;
- No Windows o som interno funciona normalmente;
- Hardware típico: Intel **Tiger Lake** (11ª geração), subsistema `8086:2097` (design de referência Intel usado por vários OEMs, entre eles a **Avell** — modelo **B.ON**).

## 🧠 Causa raiz

O áudio interno do Avell B.ON **não usa o codec HDA analógico clássico**: ele é conectado via **SoundWire** com codecs Realtek:

```
sdw:0:0:025d:0700:00   (Realtek RT700 — DMIC)
sdw:0:0:025d:0711:00   (Realtek RT711 — fone/microfone)
sdw:0:1:025d:0700:00   (Realtek RT700)
sdw:0:1:025d:1308:00   (Realtek RT1308 — amplificador dos auto-falantes)
```

Esses codecs **só são enxergados pelo driver SOF** (ou AVS). O driver HDA legado (`snd_hda_intel`) enxerga apenas o codec HDMI.

O problema real: o arquivo `/etc/modprobe.d/alsa-base.conf` continha:

```
options snd_intel_dspcfg dsp_driver=2
```

E aqui está o detalhe que engana todo mundo: **em kernels recentes o valor `2` é `SST`** (driver antigo, removido), **não SOF**. A descrição oficial do parâmetro (extraída do módulo):

```
parm=dsp_driver:Force the DSP driver for Intel DSP (0=auto, 1=legacy, 2=SST, 3=SOF, 4=AVS)
```

| Valor | Driver | Resultado no Avell B.ON |
|-------|--------|--------------------------|
| `0` | auto | depende da heurística |
| `1` | legacy HDA | ✅ só HDMI (sem auto-falantes) |
| `2` | **SST** (morto) | ❌ nenhum driver assume / AVS assume e quebra |
| **`3`** | **SOF** | ✅ **correto — auto-falantes + HDMI** |
| `4` | AVS | precisa de firmware extra (`intel/avs/tgl/dsp_basefw.bin` ausente no Debian) |

> ⚠️ A documentação antiga do kernel (e muitos tutoriais) dizem `2=SOF`. Isso era verdade **antes** da remoção do SST. Em kernels ≥ 6.x com o valor SST ainda reservado no enum, o SOF passou a ser `3`.

## 🛠️ Solução manual (passo a passo)

```bash
# 1) Ajustar o driver para SOF
sudo sed -i 's/dsp_driver=2/dsp_driver=3/' /etc/modprobe.d/alsa-base.conf

# 2) (Opcional, recomendado) impedir o AVS de disputar o device
echo 'blacklist snd_soc_avs' | sudo tee /etc/modprobe.d/blacklist-avs.conf

# 3) Regenerar o initramfs
sudo update-initramfs -u

# 4) Reiniciar
sudo reboot
```

Após o reboot, confira:

```bash
cat /proc/asound/cards
#  0 [sofsoundwire   ]: sof-soundwire - sof-soundwire
#                      AvellHighPerformance-B.ON-AvellHighPerformance

aplay -l
# card 0: sofsoundwire, device 0: Jack Out
# card 0: sofsoundwire, device 2: Speaker        <-- auto-falantes!
# card 0: sofsoundwire, device 5-8: HDMI 1-4
```

Se o Speaker aparecer mas não sair som, desmute e reinicie o WirePlumber:

```bash
amixer -c 0 sset 'Speaker' on
amixer -c 0 sset 'rt1308-1 DAC L' on
amixer -c 0 sset 'rt1308-1 DAC R' on
systemctl --user restart wireplumber
sudo alsactl store
```

## 🧪 Teste de som

```bash
aplay -D plughw:0,2 /usr/share/sounds/alsa/Front_Center.wav
```

> Use `plughw` — o device Speaker do SOF aceita apenas stereo e o wav de teste é mono.

## 🎧 Fone no P2 (jack 3,5mm)

O fone usa o codec **Realtek RT711** (SoundWire) — saída `Jack Out` (device 0) e `Jack Out DeepBuffer` (device 31).

- A **troca automática** Speaker ↔ Headphones funciona (o WirePlumber muda o sink ao conectar/desconectar).
- O **microfone do fone** aparece como source (`Headset Mic`) quando conectado.
- Teste: `pw-play /usr/share/sounds/alsa/Front_Center.wav` (o sink padrão é o Headphones com o fone conectado).

### ⚠️ Bug intermitente: fone mudo (sem som no P2)

Em casos raros o codec RT711 pode entrar num **estado anômalo** onde o fone fica mudo mesmo com:
- jack detectado (`SW_HEADPHONE_INSERT=1`);
- todos os widgets DAPM ligados (`Headphone: On`, `rt711 HP: On`, `rt711 DAC Surround: On`);
- o stream ativo sem erros (`ALH2.OUT: On — stream SDW0-Playback active`);
- **leituras de registro via SDW travadas** (dumps `regmap` pendurados em estado `D`, registros `XXXXXXXX`);
- o Speaker e o DMIC funcionando normalmente.

Nesse estado, nem `speaker-test -D plughw:0,0` produz som físico. **A solução é reiniciar o notebook** — o codec é re-inicializado e o P2 volta a funcionar (incluindo hotplug).

No Windows o fone funciona normalmente — o hardware do jack está OK; é um problema do driver/firmware Linux (relatado com o diagnóstico completo em `docs/diagnostico.md`).

### 🔇 Após o boot: nenhum sink no PipeWire (só "Saída falsa")

Ocorre às vezes: a placa `sof-soundwire` existe (`/proc/asound/cards`) mas o PipeWire só mostra o sink dummy. Solução:

```bash
systemctl --user restart wireplumber
```

### 🖥️ Touchscreen (Intel THC / Precise Touch)

O Avell B.ON tem touchscreen **Intel Precise Touch** (THC `8086:a0d0`, PCI 00:10.6). O driver upstream `intel-thc-hid` **não suporta o Tiger Lake** (só MTL/ARL/LNL/PTL+) e o firmware ACPI do notebook **não descreve o touch controller** (sem `ICRS`/`ISUB`/`_RST`/GPIOs — o THC0 é um stub). O Windows funciona porque o driver da Intel tem os valores embutidos. O driver chega a inicializar o THC em modo SPI, mas sem o firmware ACPI o touch não responde. **Aguardando suporte upstream do TGL no `intel-thc-hid`** — detalhes em `docs/touchscreen-thc-tgl.md`.

### 🎤 Microfone interno (DMIC) não aparece

Se o "Digital Microphone" sumir do PipeWire, é o UCM do Debian que não monta o device do DMIC — correção em [`docs/microfone-interno-dmic.md`](docs/microfone-interno-dmic.md) (override do UCM em `~/.config/alsa/ucm2/` + restart do wireplumber).
>
> **Issue aberta no projeto SOF:** [thesofproject/linux#5879](https://github.com/thesofproject/linux/issues/5879) — se você tiver o mesmo problema, comente lá com seu hardware!

---

## 🖥️ Ambiente testado

| Item | Valor |
|------|-------|
| Notebook | Avell B.ON (Avell High Performance) |
| CPU | Intel Tiger Lake UP3 (11ª geração) |
| Áudio | Intel 500 Series HD Audio `8086:a0c8` + SoundWire Realtek RT711/RT1308/RT700 |
| SO | Debian forky/sid (Debian 14) |
| Kernel | `7.1.8+deb14-amd64` |
| Firmware | `firmware-sof-signed 2025.12.2-2` |
| Pacote de som | `alsa-utils`, `pipewire`, `wireplumber` |

Funciona em qualquer notebook Tiger Lake/ADL com áudio SoundWire (a maioria dos que só mostram HDMI no `aplay -l`).

## 📚 Documentação extra

- [`docs/diagnostico.md`](docs/diagnostico.md) — trilha completa da investigação (como o problema foi descoberto e confirmado).
- [`docs/dsp-driver-values.md`](docs/dsp-driver-values.md) — referência dos valores do parâmetro `dsp_driver` por versão de kernel.

## ⚠️ Aviso

- Teste em sua máquina por sua conta e risco — os scripts fazem backup, mas sempre revise o que será alterado.
- Se algo der errado, restaure o backup: `/etc/modprobe.d/alsa-base.conf.bak.*` e remova `/etc/modprobe.d/blacklist-avs.conf`, depois `sudo update-initramfs -u && sudo reboot`.

## 📄 Licença

MIT — use, modifique e compartilhe à vontade.
