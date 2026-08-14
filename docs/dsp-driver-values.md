# Valores do parâmetro `dsp_driver` por versão de kernel

O parâmetro `snd_intel_dspcfg.dsp_driver` seleciona qual driver de DSP da Intel
assume o áudio. **Os valores mudaram ao longo dos anos** — esta é a fonte de
muita confusão.

## Kernels ≤ 5.17 (com SST)

```
0 = auto
1 = legacy HDA
2 = SST          <-- o "2" clássico dos tutoriais antigos
3 = SOF
4 = CATPT (Baytrail/Braswell)
```

## Kernels ≥ 6.x (SST removido, valor reservado) — situação atual

O driver SST foi removido, mas o **valor `2` permaneceu reservado** no enum
(`SND_INTEL_DSP_DRIVER_SST`), deslocando o SOF:

```
0 = auto
1 = legacy HDA
2 = SST          <-- morto: nenhum driver aceita este valor
3 = SOF          <-- correto para SoundWire/HDA moderno
4 = AVS          <-- driver alternativo (exige firmware intel/avs/<plataforma>/dsp_basefw.bin)
```

Verificado na string do módulo (Debian, kernel 7.1.8):

```bash
unxz -c /lib/modules/$(uname -r)/kernel/sound/hda/core/snd-intel-dspcfg.ko.xz | strings | grep '^parm=dsp_driver'
```

```
parm=dsp_driver:Force the DSP driver for Intel DSP (0=auto, 1=legacy, 2=SST, 3=SOF, 4=AVS)
```

## Como descobrir o valor no seu kernel

```bash
cat /sys/module/snd_intel_dspcfg/parameters/dsp_driver    # valor ativo
unxz -c /lib/modules/$(uname -r)/kernel/sound/hda/core/snd-intel-dspcfg.ko.xz | strings | grep '^parm=dsp_driver'
```

> O parâmetro é **read-only em runtime** (`0444`). Alterar exige editar
> `/etc/modprobe.d/*.conf` + `update-initramfs -u` + reiniciar.

## Comportamento observado por driver (kernel 7.1.8, Tiger Lake)

| dsp_driver | snd_hda_intel (legacy) | snd_sof_pci_intel_tgl | snd_soc_avs |
|-----------|------------------------|----------------------|-------------|
| 1         | assume (só HDMI)       | recusa (ENODEV)      | recusa      |
| 2 (SST)   | recusa                 | recusa (ENODEV silencioso) | assume ⚠️ |
| 3 (SOF)   | recusa                 | **assume** ✅        | recusa      |

⚠️ Curiosidade: com `dsp_driver=2`, o AVS assumia mesmo assim — se o firmware
`intel/avs/tgl/dsp_basefw.bin` estivesse instalado, o áudio funcionaria via AVS.
No Debian o pacote `firmware-intel-sound` **não inclui** o firmware AVS para
Tiger Lake (só `apl`, `cnl`, `skl`), então o AVS falhava com:

```
snd_soc_avs 0000:00:1f.3: Direct firmware load for intel/avs/tgl/dsp_basefw.bin failed with error -2
```
