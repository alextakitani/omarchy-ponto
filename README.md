# Ponto — Omarchy bar plugin

**🇧🇷 Português** · [🇺🇸 English](#-english)

Traz o [Ponto](https://github.com/alextakitani/ponto) — o time-tracker
self-hosted — pra barra do Omarchy. É o par de desktop da
[extensão de Chrome](https://github.com/alextakitani/ponto-extension), com a
mesma cobertura.

- **Timer na barra** — estado, tempo decorrido e no que você está trabalhando.
  Parado, mostra o total de hoje.
- **Clique do meio** inicia/para sem abrir nada. Clique esquerdo abre o painel.
- **Um timer por cliente** — com mais de um rodando, a barra mostra « +1 » e o
  painel troca entre eles. Para sempre o que está à mostra.
- **Painel com 4 abas** — Timer (projeto, task, tags, faturável), Semana
  (ledger por dia, retomar, apagar), Lançar (tempo esquecido) e Config.
- **Atalho global** via IPC do Hyprland.
- **Lembrete de timer esquecido** — avisa via `notify-send` depois de N horas.

## Requisitos

O plugin **não fala HTTP**: ele dirige o [`ponto` CLI](https://github.com/alextakitani/ponto-cli).
Isso é deliberado — o CLI já é dono do token (modo 600 ou keyring), dos perfis
nomeados e da paginação, então o plugin nunca segura uma credencial. Não há
nada aqui pro `ps aux` vazar nem nada pra guardar no `shell.json`.

```bash
git clone https://github.com/alextakitani/ponto-cli
cd ponto-cli && make build
install -m755 bin/ponto ~/.local/bin/ponto
ponto auth login SEU_TOKEN     # token em Preferências → Extensão & CLI
```

## Instalação

```bash
omarchy plugin add alextakitani/omarchy-ponto
omarchy plugin enable takitani.ponto
```

Ou, pra desenvolver, clone e aponte o `~/.config/omarchy/plugins/takitani.ponto`
pro checkout.

## Atalho global

```bash
# ~/.config/hypr/bindings.conf
bind = SUPER SHIFT, T, global, quickshell:takitani.ponto.toggle
```

Rotas de IPC: `toggle` (inicia/para), `panel` (abre o painel) e `status`
(devolve o tempo decorrido ou `idle`).

## Configuração

Tudo na aba **Config** do painel — plugins de terceiros não podem declarar
`settingsForm` no manifest, então as opções moram ali: o que aparece na barra,
projeto padrão do início rápido, intervalo de atualização, janela do lembrete e
o perfil do CLI (vazio = o perfil ativo do `ponto auth switch`).

## Testes

```bash
./tests/run.sh
```

Quatro níveis: manifest contra o schema do Omarchy, lógica pura (66 asserts),
o contrato de comandos/flags contra o binário `ponto` de verdade, e a carga de
todo o QML contra os módulos reais do shell — este último é o que pega um token
de `Style` inexistente, que de outro modo renderiza um slot vazio sem log.

## Licença

MIT.

---

## 🇺🇸 English

[🇧🇷 Português](#ponto--omarchy-bar-plugin) · **🇺🇸 English**

Brings [Ponto](https://github.com/alextakitani/ponto) — the self-hosted time
tracker — to the Omarchy bar. It is the desktop counterpart to the
[Chrome extension](https://github.com/alextakitani/ponto-extension), at parity.

- **Timer on the bar** — state, elapsed time and what you are working on. When
  stopped, it shows today's total instead.
- **Middle click** starts/stops without opening anything; left click opens the panel.
- **One timer per client** — with several running, the bar shows "+1" and the
  panel switches between them. Stopping always acts on the one on show.
- **Four-tab panel** — Timer (project, task, tags, billable), Week (ledger by
  day, resume, delete), Log (forgotten time) and Settings.
- **Global shortcut** through Hyprland IPC.
- **Forgotten-timer reminder** via `notify-send` after N hours.

### Requirements

The plugin **speaks no HTTP**: it drives the
[`ponto` CLI](https://github.com/alextakitani/ponto-cli). That is deliberate —
the CLI already owns the token (mode 600 or the keyring), the named profiles and
pagination, so this plugin never holds a credential. There is nothing here for
`ps aux` to leak and nothing to keep in `shell.json`.

```bash
git clone https://github.com/alextakitani/ponto-cli
cd ponto-cli && make build
install -m755 bin/ponto ~/.local/bin/ponto
ponto auth login YOUR_TOKEN    # token under Preferences → Extension & CLI
```

### Install

```bash
omarchy plugin add alextakitani/omarchy-ponto
omarchy plugin enable takitani.ponto
```

### Global shortcut

```bash
# ~/.config/hypr/bindings.conf
bind = SUPER SHIFT, T, global, quickshell:takitani.ponto.toggle
```

IPC routes: `toggle`, `panel`, `status`.

### Tests

```bash
./tests/run.sh
```

Manifest schema, pure logic (66 asserts), the command/flag contract against the
real `ponto` binary, and a full QML load against the real shell modules.

### License

MIT.
