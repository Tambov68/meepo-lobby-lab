<div align="center">
  <img src="https://raw.githubusercontent.com/Tambov68/Tambov68/main/meepo-king.png" width="100%" alt="Meepo · kingpornhub">
  <h1>Meepo Lobby Lab</h1>
  <p>Локальное тренировочное лобби для Meepo в Dota 2 с кастомными ботами и повторяемыми сценариями.<br>
  Local 5v5 &amp; mid practice scenarios for Meepo in Dota 2 with custom bots.</p>
  <p>
    <img alt="Dota 2 Meepo" src="https://img.shields.io/badge/Dota%202-Meepo-52D7FF?style=flat-square&amp;labelColor=111B2B">
    <a href="Umbrella"><img alt="Umbrella Lua" src="https://img.shields.io/badge/Umbrella-Lua%205.4-7C4DFF?style=flat-square&amp;labelColor=111B2B"></a>
    <a href="#melonity--windows"><img alt="Melonity Windows" src="https://img.shields.io/badge/Melonity-Windows-FF9D20?style=flat-square&amp;labelColor=111B2B"></a>
    <a href="https://github.com/Tambov68/meepo-lobby-lab/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Tambov68/meepo-lobby-lab?style=flat-square&amp;labelColor=111B2B&amp;color=52D7FF&amp;label=Release"></a>
  </p>
  <p><strong><a href="#umbrella--lua-54">Umbrella (RU / EN)</a> &nbsp;·&nbsp; <a href="#melonity--windows">Melonity (EN)</a> &nbsp;·&nbsp; <a href="https://github.com/Tambov68/openai-five-meepo">OpenAI Five Meepo</a> &nbsp;·&nbsp; <a href="https://github.com/Tambov68/meepo-lobby-lab/releases/latest">Releases</a></strong></p>
  <sub>by <a href="https://github.com/Tambov68">kingpornhub</a> · <a href="LICENSE">MIT License</a></sub>
</div>

---

## Выбор платформы · Choose Platform

