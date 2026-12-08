(() => {
    const SCRIPT_NAME = "Meepo Bot Tests · Teams";
    const MEEPO = "npc_dota_hero_meepo";
    const MEEPO_ID = 82;
    const SHARD = "modifier_item_aghanims_shard";
    const TEST_ITEMS = ["item_blink", "item_sheepstick", "item_disperser"];
    const SERVER_SCRIPTS = "ent_fire dota_gamerules RunScriptFile bots/meepo_test_";
    const ALLIES = ["warlock", "phantom_assassin", "lion", "juggernaut"];
    const text = (en, ru) => ({ en, ru });
    const message = {
        ready: text("Ready to send commands to the test bots.", "Можно отправлять команды тестовым ботам."),
        waiting: text("Open a Local Host bot lobby, enable cheats and pick Meepo.", "Открой лобби Local Host, включи читы и выбери Мипо."),
        busy: text("Close the current game, search or lobby before launching a local test.", "Перед запуском локалки выйди из игры, поиска или лобби."),
        starting: text("Starting the local game…", "Запускаю локальную игру…"),
        startFailed: text("The local server did not expose the bot settings. Return to the main menu and retry.", "Локальный сервер не открыл настройки ботов. Выйди в главное меню и повтори запуск."),
        launchSent: text("Local test launch command sent.", "Команда запуска локального теста отправлена."),
        selectMain: text("Select only main Meepo to give him the test items.", "Чтобы выдать предметы, выдели только главного Мипо."),
        loadoutReady: text("Meepo's test loadout confirmed.", "Набор Мипо подтверждён."),
        loadoutCheck: text("The game has not confirmed the full loadout. Check the inventory slots and the lobby cheats.", "Игра пока не подтвердила полный набор. Проверь слоты и читы в лобби."),
        sent: text("Command sent to the test bots. See the console for their response.", "Команда отправлена тестовым ботам. Ответ можно увидеть в консоли."),
        setupSent: text("Test commands sent.", "Тестовые команды отправлены."),
        consoleUnavailable: text("Melonity could not execute the console command.", "Melonity не смог выполнить команду консоли."),
    };
    const scenarios = [
        {
            id: "willow",
            enemy: "dark_willow",
            title: text("Dark Willow (Cursed Crown)", "Dark Willow (Cursed Crown)"),
            step: text("Group and select at least two Meepos.", "Собери рядом и выдели хотя бы двух Мипо."),
            result: text("Nearby Meepos should spread after Cursed Crown.", "После Cursed Crown соседние Мипо должны разойтись."),
        },
        {
            id: "lina",
            enemy: "lina",
            title: text("Lina (Light Strike Array)", "Lina (Light Strike Array)"),
            step: text("Approach as main Meepo, then as a lone clone.", "Подойди главным Мипо, потом отдельным клоном."),
            result: text("Compare their reactions to Light Strike Array.", "Сравни их реакцию на Light Strike Array."),
        },
        {
            id: "shaker",
            enemy: "earthshaker",
            title: text("Earthshaker (Echo Slam)", "Earthshaker (Echo Slam)"),
            step: text("Try a grouped Poof, then approach separately.", "Попробуй общий Poof и раздельный заход."),
            result: text("Shaker uses Echo Slam on two or more nearby Meepos.", "Шейкер даёт Echo Slam по двум и более Мипо."),
        },
        {
            id: "legion",
            enemy: "legion_commander",
            title: text("Legion Commander (Duel)", "Legion Commander (Duel)"),
            step: text("Get Shard and keep a healthy Meepo nearby.", "Возьми Shard и держи здорового Мипо рядом."),
            result: text("Check whether the healthy Meepo picks up the Duel victim.", "Проверь, подберёт ли здоровый клон Мипо из Duel."),
        },
        {
            id: "qop",
            enemy: "queenofpain",
            title: text("Queen of Pain (Blink)", "Queen of Pain (Blink)"),
            step: text("Approach with Earthbind ready.", "Сблизься с готовым Earthbind."),
            result: text("Check whether the net lands before Queen of Pain Blinks.", "Проверь, попадёт ли сетка до Blink Квопы."),
        },
        {
            id: "mixed",
            title: text("All five opponents", "Все пять противников"),
            step: text("Use several clones against all five opponents.", "Зайди несколькими Мипо против всей пятёрки."),
            result: text("Watch how saves interrupt the combo under pressure.", "Посмотри, когда сейв прерывает комбо."),
        },
    ];
    let pendingLaunch = null;
    let verifyLoadout = null;
    let botWait = null;
    const readyByRole = new Map();
    const readRoster = () => readyByRole.size;
    const verifiedAI = text("Original bot scripts confirmed: all 5 opponents reported ready.",
        "Оригинальные сценарии подтверждены: ответили все 5 врагов.");
    const verified = text("4 allied and 5 enemy bot slots confirmed.", "Подтверждено: 4 союзных и 5 вражеских ботов.");
    const incomplete = text("The bot roster is incomplete. Use Lobby diagnostics.", "Состав ботов неполный. Нажми «Диагностика локалки».");
    const filesReady = text("Server request sent. Check the Dota console for the result.", "Запрос отправлен. Подтверждение смотри в консоли Dota.");
    const disabled = text("Console commands are unavailable in Melonity or Safe Mode is active.", "Команды консоли недоступны или включён Safe Mode.");
    let notice = null;
    let font = null;
    let nextUpdate = 0;
    function notify(body, milliseconds = 3200) {
        notice = { body, expires: Date.now() + milliseconds };
        Log.Write("[MeepoBotTests] " + (Menu.GetLocale() === "ru" ? body.ru : body.en));
    }
    function getConVar(name) {
        try {
            const value = ConVar.GetValue(name);
            return ["number", "string", "boolean"].includes(typeof value) ? value : null;
        }
        catch {
            return null;
        }
    }
    function flag(name, expected) {
        const value = getConVar(name);
        return value === expected || value === String(expected) ||
            value === Boolean(expected) || value === String(Boolean(expected));
    }
    function canStartFromMenu() {
        try {
            // Call this only in the launch button handler. Some builds log a TODO per call.
            return Matchmaking.GetLobbyData() == null && !Engine.IsSearchMatch();
        } catch { return false; }
    }
    function mapInfo() {
        let raw;
        try { raw = Engine.GetMapName(); } catch {}
        const normalized = String(raw ?? "").trim().replace(/^["']|["']$/g,"")
            .replace(/\\/g,"/").replace(/\/+$/,"").toLowerCase();
        if (!normalized || /^(?:unknown|<unknown>|<none>|none|null|undefined)$/.test(normalized)) {
            return {kind:"empty", raw};
        }
        const leaf = normalized.split("/").pop();
        return {kind:/^dota(?:\.(?:vmap(?:_c)?(?:\.vpk)?|vpk|bsp))?$/.test(leaf)?"dota":"other",raw};
    }
    function allPick() {
        try { return GameRules.GetGameMode() === 1; } catch { return false; }
    }
    function inspectLocal() {
        try {
            if (!Engine.IsInGame()) return "no_map";
            const map = mapInfo();
            if (map.kind==="other") return "wrong_map";
            if (map.kind==="empty" && !allPick()) return "map_unreadable";
            if (!flag("sv_cheats",1)) return getConVar("sv_cheats") == null ? "cheats_unreadable" : "cheats_off";
            let id;
            try { id=GameRules.GetMatchID(); } catch {}
            const zero = id === 0n || id === 0 || id === "0";
            if (id != null && !zero) return "online_match";
            if (!zero && !flag("sv_lan",1)) return "host_unconfirmed";
            if (flag("dota_bot_match_use_matchmaking",1)) return "bot_matchmaking";
            return "ok";
        } catch { return "api_error"; }
    }
    const isLocalTest = () => inspectLocal() === "ok";
    const reason = {
        search:text("Match search is active.","Идёт поиск матча."),
        no_map:text("No Dota map is loaded yet.","Карта Dota ещё не загружена."),
        wrong_map:text("The current map is not dota.","Загружена не карта dota."),
        map_unreadable:text("Melonity did not report the map name and All Pick is not confirmed.",
            "Melonity не вернул имя карты, а режим All Pick ещё не подтверждён."),
        cheats_off:text("This local session has sv_cheats off.","В этой локалке выключены читы (sv_cheats)."),
        cheats_unreadable:text("Melonity cannot read sv_cheats yet.","Melonity пока не видит sv_cheats."),
        online_match:text("The game has an online match ID.","У матча обычный сетевой ID."),
        host_unconfirmed:text("Could not verify this is a local server.","Не удалось подтвердить, что сервер локальный."),
        bot_matchmaking:text("Bot matchmaking is enabled.","Включён подбор игроков для матча с ботами."),
        api_error:text("Local session state could not be read.","Не удалось прочитать состояние локальной игры."),
        local_player:text("Melonity has not exposed your player slot.","Melonity пока не видит твой слот игрока."),
        other_player:text("This test requires one human only.","В сессии есть другой человек или неподтверждённый слот."),
        hero:text("Meepo has not been selected.","Локальная карта есть. Выбери Мипо."),
    };
    function roster() {
        const cause=inspectLocal();
        const r = { valid:false, allies:0, enemies:0, picked:0, humans:0, cause };
        if (cause !== "ok") return r;
        try {
            const me=EntitySystem.GetLocalPlayer(), players=EntitySystem.GetPlayersList();
            const tSelf=me?.GetTeamNum();
            if (!me || (tSelf!==2 && tSelf!==3) || !Array.isArray(players) ||
                !players.some(p=>p && p.GetIndex()===me.GetIndex())) return {...r,cause:"local_player"};
            const heroIds=new Set(), slots=new Map();
            for(const p of players) {
                if (!p || p.GetIndex()===me.GetIndex() || (p.IsValid && !p.IsValid())) continue;
                const id=p.GetPlayerID(), team=p.GetTeamNum();
                if (slots.has(id)) {
                    if (slots.get(id)===p.GetIndex()) continue;
                    return {...r,cause:"other_player",humans:r.humans+1};
                }
                slots.set(id,p.GetIndex());
                if (p.IsFakeClient()!==true || (team!==2 && team!==3)) { r.humans++; continue; }
                if (team===tSelf) r.allies++; else r.enemies++;
                const h=p.GetAssignedHero();
                if (h && h.GetTeamNum()===team && !heroIds.has(h.GetIndex())) {
                    heroIds.add(h.GetIndex()); r.picked++;
                }
            }
            return {...r,valid:true,cause:r.humans?"other_player":"ok"};
        } catch { return {...r,cause:"api_error"}; }
    }
    function fullRoster(r = roster()) {
        return r.valid && !r.humans && r.allies === 4 && r.enemies === 5 && r.picked === 9;
    }
    function testHero(r = roster()) {
        if (!r.valid || r.humans) return null;
        const hero = EntitySystem.GetLocalHero();
        return hero?.GetUnitName() === MEEPO ? hero : null;
    }
    function blocker(r=roster()) {
        if (r.cause==="wrong_map") {
            const raw=JSON.stringify(String(mapInfo().raw ?? "")).slice(0,160);
            return text("Melonity reports another map: "+raw,"Имя карты по Melonity: "+raw+"; ожидалось dota.");
        }
        return reason[r.cause] || reason.hero;
    }
    function launchAvailable() {
        return !pendingLaunch && !Engine.IsInGame();
    }
    function execute(command) {
        try {
            if (Engine.IsSafeMode() || !Engine.IsExecuteCommandEnabled()) {
                notify(disabled);
                return false;
            }
            for (const line of Array.isArray(command) ? command : [command]) {
                Engine.ExecuteCommand(line);
            }
            return true;
        } catch (error) {
            Log.Write("[MeepoBotTests] " + String(error));
            notify(message.consoleUnavailable);
            return false;
        }
    }
    function runTestCommand(command, completion = filesReady) {
        const r=roster();
        if (!testHero(r)) { notify(blocker(r)); return false; }
        if (!execute(command)) return false;
        notify(completion);
        return true;
    }
    function receiveReady(event) {
        const match = /^meepotest_ready_v1 (willow|lina|shaker|legion|qop)$/.exec(event?.messageText ?? "");
        if (!match) return;
        const r = roster(), me = EntitySystem.GetLocalPlayer();
        if (!r.valid || r.humans || !me) return;
        const entry = scenarios.find(e=>e.id===match[1]);
        const p = EntitySystem.GetPlayersList().find(x=>x && x.GetPlayerID()===event.sourcePlayerID);
        if (!p || p.IsFakeClient()!==true || p.GetTeamNum()===me.GetTeamNum() ||
            p.GetAssignedHero()?.GetUnitName()!=="npc_dota_hero_"+entry.enemy) return;
        if (!readyByRole.has(entry.id)) {
            readyByRole.set(entry.id,p.GetPlayerID());
            Log.Write("[MeepoBotTests] original Lua " + entry.id + ": " + readyByRole.size + "/5");
        }
    }
    function server(name) {
        const r = roster();
        if (!testHero(r)) { notify(blocker(r)); return; }
        if (name!=="status" && !fullRoster(r)) { notify(incomplete); return; }
        if (name === "off" || scenarios.some(e=>e.id===name)) {
            const opponents = new Set(scenarios.filter(e=>e.enemy).map(e=>"npc_dota_hero_"+e.enemy));
            const actual=enemyHeroNames();
            if (actual.length!==5 || new Set(actual).size!==5 || actual.some(h=>!opponents.has(h))) {
                notify(text("The five enemy heroes do not match the scenario.", "Вражеские герои не совпали с оригинальной пятёркой."));
                showEnemyRoster(actual);
                return;
            }
            runTestCommand('say "!meepotest '+name+'"',text(
                "Scenario sent. Look for its name in the Dota console.",
                "Сценарий отправлен. Подтверждение ищи в консоли Dota."));
        } else runTestCommand(SERVER_SCRIPTS + name);
    }
    function enemyHeroNames() {
        try {
            const me=EntitySystem.GetLocalPlayer(), players=EntitySystem.GetPlayersList();
            if (!me || !Array.isArray(players)) return [];
            const team=me.GetTeamNum();
            return players.filter(p=>p && p.IsFakeClient()===true &&
                (p.GetTeamNum()===2 || p.GetTeamNum()===3) && p.GetTeamNum()!==team)
                .map(p=>p.GetAssignedHero()?.GetUnitName() || null);
        } catch { return []; }
    }
    function showEnemyRoster(actual=enemyHeroNames()) {
        const names=actual.map(h=>h?.replace(/^npc_dota_hero_/,"") || "?").join(", ") || "—";
        Log.Write("[MeepoBotTests] enemy heroes: " + names);
        if (notice) {
            notice.extra=text("Enemies: "+names,"Враги: "+names);
            notice.expires=Date.now()+6500;
        }
    }
    function diagnostics() {
        const r=roster();
        const c = "allies=" + r.allies + " enemies=" + r.enemies + " picked=" + r.picked +
            " others=" + r.humans + " check=" + r.cause + " map=" + JSON.stringify(mapInfo().raw ?? "") + " original=" + readRoster() + "/5 LAN=" + flag("sv_lan",1) + " cheats=" + flag("sv_cheats",1);
        notify(text("Lobby: " + c, "Локалка: " + c), 6000);
        if (r.valid && !r.humans) showEnemyRoster();
        Log.Write("[MeepoBotTests] launch=" + (pendingLaunch?.stage ?? "idle") +
            " practice_start=" + String(getConVar("dota_bot_practice_start")) +
            " ai_game=" + String(getConVar("dota_start_ai_game")) +
            " forced=" + String(getConVar("dota_bot_force_pick")));
    }
    function populate() {
        const r=roster();
        if (!r.valid || r.humans) { notify(blocker(r)); return; }
        if (r.allies===4 && r.enemies===5) { notify(verified); return; }
        if (execute("dota_bot_populate")) {
            notify(text("Requested missing slots; checking the roster.","Дозаполнение запрошено, проверяю слоты."));
            const now=Date.now();
            botWait={at:now+10000, refill:0, aiAt:now+180000};
        }
    }
    function hasShard(hero) {
        return hero.GetModifier(SHARD) != null;
    }
    function prepareMeepo() {
        const hero = testHero();
        if (!hero) {
            notify(blocker());
            return;
        }
        const selected = EntitySystem.GetLocalPlayer()?.GetSelectedUnits();
        if (selected?.length !== 1 || selected[0].GetIndex() !== hero.GetIndex()) {
            notify(message.selectMain);
            return;
        }
        const commands = ["dota_dev hero_maxlevel"];
        for (const name of TEST_ITEMS) {
            if (!hero.HasItem(name, true))
                commands.push("dota_create_item " + name);
        }
        if (!hasShard(hero))
            commands.push("dota_create_item item_aghanims_shard");
        if (!hero.HasAghanimScepter())
            commands.push("dota_create_item item_ultimate_scepter_2");
        if (execute(commands)) {
            verifyLoadout = { heroIndex: hero.GetIndex(), at: Date.now() + 1250 };
            notify(message.setupSent);
        }
    }
    function botSettingsReady() {
        return getConVar("dota_bot_force_pick") != null &&
            getConVar("dota_bot_level") != null && getConVar("dota_bot_practice_start") != null;
    }
    function launchCommands() {
        const picks = ALLIES.concat(scenarios.flatMap(({ enemy }) => enemy ? [enemy] : []));
        return [
            "sv_lan 1",
            "sv_cheats 1",
            "dota_bot_match_use_matchmaking 0",
            "dota_bot_practice_script 0",
            "dota_bot_practice_gamemode 1",
            "dota_bot_practice_team 0",
            "dota_bot_practice_select_hero " + MEEPO_ID,
            "dota_bot_force_pick " + picks.map(name => "npc_dota_hero_" + name).join(","),
            "dota_bot_force_pick_slot " + picks.map((_, index) => index + 1).join(","),
            "dota_bot_practice_start 1",
            "dota_start_ai_game 1",
            "dota_bot_level 30",
            "dota_default_gold 32000",
            "dota_easybuy 1",
        ];
    }
    function bootstrapState() {
        try {
            if (!Engine.IsInGame()) return "no_map";
            const map=mapInfo();
            if (map.kind==="other") return "wrong_map";
            if (map.kind==="empty" && !allPick() && pendingLaunch?.stage!=="base") return "map_unreadable";
            let id;
            try { id=GameRules.GetMatchID(); } catch {}
            const zero=id===0n || id===0 || id==="0";
            if (id!=null && !zero) return "online_match";
            if (!zero && !flag("sv_lan",1)) return "host_unconfirmed";
            const me=EntitySystem.GetLocalPlayer(), players=EntitySystem.GetPlayersList();
            if (!Array.isArray(players)) return "local_player";
            if (players.some(p=>p && (!me || p.GetIndex()!==me.GetIndex()) &&
                (!p.IsValid || p.IsValid()) && p.IsFakeClient()!==true)) return "other_player";
            return "ok";
        } catch { return "api_error"; }
    }
    function sendLaunch(lines, mapCommand) {
        return execute([...lines,mapCommand].join("; "));
    }
    function launchLocal() {
        if (!launchAvailable() || !canStartFromMenu()) { notify(message.busy); return; }
        const warm = botSettingsReady();
        readyByRole.clear();
        const base = ["sv_lan 1","sv_cheats 1","dota_bot_match_use_matchmaking 0",
            "dota_bot_practice_start 0","dota_start_ai_game 0"];
        pendingLaunch={stage:warm?"bots":"base",expires:Date.now()+90000,confirmAt:0,sawExit:warm};
        if (!sendLaunch(warm ? launchCommands() : base,"map dota")) { pendingLaunch=null; return; }
        notify(warm ? message.starting : text("Opening local map (step 1/2).","Открываю локальную карту (1/2)."));
    }
    function continueLaunch(now) {
        const launch = pendingLaunch;
        if (!launch) return;
        const cause=bootstrapState();
        if (cause==="search" || cause==="online_match" || cause==="other_player" || now>=launch.expires) {
            pendingLaunch=null;
            notify(text("Launch stopped at stage "+launch.stage+" ("+cause+").",
                "Запуск остановлен: этап "+launch.stage+", причина "+cause+"."),6500);
            return;
        }
        if (cause!=="ok") {
            if (cause==="no_map" && launch.stage==="bots") launch.sawExit=true;
            if (launch.stage==="base") launch.confirmAt=0;
            return;
        }
        if (launch.stage==="base") {
            // Console-variable readback is not needed to enqueue this second launch.
            if (!launch.confirmAt) { launch.confirmAt=now+800; return; }
            if (now < launch.confirmAt) return;
            pendingLaunch={stage:"bots",expires:now+90000,sawExit:false};
            if (!sendLaunch(launchCommands(),"changelevel dota")) pendingLaunch=null;
            else notify(text("Starting bot practice (step 2/2).","Перезапускаю карту с ботами (2/2)."));
        } else if (launch.stage==="bots" && (launch.sawExit || launch.sawHero) && testHero()) {
            pendingLaunch=null;
            botWait={at:now+14000,refill:now+1800,aiAt:now+180000};
        }
    }
    const menuRoot = [SCRIPT_NAME, "Local test"];
    const startPath = [...menuRoot, "1. Setup"];
    const scenarioPath = [...menuRoot, "2. Scenarios"];
    const preparationPath = [...menuRoot, "Bot tools"];
    const guidePath = [...menuRoot, "Help and diagnostics"];
    const extras = [];
    const cardTail = new Map();
    function card(path, option) {
        const previous=cardTail.get(path);
        try {
            if (previous) previous.MergeWithNext?.();
            else option.SetColumn?.(path===scenarioPath || path===guidePath ? 1 : 0);
        } catch (_) {}
        cardTail.set(path,option);
        return option;
    }
    const images = {
        hero: name => "panorama/images/heroes/icons/npc_dota_hero_"+name+"_png.vtex_c",
        item: name => "panorama/images/items/"+name+"_png.vtex_c",
        spell: name => "panorama/images/spellicons/"+name+"_png.vtex_c",
    };
    function icon(option, path) {
        try { option.SetImage?.(path); } catch (_) { /* Text-only fallback */ }
        return option;
    }
    function setTip(option, hint) {
        return option.SetTip(hint.en, "en").SetTip(hint.ru, "ru");
    }
    function hover(option,hint) {
        return option.SetTip2(hint.en,"en").SetTip2(hint.ru,"ru");
    }
    function button(path, title, hint, action, imagePath) {
        const option=card(path,hover(Menu.AddButton(path,title.en,action).SetNameLocale("ru",title.ru),hint));
        if (imagePath) icon(option,imagePath);
        if (path===preparationPath || path===guidePath) extras.push(option);
        return option;
    }
    const launchButton=button(startPath,text("Start local test","Запустить лобби 5×5"),
        text("Start from Dota's main menu. On a cold start, wait for step 2/2.",
             "Нажми из главного меню Dota. При первом запуске дождись этапа 2/2."),launchLocal,images.hero("meepo"));
    const prepareButton=button(startPath,text("Prepare Meepo","Выдать Мипо уровень и предметы"),
        text("After picking Meepo, select only the main hero. Gives max level and the practice loadout.",
             "После пика выдели только главного Мипо. Кнопка выдаёт максимальный уровень и тестовые предметы."),prepareMeepo,images.item("blink"));
    const showExtras=card(startPath,Menu.AddToggle(startPath,"Show extra controls",false)
        .SetNameLocale("ru","Показать инструменты и диагностику"));
    const status=card(startPath,Menu.AddLabel(startPath,"Lobby status").SetNameLocale("ru","Состояние лобби"));
    const teamsLabel=card(startPath,Menu.AddLabel(startPath,"Practice teams (fan preset)")
        .SetNameLocale("ru","Команды в тесте (фан-пресет)"));
    setTip(teamsLabel,text("Radiant: Team Spirit (TI10) · Dire: NAVI (TI 2011)",
        "Свет: Team Spirit (TI10) · Тьма: NAVI (TI 2011)"));
    hover(teamsLabel,text("Team labels are cosmetic. For bot nicknames in the scoreboard, use Local Dev Script.",
        "Названия для оформления. Для ников в таблице счёта используй Local Dev Script."));
    const spellByScene={willow:"dark_willow_cursed_crown",lina:"lina_light_strike_array",shaker:"earthshaker_echo_slam",
        legion:"legion_commander_duel",qop:"queenofpain_blink",mixed:"meepo_poof"};
    const scenarioName=text("Scenario","Выбор сценария");
    const scenarioHint=text("Pick one icon; then click Start selected scenario.",
        "Выбери одну иконку, затем нажми «Запустить выбранный сценарий».");
    const scenarioImages=scenarios.map(entry=>images.spell(spellByScene[entry.id]));
    const oneHot=i=>scenarios.map((_,j)=>i===j);
    let visualGrid=null;
    try {
        visualGrid=Menu.AddMultiSelect?.(scenarioPath,scenarioName.en,scenarioImages,oneHot(0)) ?? null;
    } catch (_) {}
    const scenario=card(scenarioPath,hover((visualGrid ||
        Menu.AddComboBox(scenarioPath,scenarioName.en,scenarios.map(s=>s.title.en),0)
            .SetComboBoxLocale("ru",scenarios.map(s=>s.title.ru)))
        .SetNameLocale("ru",scenarioName.ru),scenarioHint));
    const selectedCard=card(scenarioPath,Menu.AddLabel(scenarioPath,"Selected scenario")
        .SetNameLocale("ru","Выбранный сценарий"));
    let selectedIndex=0;
    let syncingGrid=false;
    function selectedFrom(raw) {
        if (!visualGrid) return Number.isInteger(raw)&&scenarios[raw] ? raw : 0;
        if (!Array.isArray(raw)) return selectedIndex;
        const active=scenarios.map((_,i)=>i).filter(i=>raw[i]===true);
        if (active.length===1) return active[0];
        if (active.length===2 && active.includes(selectedIndex))
            return active.find(i=>i!==selectedIndex);
        return selectedIndex; // Ignore disable-all and bulk selects.
    }
    function syncScenario(raw) {
        if (syncingGrid) return;
        selectedIndex=selectedFrom(raw);
        if (visualGrid && Array.isArray(raw) &&
            (raw.length!==scenarios.length || oneHot(selectedIndex).some((v,i)=>raw[i]!==v))) {
            syncingGrid=true;
            try { visualGrid.SetValue(oneHot(selectedIndex)); } finally { syncingGrid=false; }
        }
        const chosen=scenarios[selectedIndex];
        icon(selectedCard,images.hero(chosen.enemy || "meepo"));
        setTip(selectedCard,chosen.title);
        hover(selectedCard,text(chosen.step.en+" "+chosen.result.en,chosen.step.ru+" "+chosen.result.ru));
        try { selectedCard.SetTip2Image?.(scenarioImages[selectedIndex]); } catch (_) {}
    }
    scenario.OnChange(({newValue})=>syncScenario(newValue),true);
    const applyButton=button(scenarioPath,text("Start selected scenario","Запустить выбранный сценарий"),
        text("Starts the scenario selected above.", "Запускает сценарий из списка выше."),()=>{
            const entry=scenarios[selectedIndex];
            if(entry) server(entry.id);
        });
    const stopButton=button(scenarioPath,text("Stop bots","Завершить текущий сценарий"),
        text("Ends the current scenario. Active bots return to base.", "Завершает сценарий. Активные боты отходят на базу."),()=>server("off"));
    const lobbyButtons=[
        prepareButton,
        button(preparationPath,text("Restore health, mana and cooldowns","Восстановить HP, ману и КД"),text("Refreshes units so the same test can be repeated.","Восстанавливает юнитов, чтобы повторить тот же тест."),()=>runTestCommand("dota_dev hero_refresh",message.setupSent)),
        button(guidePath,text("Verify server Lua","Проверить загрузку Lua"),filesReady,()=>server("status")),
    ];
    const commands5v5=[
        button(preparationPath,text("Level up bots","Выдать ботам уровень и золото"),text("Gives bots levels and gold for their test builds.","Даёт ботам уровни и золото на тестовые сборки."),()=>server("boost")),
        button(preparationPath,text("Sideline allied bots","Отправить союзных ботов на фонтан"),text("Returns allied bots to their fountain.","Союзники возвращаются на фонтан."),()=>server("hold_allies")),
        button(preparationPath,text("Respawn opponents","Возродить противников"),text("Respawns fallen test opponents.","Возрождает погибших тестовых противников."),()=>server("respawn")),
        button(preparationPath,text("Equip opponents","Выдать предметы противникам"),text("Grants the opponents their test item builds.","Выдаёт противникам предметы из тестовых сборок."),()=>server("give_items")),
        button(preparationPath,text("Give Meepo gold","Выдать Мипо 32 000 золота"),filesReady,()=>server("playergold")),
    ];
    const scenarioButtons=[applyButton,stopButton,
        button(preparationPath,text("All five attack","Быстрый запуск: все пять врагов"),filesReady,()=>server("mixed"))];
    button(guidePath,text("Original bot lobby setup","Если сценарии не запускаются"),
        text("Use Local Host, enable cheats and choose Local Dev Script for both teams.",
             "Запусти Local Host с читами и выбери Local Dev Script для обеих команд."),
        ()=>notify(text("In Dota: Local Host, cheats, fill bot slots, Local Dev Script on both teams; pick Meepo.",
                        "В Dota: Local Host, читы, заполнение ботами и Local Dev Script обеим командам; выбери Мипо."),9000));
    const populateButton=button(guidePath,text("Populate missing slots","Дозаполнить пустые места"),incomplete,populate);
    button(guidePath,text("Lobby diagnostics","Диагностика локалки"),text("Prints real bot slots and launch parameters.","Печатает реальные слоты ботов и параметры запуска."),diagnostics);
    const toggleDetails=()=>{ for(const option of extras) option.SetHidden(!showExtras.GetValue()); };
    showExtras.OnChange(toggleDetails);
    toggleDetails();
    Menu.SetPathLocale(startPath,"ru",["Тесты Мипо","Локальный тест","1. Запуск и подготовка"]);
    Menu.SetPathLocale(scenarioPath,"ru",["Тесты Мипо","Локальный тест","2. Сценарии"]);
    Menu.SetPathLocale(preparationPath,"ru",["Тесты Мипо","Локальный тест","Инструменты"]);
    Menu.SetPathLocale(guidePath,"ru",["Тесты Мипо","Локальный тест","Помощь и диагностика"]);
    try { Menu.SetImage?.([SCRIPT_NAME],images.hero("meepo")); } catch (_) {}
    let previousStatus = null;
    let previousTestReady = null;
    let previousLaunchReady = null;
    let previousRosterReady = null;
    let previousAIReady = null;
    let previousCanFill = null;
    function update() {
        const now = Date.now();
        if (now < nextUpdate)
            return;
        nextUpdate = now + 200;
        continueLaunch(now);
        const r=roster(), hero=testHero(r), rosterReady=hero!=null && fullRoster(r);
        const aiReady=rosterReady && readRoster()===5;
        if (!hero && !pendingLaunch) { readyByRole.clear(); }
        const canFill=r.valid && !r.humans;
        if (previousCanFill!==canFill) { populateButton.SetDisabled(!canFill); previousCanFill=canFill; }
        if (botWait) {
            if (!canFill) botWait=null;
            else if (aiReady) { botWait=null; notify(verifiedAI); }
            else if (rosterReady && now>=botWait.aiAt) { botWait=null; }
            else if (!rosterReady && now>=botWait.at) { botWait=null; notify(incomplete); }
            else if (botWait.refill && now>=botWait.refill) {
                botWait.refill=0;
                if (r.allies < 4 || r.enemies < 5) execute("dota_bot_populate");
            }
        }
        if (verifyLoadout && (!hero || hero.GetIndex() !== verifyLoadout.heroIndex))
            verifyLoadout = null;
        if (hero && verifyLoadout && now >= verifyLoadout.at) {
            verifyLoadout = null;
            const complete = hasShard(hero) && hero.HasAghanimScepter() && TEST_ITEMS.every(name => hero.HasItem(name, true));
            notify(complete ? message.loadoutReady : message.loadoutCheck);
        }
        const canLaunch = launchAvailable();
        if (previousLaunchReady !== canLaunch) {
            launchButton.SetDisabled(!canLaunch);
            previousLaunchReady = canLaunch;
        }
        const testReady = hero != null;
        if (previousTestReady !== testReady) {
            for (const control of lobbyButtons)
                control.SetDisabled(!testReady);
            previousTestReady = testReady;
        }
        if (previousRosterReady !== rosterReady) {
            for (const control of commands5v5) control.SetDisabled(!rosterReady);
            previousRosterReady=rosterReady;
        }
        // The extra readiness messages are diagnostics, not required by the original Lua.
        if (previousAIReady !== rosterReady) {
            for (const control of scenarioButtons) control.SetDisabled(!rosterReady);
            previousAIReady=rosterReady;
        }
        const currentStatus = pendingLaunch ? message.starting : aiReady ? verifiedAI :
            rosterReady ? verified : testReady ? incomplete : blocker(r);
        if (previousStatus !== currentStatus) {
            setTip(status, currentStatus);
            previousStatus = currentStatus;
        }
    }
    const script = {
        OnScriptLoad() {
            update();
            Log.Write("[MeepoBotTests] Menu registered");
        },
        OnChatMessage: receiveReady,
        OnGameStart() { if (pendingLaunch?.stage==="bots") pendingLaunch.sawHero=true; },
        OnGameEnd() {
            if (pendingLaunch?.stage==="bots") pendingLaunch.sawExit=true;
            verifyLoadout = null;
            botWait = null;
            readyByRole.clear();
            nextUpdate = 0;
        },
        OnUpdate: update,
        OnDraw() {
            update();
            if (!notice || Date.now() >= notice.expires)
                return;
            font ??= Renderer.LoadFont("Tahoma", 19, Enum.FontWeight.MEDIUM, Enum.FontFlags.OUTLINE);
            const [width, height] = Renderer.GetScreenSize();
            Renderer.SetDrawColor(Color.WHITE);
            const ru = Menu.GetLocale() === "ru", y=height*0.16;
            Renderer.DrawTextCentered(font,width/2,y,ru?notice.body.ru:notice.body.en);
            if (notice.extra)
                Renderer.DrawTextCentered(font,width/2,y+24,ru?notice.extra.ru:notice.extra.en);
        },
    };
    RegisterScript(script, SCRIPT_NAME);
})();
