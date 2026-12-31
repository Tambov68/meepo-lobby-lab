<div align="center">
  <img src="https://raw.githubusercontent.com/Tambov68/Tambov68/main/meepo-king.png" width="100%" alt="Meepo · kingpornhub">
  <h1>Meepo Lobby Lab</h1>
  <p>Local 5v5 practice scenarios for Meepo in Dota 2.</p>
  <p>
    <img alt="Dota 2 Meepo" src="https://img.shields.io/badge/Dota%202-Meepo-52D7FF?style=flat-square&amp;labelColor=111B2B">
    <img alt="Melonity Windows" src="https://img.shields.io/badge/Melonity-Windows-FF9D20?style=flat-square&amp;labelColor=111B2B">
  </p>
  <p><a href="https://github.com/Tambov68">kingpornhub</a> &nbsp;·&nbsp; <a href="#download">Download</a> &nbsp;·&nbsp; <a href="#install">Install</a> &nbsp;·&nbsp; <a href="#quick-start">Quick start</a></p>
</div>

A local 5v5 practice lobby for Meepo in Dota 2 (Windows, Melonity). Play with four allied bots and five opponents, set up Meepo’s level and items, and run repeatable enemy spell scenarios. No matchmaking or Meepo Pro required.

## Download

Open the [latest release](https://github.com/Tambov68/meepo-lobby-lab/releases/latest), select **Assets → Source code (zip)**, and extract the archive. Open the extracted folder containing `Dota/` and `Melonity/`.

## Install

1. Close Dota 2. In Steam, open **Dota 2 → Manage → Browse local files**.
2. If you already have a `bots` folder, back it up before replacing any files. Copy the **contents** of the extracted `Dota/` folder into your Dota 2 installation. `hero_selection.lua` and the other Lua files should be directly inside `game/dota/scripts/vscripts/bots/`.
3. Copy `Melonity/MeepoBotTests-Teams.js` into your Melonity `scripts` folder. Enable **Load local scripts**, disable older copies of Meepo Bot Tests if present, and press **F7**.

## Quick start

1. From Dota’s main menu, open **Meepo Bot Tests · Teams → Local test → 1. Setup** and click **Start local test**. On a cold start, the map may open without bots at step 1/2. Wait for the automatic reload at step 2/2.
2. Pick Meepo if needed. Select only your main Meepo and click **Prepare Meepo** to grant max level and the practice loadout.
3. Open **2. Scenarios**, select a scenario, and click **Start selected scenario**. To send allied bots back to the fountain, enable **Show extra controls** and use **Sideline allied bots**.

## If the scenarios don’t start

Bots can spawn without running the custom scenario AI. Create a lobby with **Local Host**, **All Pick**, and **Enable Cheats**. Fill the empty slots with bots and select **Local Dev Script** for both teams. Pick Meepo and try the scenario again.

If the console reports **Script not found**, check that the Lua files aren’t nested inside an extra `bots/` folder.