| Платформа / Platform | Что внутри / Contents | Быстрое скачивание / Download | Инструкция / Guide |
|---|---|---|---|
| **Umbrella** (Lua 5.4) | `LobbyTests.lua` + 20 скриптов `bots/` (5 дуэлей, общий бой 5v5, Arc Warden, Dodger Lab) | [**Meepo-Lobby-Tests-Umbrella.zip**](https://github.com/Tambov68/meepo-lobby-lab/releases/latest/download/Meepo-Lobby-Tests-Umbrella.zip) | [**Umbrella/README.md**](Umbrella/README.md) |
| **Melonity** (Windows) | `Dota/game/.../bots` + `Melonity/MeepoBotTests-Teams.js` | [**Source code (zip)**](https://github.com/Tambov68/meepo-lobby-lab/releases/latest) | [**Ниже / Below**](#melonity--windows) |

---

## Umbrella · Lua 5.4

Локальная тренировка на миде для одного игрока на Meepo и девяти ботов: пять дуэлей (Dark Willow, Lina, Earthshaker, Legion Commander, Queen of Pain), общий бой против пятёрки, отдельный сценарий против Arc Warden и вкладка **Dodger Lab** для проверки уклонений. Подходит как для ручной практики, так и для тестов [**OpenAI Five Meepo**](https://github.com/Tambov68/openai-five-meepo).

### Быстрая установка (RU)

1. Закрой Dota 2 и сохрани резервные копии своей папки `bots` (если есть) и старого `LobbyTests.lua`.
2. Скачай [**Meepo-Lobby-Tests-Umbrella.zip**](https://github.com/Tambov68/meepo-lobby-lab/releases/latest/download/Meepo-Lobby-Tests-Umbrella.zip) и распакуй архив.
3. Положи `LobbyTests.lua` в папку `scripts` Umbrella.
4. Скопируй папку `bots` в `game/dota/scripts/vscripts/` локальных файлов Dota 2 (чтобы получился путь `game/dota/scripts/vscripts/bots/hero_selection.lua`).
5. Запусти Dota 2 с Umbrella, включи `LobbyTests.lua` в **Local scripts** и открой **Scripts → Lobby Tests → Meepo Tests**. При проверке с [**OpenAI Five Meepo**](https://github.com/Tambov68/openai-five-meepo) отключи штатный облачный Meepo.

**Обновление с v1.2.0 до v1.2.1** · Закрой Dota и замени два файла из архива. Положи `LobbyTests.lua` в папку скриптов Umbrella, а `bots/meepo_test_shop.lua` в `game/dota/scripts/vscripts/bots/`. Остальные файлы ботов не изменились. [Режимы и управление](Umbrella/README.md) · [Локальные тесты](Umbrella/tests/README.md)

### Quick Install (EN)

1. Close Dota 2 and back up any existing `game/dota/scripts/vscripts/bots` folder and older `LobbyTests.lua`.
2. Download [**Meepo-Lobby-Tests-Umbrella.zip**](https://github.com/Tambov68/meepo-lobby-lab/releases/latest/download/Meepo-Lobby-Tests-Umbrella.zip) and extract it.
3. Place `LobbyTests.lua` into Umbrella’s `scripts` folder.
4. Copy the `bots` folder into Dota 2’s `game/dota/scripts/vscripts/` directory (`game/dota/scripts/vscripts/bots/hero_selection.lua`).
5. Launch Dota 2 with Umbrella, enable `LobbyTests.lua` under **Local scripts**, and open **Scripts → Lobby Tests → Meepo Tests**. When testing [**OpenAI Five Meepo**](https://github.com/Tambov68/openai-five-meepo), turn off the default Cloud Meepo script.

**Upgrading from v1.2.0 to v1.2.1?** Close Dota and replace both `LobbyTests.lua` in the Umbrella scripts folder and `meepo_test_shop.lua` in Dota’s `game/dota/scripts/vscripts/bots/` folder. [Offline tests](Umbrella/tests/README.md)

---

## Melonity · Windows

A local 5v5 practice lobby for Meepo in Dota 2 (Windows, Melonity). Play with four allied bots and five opponents, set up Meepo’s level and items, and run repeatable enemy spell scenarios. No matchmaking or Meepo Pro required.

### Download

Open the [latest release](https://github.com/Tambov68/meepo-lobby-lab/releases/latest), select **Assets → Source code (zip)**, and extract the archive. Open the extracted folder containing `Dota/` and `Melonity/`.

### Install

1. Close Dota 2. In Steam, open **Dota 2 → Manage → Browse local files**.
2. If you already have a `bots` folder, back it up before replacing any files. Copy the **contents** of the extracted `Dota/` folder into your Dota 2 installation. `hero_selection.lua` and the other Lua files should be directly inside `game/dota/scripts/vscripts/bots/`.
3. Copy `Melonity/MeepoBotTests-Teams.js` into your Melonity `scripts` folder. Enable **Load local scripts**, disable older copies of Meepo Bot Tests if present, and press **F7**.

### Quick start

1. From Dota’s main menu, open **Meepo Bot Tests · Teams → Local test → 1. Setup** and click **Start local test**. On a cold start, the map may open without bots at step 1/2. Wait for the automatic reload at step 2/2.
2. Pick Meepo if needed. Select only your main Meepo and click **Prepare Meepo** to grant max level and the practice loadout.
3. Open **2. Scenarios**, select a scenario, and click **Start selected scenario**. To send allied bots back to the fountain, enable **Show extra controls** and use **Sideline allied bots**.

### If the scenarios don’t start

Bots can spawn without running the custom scenario AI. Create a lobby with **Local Host**, **All Pick**, and **Enable Cheats**. Fill the empty slots with bots and select **Local Dev Script** for both teams. Pick Meepo and try the scenario again.

If the console reports **Script not found**, check that the Lua files aren’t nested inside an extra `bots/` folder.
