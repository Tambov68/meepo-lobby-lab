# Meepo Lobby Lab

A local 5v5 practice lobby for Meepo in Dota 2 (Windows, Melonity). Play with four allied bots and five opponents, set up Meepo’s level and items, and repeat specific enemy spell scenarios. No matchmaking or Meepo Pro required.

## Download and install

[Download the latest build](../../releases/latest/download/MeepoLobbyLab.zip) · [Release notes](../../releases)

1. Close Dota 2. Back up your existing `bots` folder, if you have one. Copy the contents of the ZIP’s `Dota` folder into your Dota 2 installation so the Lua files land in `game/dota/scripts/vscripts/bots/`.
2. Copy `Melonity/MeepoBotTests-Teams.js` into your Melonity `scripts` folder. Enable **Load local scripts** and press **F7**.
3. From Dota’s main menu, open **Meepo Bot Tests · Teams → Local test → 1. Setup** and click **Start local test**. Wait for step 2/2, pick Meepo, select the main hero, and click **Prepare Meepo**.
4. Open **2. Scenarios**, pick a scenario, and click **Start selected scenario**.

If bots spawn but scenarios don’t start, create a local All Pick lobby with cheats enabled and select **Local Dev Script** for both teams. Full English and Russian instructions are included in the ZIP.
