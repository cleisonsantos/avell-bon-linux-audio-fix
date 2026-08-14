# Trilha de diagnóstico — como o problema foi descoberto

Este documento registra a investigação completa, para que outros possam entender
*por que* a solução funciona (e não apenas *o que* rodar).

## Hardware

- **Notebook:** Avell B.ON (`sys_vendor: Avell High Performance`, `chassis_type: 10`)
- **Placa de áudio:** `00:1f.3 Intel 500 Series Chipset Family HD Audio [8086:a0c8]`
  - Subsistema `8086:2097` (design de referência Intel — usado por vários OEMs)
- **Codecs SoundWire** (aparecem somente com o driver SOF):
  - `025d:0700` (Realtek RT700, DMIC)
  - `025d:0711` (Realtek RT711, fone/microfone)
  - `025d:1308` (Realtek RT1308, amplificador dos auto-falantes)
- **Codec HDA:** apenas `Intel Tigerlake HDMI` (vendor `0x80862812`) — **não existe
  codec analógico no barramento HDA**

## Sintomas observados

1. `aplay -l` listava **somente HDMI** (devices 3, 7, 8, 9) — sem "Speaker";
2. `/proc/asound/card0/` continha apenas `codec#2` (HDMI);
3. `/sys/bus/soundwire/devices/` **vazio**;
4. `amixer` só tinha controles `IEC958`;
5. Sem nenhum codec de áudio no ACPI/I2C (`10EC`, `RTL`, `MX98...` ausentes);
6. No Windows, o áudio interno funcionava normalmente.

## Hipóteses testadas (e descartadas)

| Hipótese | Teste | Resultado |
|----------|-------|-----------|
| Firmware SOF ausente | `ls /lib/firmware/intel/sof/sof-tgl.ri` | Presente ✅ (não era isso) |
| Falta pacote de firmware | `dpkg -l \| grep sof` | `firmware-sof-signed` instalado ✅ |
| Topologias (tplg) ausentes | `ls /lib/firmware/intel/sof-tplg/` | Presentes (inclusive `sof-tgl-rt5682-ssp0-max98373-ssp2.tplg`) ✅ |
| Codec analógico HDA "escondido" | Enumeração HDA nos modos legacy/SOF | Só existe o codec HDMI — os auto-falantes são SoundWire |
| Módulo SOF sem o PCI ID | `unxz -c snd-sof-pci-intel-tgl.ko.xz \| strings \| grep A0C8` | ID `8086:A0C8` presente na tabela ✅ |

## O momento "eureka"

Com `dsp_driver=2`, o driver **AVS** (`snd_soc_avs`) assumia o device
(`snd_soc_avs 0000:00:1f.3: enabling device`) e falhava:

```
snd_soc_avs 0000:00:1f.3: Direct firmware load for intel/avs/tgl/dsp_basefw.bin failed with error -2
snd_soc_avs 0000:00:1f.3: firmware boot failed: -2
```

Enquanto isso, o **SOF** recusava o device com `-ENODEV` **silencioso**
(observado via `echo 0000:00:1f.3 > /sys/bus/pci/drivers/sof-audio-pci-intel-tgl/bind`):

```
tee: /sys/bus/pci/drivers/sof-audio-pci-intel-tgl/bind: Dispositivo inexistente
```

Isso era **contraditório** com a documentação clássica (`2=SOF`): se 2 fosse SOF,
ele aceitaria. A resposta estava na string do próprio módulo:

```bash
unxz -c /lib/modules/$(uname -r)/kernel/sound/hda/core/snd-intel-dspcfg.ko.xz | strings | grep parm
```

```
parm=dsp_driver:Force the DSP driver for Intel DSP (0=auto, 1=legacy, 2=SST, 3=SOF, 4=AVS)
```

**`2` é SST (driver morto) em kernels recentes — o SOF é `3`.**

> Detalhe: o parâmetro é read-only em runtime (`0444`), por isso a mudança exige
> editar `/etc/modprobe.d/*.conf` + `update-initramfs -u` + reboot.

## Correção aplicada

```bash
sed -i 's/dsp_driver=2/dsp_driver=3/' /etc/modprobe.d/alsa-base.conf
echo 'blacklist snd_soc_avs' > /etc/modprobe.d/blacklist-avs.conf
update-initramfs -u
# reboot
```

## Resultado pós-reboot

```
$ cat /proc/asound/cards
 0 [sofsoundwire   ]: sof-soundwire - sof-soundwire
                      AvellHighPerformance-B.ON-AvellHighPerformance

$ aplay -l
card 0: sofsoundwire, device 0: Jack Out
card 0: sofsoundwire, device 2: Speaker
card 0: sofsoundwire, device 5: HDMI 1
card 0: sofsoundwire, device 6: HDMI 2
card 0: sofsoundwire, device 7: HDMI 3
card 0: sofsoundwire, device 8: HDMI 4

$ ls /sys/bus/soundwire/devices/
sdw:0:0:025d:0700:00  sdw:0:1:025d:0700:00
sdw:0:0:025d:0711:00  sdw:0:1:025d:1308:00
```

Ajustes finais (runtime, após o reboot):

```bash
amixer -c 0 sset 'Speaker' on
amixer -c 0 sset 'rt1308-1 DAC L' on
amixer -c 0 sset 'rt1308-1 DAC R' on
systemctl --user restart wireplumber   # o sink "Speaker" vira o padrão
sudo alsactl store                     # persiste o estado do mixer
```
