# Touchscreen Intel THC (Precise Touch) no Tiger Lake — status do suporte Linux

## Hardware

- PCI `00:10.6` — `8086:a0d0` (Intel Touch Host Controller #0, "Digitizer Pen")
- O touchscreen usa o **THC** (I2C ou SPI de alta velocidade) — não é HID-over-I2C clássico, não aparece no ACPI como touch
- O ACPI declara o THC0 como um **stub mínimo** (só `_ADR` + `_STA`), **sem** `_DSM` do touch, sem `ICRS`/`ISUB`, sem `_RST`, sem GPIOs
- O Windows funciona porque o driver da Intel tem os valores embutidos (endereço, timings, LTR)

## Driver upstream

O `intel-thc-hid` (kernel ≥ 7.1, `CONFIG_INTEL_THC_HID=m`) **não inclui o ID do Tiger Lake** (`a0d0`) na tabela PCI — só MTL/ARL/LNL/PTL/WCL/NVL. Os módulos: `intel-thc` (core) + `intel-quicki2c` (I2C) + `intel-quickspi` (SPI).

## Experimento (comunidade, 2026)

Patchamos o driver out-of-tree para:
1. Adicionar `0xa0d0` às tabelas do quicki2c e quickspi
2. Fallbacks ACPI (valores padrão: endereço 0x10, 400kHz / 7.8MHz SPI, timings I2C spec)
3. Pular o reset do touch (`_RST` ausente no firmware)

Resultados:
- **quicki2c (I2C)**: falha na leitura do SubIP — o bloco I2C não responde (`THC_SS_ERR`, `-EBUSY`)
- **quickspi (SPI)**: o THC responde ao `port_select(SPI)` e aceita a config — **o touch é SPI!**
- O probe trava/espera a resposta do touch (sem `_RST` o device não envia o RESET_RESPONSE; sem descriptor, o driver não avança)

**Conclusão**: o touch controller está vivo atrás do THC em modo SPI, mas o firmware ACPI do Avell não fornece os parâmetros mínimos (opcodes, endereços de report, GPIOs, reset). Sem eles, o driver não consegue completar a inicialização.

## O que falta para funcionar

1. Suporte do `a0d0` no `intel-thc-hid` upstream (o hardware TGL THC parece compatível com o quicki2c/quickspi)
2. Ou: firmware ACPI do Avell descrevendo o touch (fora do nosso alcance — é o BIOS)
3. Valores do touch (endereços de report, opcodes HIDSPI) — precisariam de engenharia reversa do driver Windows

## Referência

- Driver: https://github.com/linux-surface/intel-precise-touch (IPTS via MEI — não é o THC)
- Upstream: `drivers/hid/intel-thc-hid/` (kernel 7.1+)
