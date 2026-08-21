# Microfone interno (DMIC rt700) não aparece como source no PipeWire

## Sintoma

O microfone interno do Avell B.ON (DMIC via Realtek RT700, SoundWire) não
aparece como source no PipeWire — só o "Headset Microphone" (fone) aparece.

## Causa

O UCM do `sof-soundwire` (pacote `alsa-ucm-conf`) **não inclui o device
"Digital Microphone"**: o arquivo `dmic.conf` (que define o `SectionDevice.Mic`)
nunca é incluído pelo `HiFi.conf`/`sof-soundwire.conf`, e o `rt700.conf` (usado
como MicCodecFile) só define Headphones/Speaker/Headset.

O DMIC existe e funciona no ALSA (`hw:0,10` / `hw:0,11`) — o problema é só a
montagem do profile no userspace.

## Correção (UCM override do usuário)

Criar um override do UCM em `~/.config/alsa/ucm2/` (o alsa-lib dá prioridade
aos diretórios do usuário) e incluir o `dmic.conf` no `HiFi.conf`:

```bash
mkdir -p ~/.config/alsa/ucm2
cp -r /usr/share/alsa/ucm2/sof-soundwire ~/.config/alsa/ucm2/
echo '<sof-soundwire/dmic.conf>' >> ~/.config/alsa/ucm2/sof-soundwire/HiFi.conf
systemctl --user restart wireplumber
```

Resultado: aparece a source **"Digital Microphone"** (padrão de captura) com
nível saudável.

## Reverter

```bash
rm -rf ~/.config/alsa/ucm2
systemctl --user restart wireplumber
```

## Nota

Idealmente o `alsa-ucm-conf` upstream deveria incluir o `dmic.conf` quando o
`mic:rt700` é detectado — vale reportar ao projeto alsa-ucm-conf.
