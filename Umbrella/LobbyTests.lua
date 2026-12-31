local qLocalization = (function()
	local lib = {}

	local a = function(...)
		return ...
	end

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers
	do
		helpers = {
			resolve = a(function(root, path)
				if type(path) ~= "string" or path == "" or path:sub(1, 1) == "." or path:sub(-1) == "." or path:find("..", 1, true) then
					return nil
				end

				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return nil
					end

					root = root[key]
				end

				if type(root) == "string" then return root end
				return nil
			end),

			is_object = a(function(value)
				return type(value) == "table" or type(value) == "userdata"
			end),

			has_method = a(function(object, name)
				return helpers.is_object(object) and type(object[name]) == "function"
			end),

			is_menu_object = a(function(value)
				return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
			end),

			is_list = a(function(value)
				if type(value) ~= "table" or #value == 0 then
					return false
				end

				for i = 1, #value do
					if type(value[i]) ~= "string" then
						return false
					end
				end

				return true
			end),

			is_indexed_list = a(function(object)
				return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
			end),
		}
	end

	function lib.new(translations)
		local languages = {}

		for i, name in ipairs(state.lang and state.lang:List() or {}) do
			local code = name:match("%a+")
			if code then languages[i - 1] = code end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
			targets = setmetatable({}, { __mode = "k" }),
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

					local code = localization.languages[language_index]
					if not code then return "en" end
					if localization.translations[code] then return code end
					code = code:lower()
					if localization.translations[code] then return code end
					code = code:sub(1, 2)
					return localization.translations[code] and code or "en"
				end),

				localize = a(function(path, language_index)
					if type(path) ~= "string" then
						return path
					end

					local language = methods.get_language(language_index)

					return helpers.resolve(localization.translations[language], path)
						or helpers.resolve(localization.translations.en, path)
						or path
				end),

				has = a(function(path)
					if type(path) ~= "string" or path == "" then return false end
					for _, dictionary in pairs(localization.translations) do
						if helpers.resolve(dictionary, path) ~= nil then return true end
					end
					return false
				end),

				localize_items = a(function(items, language_index)
					local result, localized = {}, false

					for i = 1, #items do
						local value = items[i]

						if methods.has(value) then
							result[i] = methods.localize(value, language_index)
							localized = true
						else
							result[i] = value
						end
					end

					return result, localized
				end),

				apply = a(function(object, kind, path, language_index)
					if kind == "label" then
						if methods.has(path) then
							object:ForceLocalization(methods.localize(path, language_index))
						end
					elseif kind == "tooltip" then
						object:ToolTip(methods.localize(path, language_index))
					elseif kind == "items" then
						local value = object:Get()

						object:Update((methods.localize_items(path, language_index)))
						object:Set(value)
					end
				end),

				track = a(function(object, kind, path, apply_now)
					local record = localization.objects[object]

					if path == nil then
						if record then
							record[kind] = nil
							if next(record) == nil then localization.objects[object] = nil end
						end
						return
					end

					if record == nil then
						record = {}
						localization.objects[object] = record
					end

					record[kind] = path

					if apply_now then
						methods.apply(object, kind, path)
					end
				end),

				register = a(function(object, path)
					object = localization.targets[object] or object
					if type(path) ~= "string" or path == "" or not helpers.has_method(object, "ForceLocalization") then
						return
					end

					methods.track(object, "label", path, true)
				end),

				update = a(function(language_index)
					for object, record in pairs(localization.objects) do
						for kind, path in pairs(record) do
							methods.apply(object, kind, path, language_index)
						end
					end
				end),

				wrap = a(function(target, bind_self)
					if not helpers.is_object(target) then
						return target
					end
					target = localization.targets[target] or target

					local proxy

					proxy = setmetatable({}, {
						__index = function(_, key)
							local member = target[key]

							if type(member) ~= "function" then
								return member
							end

							return function(...)
								local args = table.pack(...)

								if bind_self and args[1] == proxy then
									table.move(args, 2, args.n, 1)
									args[args.n] = nil
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths, setter_path
								local update_items = key == "Update" and helpers.is_indexed_list(target)

								if setters[key] then
									if methods.has(args[1]) then
										setter_path = args[1]
										args[1] = methods.localize(args[1])
									end
								else
									local name_index = bind_self and 1 or args.n

									if methods.has(args[name_index]) then
										name_path = args[name_index]
									end

									local items_index

									if key == "Combo" then
										items_index = 2
									elseif update_items then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = table.move(args[items_index], 1, #items, 1, {})
											args[items_index] = items
										end
									end
								end

								local results

								if bind_self then
									results = table.pack(member(target, table.unpack(args, 1, args.n)))
								else
									results = table.pack(member(table.unpack(args, 1, args.n)))
								end

								if setters[key] and args.n > 0 then
									methods.track(target, setters[key], setter_path, false)
								elseif update_items and args.n > 0 then
									methods.track(target, "items", item_paths, false)
									item_paths = nil
								end

								for i = 1, results.n do
									local result = results[i]

									if helpers.is_menu_object(result) then
										if name_path then
											methods.register(result, name_path)
										end

										if item_paths then
											methods.track(result, "items", item_paths, false)
											item_paths = nil
										end

										results[i] = methods.wrap(result, true)
									end
								end

								if item_paths then
									methods.track(target, "items", item_paths, false)
								end

								return table.unpack(results, 1, results.n)
							end
						end,

						__newindex = function(_, key, value)
							target[key] = value
						end,
					})

					localization.targets[proxy] = target
					return proxy
				end),
			}
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,

			Get = methods.localize,
			Localize = methods.localize,

			Update = methods.update,
			Register = methods.register,

			Wrap = methods.wrap,

			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()

			for methods in pairs(state.instances) do
				methods.update(language_index)
			end
		end, true)
	end

	return lib
end)()

local localization = qLocalization.new({
	en = {
		lt_settings = "Lobby settings",
		lt_b_wait = "Wait for the previous command to finish",
		lt_hold_fail = "Could not send allies back to base",
		lt_build = "Dota client version",
		dl_priority = "Umbrella test · Move > Blink > Dig",
		dl_main = "Main Meepo only",
		dl_unverified = "Exposure unconfirmed",
		dl_clear = "Clear results",
		lt_lab_page = "Meepo drills",
		dl_native = "Umbrella",
		dl_ours = "OpenAI Five",
		dl_cosmic = "Cosmic Horrors",
		dl_grasp = "Eldritch Grasp",
		dl_mass = "The Howling Mass",
		dl_setup = "Setup",
		dl_results = "Results",
		dl_mode = "Mode",
		dl_control = "No dodgers",
		dl_both = "Both",
		dl_spell = "Ability",
		dl_count = "Casts",
		dl_start = "Start",
		dl_stop = "Stop and restore",
		dl_idle = "Ready",
		dl_demo = "Demo only. Place controllable enemy Bex near Meepo.",
		dl_missing = "Settings or ability unavailable",
		dl_range = "Move Bex closer or heal Meepo",
		dl_failed = "Cast unconfirmed",
		dl_done = "Done · settings restored",
		dl_hits = "HP loss / control",
		dl_wait = "Waiting",
		dl_csv = "CSV to debug.log",
		dl_hint = "Demo only. Bex targets the nearest healthy Meepo. Wait for cooldown. Do not issue orders.",
		lt_lab_play = "Scenario",
		lt_waves = "Pause creep waves",
		lt_waves_tip = "Five-bot lobby only. New waves stop during preparation or when a drill starts. Existing creeps remain.",
		lt_rally_tip = "Team fight · equip all five to regroup at base before moving to mid. If an item is missing, repeat the grant.",
		lt_repeat = "Repeat fight",
		lt_repeat_tip = "Stop the drill, return allies, revive enemies and resume the selection. Items and cooldowns persist.",
		lt_rounds = "Round statistics",
		lt_columns = "Starts · Meepo deaths · Seconds",
		lt_death = "Last death",
		lt_empty = "No rounds started",
		lt_waiting = "Waiting for heroes",
		lt_interrupted = "Round stopped. Check Meepo and all five opponents.",
		lt_verify_tip = "Check visible enemies only. Missing items appear below each name.",
		lt_lab_kit = "Gear",
		lt_lab_choice = "Opponent",
		lt_lab_recipient = "Recipient",
		lt_lab_follow = "Current solo opponent",
		lt_lab_pick = "Choose one recipient for a team fight",
		lt_lab_launch = "Start selected lobby",
		lt_lab_apply = "Start scenario",
		lt_lab_off = "Stop and retreat",
		lt_lab_equip = "Equip selected opponent",
		lt_lab_all = "Equip all opponents",
		lt_lab_prepare = "Level 30 + gear for both sides",
		lt_personal = "My Meepo only · level 30 and gear",
		lt_personal_tip = "Trains skills and grants Shard and Aghanim’s Blessing. Leaves bots unchanged.",
		lt_train = "Unconfirmed skills or ability points left: %s",
		lt_lab_verify = "Check active slots",
		lt_lab_hold = "Return allies to base",
		lt_lab_respawn = "Respawn enemies",
		lt_gear = "Bot gear · %s",
		lt_shop_fail = "Practice funding unavailable. No purchase requested.",
		lt_lab_hidden = "Not visible",
		lt_lab_only = "Use your solo Meepo training lobby",
		lt_lab_switch = "This opponent needs the other lobby. Start it from the main menu.",
		lt_lab_request = "Command sent",
		lt_revive_ok = "Enemy respawn confirmed",
		lt_revive_unknown = "Respawn sent. No visible confirmation",
		lt_revive_fail = "Respawn not confirmed. Check local lobby",
		lt_lab_detail = "Funds all bots once. Only requested enemies shop. Slots are checked automatically.",
		lt_lab_guide = "Five opponents on Dire. Pick Meepo on Radiant. Arc requires a separate match as Dire.",
		lt_lab_guide2 = "Pick a drill, equip heroes, then start. Switch within the same roster.",
		lt_lab_willow = "Dark Willow · Cursed Crown",
		lt_lab_lina = "Lina · Light Strike Array",
		lt_lab_shaker = "Earthshaker · Echo Slam",
		lt_lab_legion = "Legion Commander · Duel",
		lt_lab_qop = "Queen of Pain · Blink",
		lt_lab_mixed = "Team fight · five opponents",
		lt_lab_arc = "Arc Warden · clone focus",
		lt_kbusy = "Preparing hero...",
		lt_meepo_only = "Pick Meepo first",
		lt_aborted = "Preparation stopped",
		lt_full = "No free slots. Level %s",
		lt_level_fail = "Level not confirmed: %s",
		lt_kit_missing = "Missing items: %s",
		lt_equipped = "Meepo ready. Level %s",
		lt_reached = "Current level %s",
		lt_custom = "Override version",
		lt_ready = "Ready",
		lt_check = "Checking lobby",
		lt_loaded = "Game loaded",
		lt_bad_build = "Check client version",
		lt_quick = "Meepo",
		lt_cancel = "Cancel automatic start",
		lt_recovering = "Resetting host",
		lt_creating = "Creating lobby",
		lt_moving = "Joining the selected side",
		lt_starting = "Starting game",
		lt_host_pending = "Server is still starting. Waiting for Dota",
		lt_host_wait_end = "Still waiting for the server. Check the lobby",
		lt_failed = "Dota lobby API unavailable",
		lt_busy = "Game or search active",
		lt_wrong = "Check lobby and players",
		lt_timeout = "Host did not respond",
		lt_timeout_create = "No lobby. Check version",
		lt_cancelled = "Launch cancelled",
		lt_enable = "Enable controls",
		lt_trace = "Meepo event log",


		lt_locked = "Use Demo Hero or a practice lobby with cheats enabled",
		lt_off = "Enable Lobby Tests first",
		lt_sent = "Command sent",
		lt_paused = "Unpause the game first",





	},
	ru = {
		lt_settings = "Параметры лобби",
		lt_b_wait = "Дождись завершения предыдущей команды",
		lt_hold_fail = "Не удалось отправить команду возврата на базу",
		lt_build = "Версия клиента Dota",
		dl_priority = "Тест Umbrella · Движение > Blink > Dig",
		dl_main = "Только главный Мипо",
		dl_unverified = "Воздействие не подтверждено",
		dl_clear = "Очистить результаты",
		lt_lab_page = "Тесты Meepo",
		dl_native = "Umbrella",
		dl_ours = "OpenAI Five",
		dl_cosmic = "Cosmic Horrors",
		dl_grasp = "Eldritch Grasp",
		dl_mass = "The Howling Mass",
		dl_setup = "Параметры",
		dl_results = "Результаты",
		dl_mode = "Режим",
		dl_control = "Оба выключены",
		dl_both = "Оба включены",
		dl_spell = "Способность",
		dl_count = "Число кастов",
		dl_start = "Запустить",
		dl_stop = "Стоп и возврат настроек",
		dl_idle = "Готово",
		dl_demo = "Нужен деморежим с управляемым вражеским Bex",
		dl_missing = "Проверь настройки и способности",
		dl_range = "Подведи Bex ближе или вылечи Мипо",
		dl_failed = "Каст не подтверждён",
		dl_done = "Готово · настройки возвращены",
		dl_hits = "Урон или контроль",
		dl_wait = "Ожидание",
		dl_csv = "CSV в debug.log",
		dl_hint = "Только деморежим. Bex бьёт ближайшего Мипо с HP выше 55%. Дождись отката и не отдавай приказы.",
		lt_lab_play = "Сценарий",
		lt_waves = "Остановить волны крипов",
		lt_waves_tip = "Только для пятёрки. При подготовке или запуске прекращается появление новых волн. Уже вышедшие крипы остаются.",
		lt_rally_tip = "Общий бой · после общей выдачи пятёрка собирается на базе с полными комплектами. Если не хватает предметов, повтори выдачу.",
		lt_repeat = "Повторить бой",
		lt_repeat_tip = "Остановить бой, вернуть союзников на базу, возродить врагов и запустить выбранный сценарий. Вещи и перезарядки сохраняются.",
		lt_rounds = "Статистика боёв",
		lt_columns = "Запуски · Смерти Meepo · Секунды",
		lt_death = "Последняя смерть",
		lt_empty = "Сценарии ещё не запускались",
		lt_waiting = "Ждём готовности героев",
		lt_interrupted = "Бой остановлен. Проверь Meepo и пятерых противников.",
		lt_verify_tip = "Проверяет видимых врагов. Показывает недостающие предметы по каждому герою.",
		lt_lab_kit = "Экипировка",
		lt_lab_choice = "Противник",
		lt_lab_recipient = "Кому выдать",
		lt_lab_follow = "Текущий одиночный противник",
		lt_lab_pick = "В общем бою укажи одного получателя",
		lt_lab_launch = "Создать лобби для сценария",
		lt_lab_apply = "Запустить сценарий",
		lt_lab_off = "Остановить и отвести на базу",
		lt_lab_equip = "Выдать выбранному врагу",
		lt_lab_all = "Раздать наборы всем врагам",
		lt_lab_prepare = "Уровень 30 и сборки для боя",
		lt_personal = "Только мой Meepo · 30 уровень и сборка",
		lt_personal_tip = "Прокачивает способности, выдаёт Shard и поглощённый Aghanim. Ботов не меняет.",
		lt_train = "Проверь прокачку Meepo. Осталось очков: %s",
		lt_lab_verify = "Проверить активные слоты",
		lt_lab_hold = "Вернуть союзников на базу",
		lt_lab_respawn = "Возродить врагов",
		lt_gear = "Вещи ботов · %s",
		lt_shop_fail = "Не удалось включить выдачу золота. Покупки не запускались.",
		lt_lab_hidden = "Нет обзора",
		lt_lab_only = "Нужно локальное лобби тренировки с одним игроком на Meepo",
		lt_lab_switch = "Для этого противника нужен другой состав. Создай его из главного меню.",
		lt_lab_request = "Команда отправлена",
		lt_revive_ok = "Возрождение врагов подтверждено",
		lt_revive_unknown = "Команда отправлена. Возрождение не видно",
		lt_revive_fail = "Возрождение не подтверждено. Проверь лобби",
		lt_lab_detail = "Золото получают все боты один раз. Закупаются только выбранные враги. Слоты проверяются автоматически.",
		lt_lab_guide = "Против пятёрки бери Meepo за Свет. Для Arc нужен отдельный матч за Тьму.",
		lt_lab_guide2 = "Выбери тест, подготовь героев и запусти сценарий. Внутри состава можно менять тест без перезапуска.",
		lt_lab_willow = "Dark Willow · разведение клонов",
		lt_lab_lina = "Lina · уклонение от стана",
		lt_lab_shaker = "Earthshaker · массовый Poof",
		lt_lab_legion = "Legion Commander · спасение из Duel",
		lt_lab_qop = "Queen of Pain · сетка до Blink",
		lt_lab_mixed = "Общий бой · пять противников",
		lt_lab_arc = "Arc Warden · фокус клона",
		lt_kbusy = "Подготовка героя...",
		lt_meepo_only = "Сначала выберите Meepo",
		lt_aborted = "Подготовка остановлена",
		lt_full = "Нет места. Уровень %s",
		lt_level_fail = "Уровень не подтверждён: %s",
		lt_kit_missing = "Не выданы: %s",
		lt_equipped = "Meepo готов. Уровень %s",
		lt_reached = "Текущий уровень %s",
		lt_custom = "Версия вручную",
		lt_ready = "Готово",
		lt_check = "Проверка лобби",
		lt_loaded = "Игра запущена",
		lt_bad_build = "Проверь версию Dota",
		lt_quick = "Meepo",
		lt_cancel = "Отменить автозапуск",
		lt_recovering = "Сброс ожидания хоста",
		lt_creating = "Создание лобби",
		lt_moving = "Переход в выбранную команду",
		lt_starting = "Загрузка игры",
		lt_host_pending = "Сервер запускается. Ожидаем Dota",
		lt_host_wait_end = "Загрузка затянулась. Проверь лобби",
		lt_failed = "API лобби недоступно",
		lt_busy = "Идёт игра или поиск",
		lt_wrong = "Проверь состав и лобби",
		lt_timeout = "Нет ответа хоста",
		lt_timeout_create = "Нет ответа Dota",
		lt_cancelled = "Запуск отменён",
		lt_enable = "Включить управление",
		lt_trace = "Журнал событий Мипо",


		lt_locked = "Нужно демо героя или лобби с включёнными читами",
		lt_off = "Сначала включите Lobby Tests",
		lt_sent = "Команда отправлена",
		lt_paused = "Сначала сними паузу",





	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get
local JSON = require("assets.JSON")
local protobuf = require("protobuf")
local script = {}
local ui = {}
local controls = {}
local last_command = ""

local lobby_cache = { at = 0, value = false }

local function lobby_allows_cheats()
	local now = os.time()
	if now == lobby_cache.at then return lobby_cache.value end
	local allowed = false
	if GameRules.GetLobbyObjectJson then
		local raw = GameRules.GetLobbyObjectJson()
		if type(raw) == "string" then
			local kind = raw:match('"lobby_type"%s*:%s*"?([%d%-]+)')
			local practice = tonumber(kind) == 1 or raw:match('"lobby_type"%s*:%s*"PRACTICE"') ~= nil
			allowed = practice and raw:match('"allow_cheats"%s*:%s*true') ~= nil
		end
	end
	lobby_cache.at = now
	lobby_cache.value = allowed
	return allowed
end

local function available()
	if not Engine.IsInGame() or not Heroes.GetLocal() then return false end
	if Engine.GetLevelNameShort() == "hero_demo_main" then return true end
	local cheats = ConVar.Find("sv_cheats")
	if cheats and ConVar.GetBool(cheats) then return true end
	return lobby_allows_cheats()
end

local function notify(key)
	Render.CenteredNotification(L(key), 2)
end

local LAB_TITLE = "Meepo Lab Five"
local ARC_TITLE = "Meepo Arc Warden Mid"
local K = { DEFAULT_BUILD = 7052, MSG_LOBBY_CREATE = 7038, MSG_LOBBY_SLOT = 7047 }
local launch = { stage = "idle" }

local function client_version()
	if not ui.custom:Get() then return K.DEFAULT_BUILD end
	local version = tonumber(ui.version:Get())
	if version and version > 0 and version < 4294967296 and version == math.floor(version) then return version end
end

local phases = {
	check = "lt_check", create = "lt_creating", dire = "lt_moving",
	recover = "lt_recovering", start = "lt_starting"
}
local function show_launch()
	local key = phases[launch.stage] or launch.result or "lt_ready"
	if launch.extended and launch.stage == "start" then key = "lt_host_pending" end
	local text = L(key)
	if launch.deadline then
		text = text .. " · " .. math.max(0, launch.deadline - os.time()) .. "s"
	elseif key == "lt_ready" or key == "lt_timeout_create" then
		text = text .. " · " .. tostring(launch.version or client_version() or "?")
	end
	ui.status:Name(text)
	ui.status:Visible(launch.stage ~= "idle" or launch.result ~= nil)
end

local function request_data(step)
	if step == "create" then
		return "CMsgPracticeLobbyCreate", K.MSG_LOBBY_CREATE, {
			client_version = launch.version or client_version(),
			lobby_details = {
				game_name = launch.title, server_region = 0, game_mode = launch.mode,
				lan = true, visibility = 2, allow_spectating = false, allow_cheats = true,
				fill_with_bots = true, bot_radiant = "1", bot_dire = "1",
				bot_difficulty_radiant = 4, bot_difficulty_dire = 4,
			},
		}
	end
	if step == "dire" then
		return "CMsgPracticeLobbySetTeamSlot", K.MSG_LOBBY_SLOT, { team = launch.lab and 0 or 1, slot = 1 }
	end
	return nil
end

local function prepare(step)
	if step == "create" and not (launch.version or client_version()) then return end
	local name, id, body = request_data(step)
	if not name then return end
	local packet = protobuf.encodeFromJSON(name, JSON:encode(body))
	if not packet or not packet.binary or not packet.size or packet.size < 1 then return end
	return packet, id
end

local function play_panel()
	local play = Panorama.GetPanelByName("DOTAPlay", true)
	if not play then
		local dash = Panorama.GetPanelByName("Dashboard", false)
		play = dash and dash:FindChildTraverse("Play")
	end
	if not play or play:GetPanelType() ~= "DOTAPlay" then return end
	return play
end

local function host_status()
	local play = play_panel()
	local raw = Engine.IsInLobby() and GameRules.GetLobbyObjectJson()
	local data = type(raw) == "string" and raw:find("^%s*{") and JSON:decode(raw) or {}
	local button = play and play:FindChildTraverse("PlayButton")
	return {
		state = data.state, game_state = data.game_state,
		arc = data.game_name == ARC_TITLE, lab = data.game_name == LAB_TITLE,
		meepo = data.game_name == ARC_TITLE or data.game_name == LAB_TITLE,
		members = #(data.all_members or {}),
		active = play and play:HasClass("FindingMatch"),
		local_host = play and play:HasClass("LANLobby"),
		play_visible = button and button:IsVisible(),
	}
end

local function finish(key)
	launch = { stage = "idle", result = key, version = key == "lt_timeout_create" and launch.version or nil }
	show_launch()
	ui.lab_start:Disabled(not ui.enable:Get())
	ui.cancel:Visible(false)
	if key then notify(key) end
end

local function submit(step)
	local packet, id = prepare(step)
	if not packet then finish("lt_failed") return end
	launch.stage = step
	launch.deadline = os.time() + 15
	launch.poll = os.time() + 1
	ui.lab_start:Disabled(true)
	ui.cancel:Visible(true)
	show_launch()
	GC.SendMessage(packet.binary, id, packet.size)
	protobuf.free(packet.binary)
	if step == "create" then notify("lt_creating")
	else notify("lt_moving") end
end

local function enum(value, number, label)
	return tonumber(value) == number or value == label
end

local function inspect_lobby()
	local raw = GameRules.GetLobbyObjectJson()
	if type(raw) ~= "string" or not raw:find("^%s*{") then return end
	raw = raw:gsub('("%w+_?%w*"%s*:%s*)(%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d+)', '%1"%2"')
	local data = JSON:decode(raw)
	if not data or not data.lobby_id or tostring(data.lobby_id) == "0" then return end
	if not enum(data.lobby_type, 1, "PRACTICE") or data.game_name ~= launch.title
		or not data.lan or not data.allow_cheats or not data.fill_with_bots
		or tonumber(data.game_mode) ~= launch.mode or not enum(data.visibility, 2, "DOTALobbyVisibility_Unlisted")
		or tonumber(data.bot_radiant) ~= 1 or tonumber(data.bot_dire) ~= 1
		or not enum(data.bot_difficulty_radiant, 4, "BOT_DIFFICULTY_UNFAIR")
		or not enum(data.bot_difficulty_dire, 4, "BOT_DIFFICULTY_UNFAIR") then return false end
	local members = data.all_members
	if not members or not members[1] or not data.leader_id then return end
	local me = tostring(GC.GetSteamID())
	if #members ~= 1 or tostring(data.leader_id) ~= me or tostring(members[1].id) ~= me then return false end
	local side = members[1].team
	if launch.lab then return tostring(data.lobby_id), (side == nil or enum(side, 0, "DOTA_GC_TEAM_GOOD_GUYS")), data.state end
	return tostring(data.lobby_id), enum(side, 1, "DOTA_GC_TEAM_BAD_GUYS"), data.state
end

local function native_action(recover)
	local play = play_panel()
	if not play or not play:HasClass("LANLobby") or not play:HasClass("LobbyLeaderStart") then return end
	local lobby = play:FindChildTraverse("Lobby")
	if not lobby or not lobby:HasClass("LocalPlayerIsLeader") or (not launch.lab and not lobby:HasClass("LocalPlayerOnDire")) then return end
	if play:HasClass("FindingMatch") ~= recover then return end
	local button = play:FindChildTraverse(recover and "CancelSearch" or "PlayButton")
	if not button or not button:IsVisible() or button:GetLayoutWidth() <= 0 then return end
	if not recover and play:HasClass("PlayButtonHidden") then return end
	local action = recover and "DOTACancelFindMatch" or "DOTAPlayButtonClicked"
	local ok = Engine.RunScript('$.DispatchEvent("' .. action .. '");', play)
	if not ok then finish("lt_failed") return end
	launch.stage = recover and "recover" or "start"
	launch.deadline = os.time() + (recover and 15 or 60)
	launch.poll = os.time() + 1
	ui.cancel:Visible(true)
	show_launch()
	notify(recover and "lt_recovering" or "lt_starting")
end

local function advance()
	local id, dire, state = inspect_lobby()
	if id == nil then return end
	if not id or (launch.id and launch.id ~= id) then finish("lt_wrong") return end
	launch.id = id
	if state == "SERVERSETUP" then
		if launch.stage == "check" and dire then native_action(true) end
		return
	end
	if state and not enum(state, 0, "UI") then finish("lt_wrong") return end
	if dire then
		native_action(false)
	elseif launch.stage ~= "dire" then
		submit("dire")
	end
end

local function begin(lab)
	if launch.stage ~= "idle" then return end
	if not ui.enable:Get() then notify("lt_off") return end
	if Engine.IsInGame() or Engine.CanAcceptMatch() then finish("lt_busy") return end
	if not Engine.IsInLobby() and host_status().active then finish("lt_busy") return end
	local version = client_version()
	if not version then finish("lt_bad_build") return end
	if not GC or not GC.SendMessage or not GC.GetSteamID or not GameRules.GetLobbyObjectJson then
		finish("lt_failed")
		return
	end
	launch = { lab = lab, mode = 11, title = lab and LAB_TITLE or ARC_TITLE, stage = "check", deadline = os.time() + 15, poll = os.time() + 1, version = version }
	show_launch()
	if Engine.IsInLobby() then
		ui.lab_start:Disabled(true)
		ui.cancel:Visible(true)
		advance()
	else
		submit("create")
	end
end

function script.OnUpdateEx()
	if launch.stage == "idle" then return end
	if Engine.IsInGame() then finish("lt_loaded") return end
	if not ui.enable:Get() or Engine.CanAcceptMatch() then finish("lt_cancelled") return end
	local now = os.time()
	if now >= launch.deadline then
		if launch.stage == "start" and Engine.IsInLobby() then
			local id, dire, state = inspect_lobby()
			if id and id == launch.id and dire and (state == "SERVERSETUP" or state == "RUN") then
				if launch.extended then finish("lt_host_wait_end") return end
				launch.extended, launch.deadline = true, now + 120
			end
		end
		if now >= launch.deadline then
			finish(launch.stage == "create" and "lt_timeout_create" or "lt_timeout")
			return
		end
	end
	if now < launch.poll then return end
	launch.poll = now + 1
	show_launch()
	if launch.stage == "start" then return end
	if Engine.IsInLobby() then
		launch.empty_at = nil
		advance()
	elseif launch.stage == "recover" then
		if not launch.empty_at then launch.empty_at = now end
		if now >= launch.empty_at + 2 then
			launch.id = nil
			submit("create")
		end
	end
end

local function check_packets()
	if not GC or not GC.SendMessage or not GC.GetSteamID then return false end
	for _, step in ipairs({ "create", "dire" }) do
		local packet = prepare(step)
		if not packet then return false end
		protobuf.free(packet.binary)
	end
	return true
end


local function match_state()
	return GameRules.GetGameState()
end

local function send(command, quiet)
	if not ui.enable:Get() then notify("lt_off") return end
	if not available() then notify("lt_locked") return end
	Engine.ExecuteCommand(command)
	last_command = command
	if not quiet then Render.CenteredNotification(L("lt_sent") .. " · " .. command, 1.5) end
	return true
end

local function track(widget)
	controls[#controls + 1] = widget
	return widget
end

local function tracked_button(group, key, glyph, action)
	local widget = track(group:Button(key, action))
	widget:Icon(glyph)
	return widget
end

local late = { "ultimate_scepter_2", "aghanims_shard", "power_treads", "sange_and_yasha", "swift_blink", "skadi", "butterfly" }
local job
local result = "idle"
local progress_view = { key = "lt_quick" }

local function owns(h, name)
	if name == "aghanims_shard" and NPC.HasShard(h) then return true end
	if name == "ultimate_scepter_2" then
		return NPC.HasScepter(h) and not NPC.GetItem(h, "item_ultimate_scepter", true)
			and not NPC.GetItem(h, "item_ultimate_scepter_2", true)
	end
	if NPC.GetItem(h, "item_" .. name, true) then return true end
	return false
end

local function room(h)
	for slot = 0, 8 do
		if not NPC.GetItemByIndex(h, slot) then return true end
	end
	return false
end

local function progress_text()
	if progress_view.extra then return string.format(L(progress_view.key), progress_view.extra) end
	return L(progress_view.key)
end

local function progress(key, extra)
	result = key
	progress_view = { key = key, extra = extra }
	local text = progress_text()
	ui.progress:Name(text)
	ui.progress:Visible(true)
	Render.CenteredNotification(text, 3)
end

local function start_kit(target, items)
	if job then notify("lt_kbusy") return end
	if not ui.enable:Get() then notify("lt_off") return end
	if not available() then notify("lt_locked") return end
	local h = Heroes.GetLocal()
	if items and NPC.GetUnitName(h) ~= "npc_dota_hero_meepo" then notify("lt_meepo_only") return end
	job = { hero = h, target = target, items = items, slot = 1, due = 0, skipped = {} }
	progress("lt_kbusy")
end

local function train_meepo(j, h, now)
	local points = Hero.GetAbilityPoints(h)
	if points <= 0 then return false end
	if j.wait_skill then
		local a = NPC.GetAbility(h, j.wait_skill)
		if points >= j.points and (not a or Ability.GetLevel(a) <= j.rank) then
			if now < j.timeout then return true end
			j.skipped[j.wait_skill] = true
		end
		j.wait_skill = nil
	end
	local function learn(a)
		if not a then return false end
		local name = Ability.GetName(a)
		if j.skipped[name] or Ability.GetLevel(a) >= Ability.GetMaxLevel(a) or not Ability.CanBeUpgraded(a) then return false end
		j.wait_skill, j.rank, j.points = name, Ability.GetLevel(a), points
		j.due, j.timeout = now + 0.12, now + 0.85
		Player.PrepareUnitOrders(Players.GetLocal(), Enum.UnitOrder.DOTA_UNIT_ORDER_TRAIN_ABILITY, nil,
			Vector(0, 0, 0), a, Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, h,
			false, false, false, true, "lt_meepo_train", false)
		return true
	end
	for _, name in ipairs({ "meepo_divided_we_stand", "meepo_poof", "meepo_ransack", "meepo_earthbind",
		"special_bonus_unique_meepo_poof_cast_point", "special_bonus_unique_meepo_2" }) do
		if learn(NPC.GetAbility(h, name)) then return true end
	end
	for slot = 0, 31 do
		local a = NPC.GetAbilityByIndex(h, slot)
		if a then
			local name = Ability.GetName(a)
			if name:sub(1, 14) == "special_bonus_" and name ~= "special_bonus_attributes" and learn(a) then return true end
		end
	end
	return learn(NPC.GetAbility(h, "special_bonus_attributes"))
end

local function run_kit()
	local j = job
	if not j then return end
	if not ui.enable:Get() or Heroes.GetLocal() ~= j.hero then
		job = nil
		progress("lt_aborted")
		return
	end
	local now = GameRules.GetGameTime()
	if now < j.due or GameRules.IsPaused() then return end
	if not available() then job = nil progress("lt_locked") return end
	local h = j.hero
	local level = math.floor(NPC.GetCurrentLevel(h))
	local function dispatch(command, delay)
		last_command = command
		j.due = now + delay
		Engine.ExecuteCommand(command)
	end
	if level < j.target then
        if j.before and level <= j.before then
            job = nil
            progress("lt_level_fail", level .. "/" .. j.target)
            return
        end
        j.before = level
        dispatch("dota_hero_level " .. (j.target - level), 1.5)
        return
    end
    if j.items then
		if train_meepo(j, h, now) then return end
		local kit = j.items
		while j.slot <= #kit and owns(h, kit[j.slot]) do
			j.slot = j.slot + 1
			j.pending = nil
		end
		local name = kit[j.slot]
		if name then
			if j.pending then
				if now < j.pending then j.due = now + 0.15 return end
				j.missed = (j.missed and j.missed .. ", " or "") .. (name)
				j.pending = nil
				j.slot = j.slot + 1
				return
			end
			if not room(h) and name ~= "aghanims_shard" then
				job = nil
				progress("lt_full", tostring(level))
				return
			end
			j.pending = now + 1.6
			if name == "ultimate_scepter_2" and NPC.GetItem(h, "item_ultimate_scepter", true) then
				name = "recipe_ultimate_scepter_2"
			end
			dispatch("dota_create_item item_" .. name, 0.25)
			return
		end
	end
	job = nil
	if j.missed then
		progress("lt_kit_missing", j.missed)
	elseif j.items and Hero.GetAbilityPoints(h) > 0 then
		progress("lt_train", tostring(Hero.GetAbilityPoints(h)))
	else
		progress(j.items and "lt_equipped" or "lt_reached", tostring(level))
	end
end

local Bots = { checks = {} }
do
	local function roster()
		local list = {}
		local me = Players.GetLocal()
		for _, player in ipairs(Players.GetAll() or {}) do
			local data = player ~= me and Player.GetPlayerData(player)
			if data and data.fakeClient then
				local hero = Player.GetAssignedHero(player)
				if
					hero
					and hero ~= Heroes.GetLocal()
					and Entity.IsEntity(hero)
					and not NPC.IsIllusion(hero)
					and not NPC.IsMeepoClone(hero)
				then
					local level = NPC.GetCurrentLevel(hero)
					if level and level >= 1 then
						local team = Player.GetTeamPlayer(player)
						list[#list + 1] = {
							player = player,
							id = Player.GetPlayerID(player),
							hero = hero,
							level = math.floor(level),
							gold = Player.GetTotalGold(player),
							earned = team and team.totalearned_gold,
							name = NPC.GetUnitName(hero):gsub("^npc_dota_hero_", ""),
							team = Entity.GetTeamNum(hero),
						}
					end
				end
			end
		end
		table.sort(list, function(a, b) return a.id < b.id end)
		return list
	end

	local function ready()
		if not ui.enable:Get() then
			notify("lt_off")
			return false
		end
		if not available() then
			notify("lt_locked")
			return false
		end
		return true
	end

	local profiles = {
		willow = { name = "dark_willow", items = {"item_arcane_boots", "item_cyclone", "item_blink", "item_force_staff", "item_aeon_disk", "item_glimmer_cape"} },
		lina = { name = "lina", items = {"item_travel_boots", "item_yasha_and_kaya", "item_ultimate_scepter", "item_blink", "item_black_king_bar", "item_dagon_5"} },
		shaker = { name = "earthshaker", items = {"item_power_treads", "item_blink", "item_black_king_bar", "item_ultimate_scepter", "item_octarine_core", "item_refresher"} },
		legion = { name = "legion_commander", items = {"item_phase_boots", "item_blade_mail", "item_blink", "item_black_king_bar", "item_assault", "item_ultimate_scepter"} },
		qop = { name = "queenofpain", items = {"item_power_treads", "item_yasha_and_kaya", "item_ultimate_scepter", "item_black_king_bar", "item_shivas_guard", "item_octarine_core"} },
		arc = { name = "arc_warden", items = {"item_travel_boots", "item_mjollnir", "item_bloodthorn", "item_hurricane_pike", "item_black_king_bar", "item_sheepstick"} },
	}
	local choices = { "willow", "lina", "shaker", "legion", "qop", "mixed", "arc" }
	local recipients = {"willow", "lina", "shaker", "legion", "qop", "arc"}
	local function selected()
		return choices[ui.lab_choice:Get() + 1]
	end
	local function training(choice)
		if not ready() then return false end
		local hero = Heroes.GetLocal()
		local host = host_status()
		if not hero or NPC.GetUnitName(hero) ~= "npc_dota_hero_meepo" or GameRules.GetGameMode() ~= 11
			or not host.local_host or host.members ~= 1 or not (host.lab or host.arc) then
			notify("lt_lab_only")
			return false
		end
		if choice and ((choice == "arc") ~= host.arc) then notify("lt_lab_switch") return false end
		if Entity.GetTeamNum(hero) ~= (host.arc and 3 or 2) then notify("lt_lab_only") return false end
		return true
	end

	local function inventory(key, list)
		local profile = profiles[key]
		for _, row in ipairs(list) do
			if row.name == profile.name and row.team ~= Entity.GetTeamNum(Heroes.GetLocal()) and not Entity.IsDormant(row.hero) then
				local active, missing = {}, {}
				for i = 0, 5 do
					local item = NPC.GetItemByIndex(row.hero, i)
					if item then active[Ability.GetName(item)] = true end
				end
				for _, name in ipairs(profile.items) do
					if not active[name] then missing[#missing + 1] = name:sub(6) end
				end
				return { visible = true, level = row.level, missing = missing, complete = #missing == 0, count = 6 - #missing }
			end
		end
		return { visible = false }
	end
	function Bots.lab_inventory()
		if not Engine.IsInGame() or not Heroes.GetLocal() or GameRules.GetGameMode() ~= 11 then return end
		local list, result = roster(), {}
		local arc = Entity.GetTeamNum(Heroes.GetLocal()) == 3
		for key in pairs(profiles) do
			if arc == (key == "arc") then result[key] = inventory(key, list) end
		end
		return result
	end
	local function verify()
		if not training() then return end
		local lines, results = {}, Bots.lab_inventory()
		for _, key in ipairs(choices) do
			local r = results[key]
			if r then
				local status = L("lt_lab_hidden")
				if r.visible then
					status = string.format("Lv.%d · %d/6", r.level, 6 - #r.missing)
					if not r.complete then status = status .. " · " .. table.concat(r.missing, ", ") end
				end
				lines[#lines + 1] = profiles[key].name .. " · " .. status
			end
		end
		Render.CenteredNotification(table.concat(lines, "\n"), 7)
	end
	local function waves(on)
		if not Engine.IsInGame() or not Heroes.GetLocal() or Entity.GetTeamNum(Heroes.GetLocal())~=2 then return end
		local match=GameRules.GetMatchID()
		if on and Bots.waves~=match then
			if send("dota_creeps_no_spawning_enable",true) then Bots.waves=match end
		elseif not on and Bots.waves==match then
			if send("dota_creeps_no_spawning_disable",true) then Bots.waves=nil end
		end
	end
	local function close_shop()
		local g = Bots.gear
		if g and g.changed and Engine.IsInGame() and GameRules.GetMatchID()==g.match then
			Engine.ExecuteCommand("sv_cheats 0")
			g.changed = false
		end
	end
	function Bots.clear()
		close_shop()
		Bots.gear, Bots.checks = nil, {}
	end
	local function busy()
		local g = Bots.gear
		return Bots.revive or (g and (g.changed or (g.active and not g.sent)))
	end
	local function equip(key)
		if busy() then notify("lt_b_wait") return end
		if GameRules.IsPaused() then notify("lt_paused") return end
		local cv = ConVar.Find("sv_cheats")
		if not cv then notify("lt_shop_fail") return end
		local arc = Entity.GetTeamNum(Heroes.GetLocal()) == 3
		local now = GameRules.GetGameTime()
		local g = { match=GameRules.GetMatchID(), start=now, due=now+0.3, active=true, key=key or "all", changed=not Bots.funded and not ConVar.GetBool(cv), targets={} }
		for id in pairs(profiles) do
			if (id == "arc") == arc and (not key or key == id) then
				g.targets[id] = true
				Bots.checks[id] = {visible=false}
			end
		end
		if not next(g.targets) then return end
		if Bots.gear then
			for id in pairs(Bots.gear.targets) do g.targets[id] = true end
		end
		Bots.gear = g
		if g.changed then Engine.ExecuteCommand("sv_cheats 1") end
		return true
	end
	function Bots.check_gear()
		local g = Bots.gear
		if not g then return end
		if not Engine.IsInGame() or not ui.enable:Get() or not Heroes.GetLocal() or GameRules.GetMatchID()~=g.match then Bots.clear() return end
		if GameRules.IsPaused() then
			if not g.sent then Bots.clear() notify("lt_paused") end
			return
		end
		local now = GameRules.GetGameTime()
		if now < g.due then return end
		g.due = now + (g.active and 0.4 or 1)
		if not training() then Bots.clear() return end
		if not g.sent then
			local cv = ConVar.Find("sv_cheats")
			if not Bots.funded and (not cv or not ConVar.GetBool(cv)) then
				if now-g.start > 2 then Bots.clear() notify("lt_shop_fail") end
				return
			end
			if not Bots.funded then
				waves(ui.waves:Get())
				if not send("dota_bot_give_gold 35000",true) then Bots.clear() return end
				Bots.funded = true
				close_shop()
			end
			if not send('say "!meepogear ' .. g.key .. '"', true) then Bots.clear() return end
			g.sent = now
			return
		end
		local inv = Bots.lab_inventory()
		local lines, done = {}, true
		for _,id in ipairs(choices) do
			if g.targets[id] then
				local r = inv and inv[id]
				if r and r.visible then
					r.at = now
					Bots.checks[id] = r
				end
				local last = Bots.checks[id]
				if not last.complete then done = false end
				lines[#lines+1] = profiles[id].name .. " " .. (last.count and last.count .. "/6" or L("lt_lab_hidden"))
			end
		end
		local summary = table.concat(lines, "\n")
		if g.active and (done or now-g.sent >= 240) then
			close_shop()
			g.active = false
		end
		if (not g.active or (now-g.sent >= 45 and now >= (g.report or 0))) and g.summary ~= summary then
			g.report = now + 40
			Render.CenteredNotification(string.format(L("lt_gear"), summary), 6)
			g.summary = summary
		end
		if not g.active and (done or now-g.sent >= 360) then Bots.gear = nil end
	end
	local function server(action)
		return send("ent_fire dota_gamerules RunScriptFile bots/meepo_test_" .. action, true)
	end
	local function stop_round()
		local q=Bots.rounds
		if not q or not q.active then return end
		local row=q[q.active]
		row.time=row.time+math.max(0,GameRules.GetGameTime()-q.start)
		q.active=nil
	end
	local function play_round(key)
		if key~="off" then waves(ui.waves:Get()) end
		if not send('say "!meepotest ' .. key .. '"',true) then return end
		stop_round()
		if key=="off" then return true end
		local match=GameRules.GetMatchID()
		if not Bots.rounds or Bots.rounds.match~=match then Bots.rounds={match=match} end
		local q=Bots.rounds
		q[key]=q[key] or {runs=0,deaths=0,time=0}
		q[key].runs=q[key].runs+1
		q.active,q.start=key,GameRules.GetGameTime()
		return true
	end
	function Bots.death(e)
		local q=Bots.rounds
		if not q or not q.active or not e or not e.target or not Engine.IsInGame() or q.match~=GameRules.GetMatchID() then return end
		local main,u=Heroes.GetLocal(),e.target
		if not main or not Entity.IsEntity(u) or not Entity.IsNPC(u) or NPC.GetUnitName(u)~="npc_dota_hero_meepo" or NPC.IsIllusion(u) then return end
		if u~=main and (not NPC.IsMeepoClone(u) or Hero.GetPlayerID(u)~=Hero.GetPlayerID(main)) then return end
		local now=GameRules.GetGameTime()
		local source=e.source
		local killer=source and Entity.IsEntity(source) and Entity.IsNPC(source) and NPC.GetUnitName(source) or "-"
		local a=e.ability
		local cause=a and Entity.IsEntity(a) and Entity.IsAbility(a) and Ability.GetName(a) or "-"
		local score=(cause~="-" and 2 or 0)+(killer~="-" and killer~="npc_dota_hero_meepo" and 1 or 0)
		if not q.at or now-q.at>1 then
			q.at,q.score=now,-1
			q[q.active].deaths=q[q.active].deaths+1
		end
		if score<=q.score then return end
		q.score=score
		q.last=L("lt_lab_"..q.active).." · "..math.floor(now-q.start).."s · "..killer:gsub("^npc_dota_hero_","").." · "..cause
	end
	local function report()
		local q=Bots.rounds
		if not q or q.match~=GameRules.GetMatchID() then notify("lt_empty") return end
		local lines={L("lt_columns")}
		for _,key in ipairs(choices) do
			local row=q[key]
			if row then
				local duration=row.time+(q.active==key and math.max(0,GameRules.GetGameTime()-q.start) or 0)
				lines[#lines+1]=string.format("%s   %d · %d · %d",L("lt_lab_"..key),row.runs,row.deaths,math.floor(duration))
			end
		end
		if q.last then lines[#lines+1]=L("lt_death").." · "..q.last end
		Render.CenteredNotification(table.concat(lines,"\n"),9)
	end
	local function finish_respawn(key)
		local r=Bots.revive
		if not r then return end
		Bots.revive=nil
		if r.changed and Engine.IsInGame() and GameRules.GetMatchID()==r.match then
			Engine.ExecuteCommand("sv_cheats 0")
		end
		if r.action=="respawn" then Bots.revive_status=key end
		if key then notify(key) end
	end
	function Bots.cancel_pending()
		stop_round()
		finish_respawn(nil)
		Bots.clear()
	end
	local function opponents()
		local team=Entity.GetTeamNum(Heroes.GetLocal())
		local list={}
		for _,player in ipairs(Players.GetAll() or {}) do
			local info=Player.GetPlayerData(player)
			local side=Entity.GetTeamNum(player)
			if info and info.fakeClient and side==5-team then
				local data=Player.GetTeamData(player)
				local hero=Player.GetAssignedHero(player)
				local valid=hero and Entity.IsEntity(hero)
				local due=data and data.respawnTime
				local alive
				if valid and not Entity.IsDormant(hero) then
					alive=Entity.IsAlive(hero)
				elseif data and data.selected_hero_id and data.selected_hero_id>0 and type(due)=="number" then
					alive=due<0
				end
				if alive~=nil then
					list[#list+1]={id=Player.GetPlayerID(player),alive=alive,due=due or 0}
				end
			end
		end
		return list
	end
	local function request_server(action,replay)
		if busy() then notify("lt_b_wait") return end
		if GameRules.IsPaused() then notify("lt_paused") return end
		local cv=ConVar.Find("sv_cheats")
		local failure=action=="respawn" and "lt_revive_fail" or "lt_hold_fail"
		if not cv then notify(failure) return end
		if replay then
			if job then notify("lt_b_wait") return end
			if not Entity.IsAlive(Heroes.GetLocal()) then notify("lt_interrupted") return end
			if not play_round("off") then return end
			failure="lt_interrupted"
			notify("lt_waiting")
		end
		local r={replay=replay,action=action,failure=failure,match=GameRules.GetMatchID(),changed=not ConVar.GetBool(cv),start=os.time(),dead={}}
		Bots.revive=r
		if action=="respawn" then
			for _,row in ipairs(opponents()) do
				if not row.alive then r.dead[row.id]=row.due end
			end
			Bots.revive_status="waiting"
		end
		if r.changed then Engine.ExecuteCommand("sv_cheats 1") end
	end
	function Bots.check_respawn()
		local r=Bots.revive
		if not r then return end
		if not Engine.IsInGame() or not ui.enable:Get() or GameRules.GetMatchID()~=r.match or not training() then
			finish_respawn(r.failure)
			return
		end
		local now=os.time()
		if not r.sent then
			local cv=ConVar.Find("sv_cheats")
			if cv and ConVar.GetBool(cv) and not GameRules.IsPaused() then
				if (r.replay and not server("hold_allies")) or not server(r.action) then finish_respawn(r.failure) return end
				r.sent=now
				r.sent_at=GameRules.GetGameTime()
				if r.action=="respawn" then Bots.revive_status="sent" else notify("lt_lab_request") end
			elseif now-r.start>=3 then finish_respawn(r.failure) end
			return
		end
		if now-r.sent<2 and GameRules.GetGameTime()-r.sent_at<0.35 then return end
		if r.changed then
			Engine.ExecuteCommand("sv_cheats 0")
			r.changed=false
		end
		if r.action=="hold_allies" then finish_respawn(nil) return end
		local elapsed=GameRules.GetGameTime()-r.sent_at
		if GameRules.IsPaused() or (r.checked and elapsed-r.checked<0.25) then return end
		r.checked=elapsed
		if r.replay then
			local hero=Heroes.GetLocal()
			local ready_count=0
			for _,row in ipairs(opponents()) do
				if row.alive then ready_count=ready_count+1 end
			end
			if not Entity.IsAlive(hero) or selected()~=r.replay then finish_respawn(r.failure)
			elseif elapsed>=2 and ready_count==5 then
				finish_respawn(nil)
				if play_round(r.replay) then notify("lt_lab_request") end
			elseif elapsed>=7 then finish_respawn(r.failure) end
			return
		end
		local known,seen,alive,reduced=0,0,0,0
		for _ in pairs(r.dead) do known=known+1 end
		for _,row in ipairs(opponents()) do
			if r.dead[row.id] then
				seen=seen+1
				if row.alive then
					alive=alive+1
				else
					local due=row.due
					if due and due>0 and due<r.dead[row.id]-0.5 then reduced=reduced+1 end
				end
			end
		end
		if reduced>0 then Bots.revive_status="timer_shortened" end
		if known>0 and alive==known then finish_respawn("lt_revive_ok")
		elseif elapsed>=4 then
			finish_respawn((known==0 or seen<known) and "lt_revive_unknown" or "lt_revive_fail")
		end
	end
	local function request(action, choice)
		if not training(choice) then return end
		if action == "respawn" or action == "hold_allies" then request_server(action) return end
		if action:sub(1,5) == "give_" then
			if equip(choice) then notify("lt_lab_request") end
		end
	end
	local function scenario(key)
		if not training(key ~= "off" and key or nil) then return end
		if key~="off" and GameRules.IsPaused() then notify("lt_paused") return end
		if Bots.revive and Bots.revive.replay then
			if key~="off" then notify("lt_b_wait") return end
			finish_respawn(nil)
		end
		if play_round(key) then notify("lt_lab_request") end
	end
	local function prepare_drill(key)
		if not training(key) then return end
		if GameRules.IsPaused() then notify("lt_paused") return end
		if job or busy() then notify("lt_b_wait") return end
		if not ConVar.Find("sv_cheats") then notify("lt_shop_fail") return end
		if send("dota_bot_give_level 29", true) and equip() then start_kit(30, late) end
	end
	function Bots.lab_status()
		return { scenarios = #choices, selected = selected(), recipient = recipients[ui.lab_recipient:Get()] or "follow",
			installed = ui.lab_start ~= nil and ui.lab_choice ~= nil and ui.lab_recipient ~= nil }
	end
	function Bots.lab_menu(tab)
		local page = tab:Create("lt_lab_page")
		local play = page:Create("lt_lab_play", Enum.GroupSide.Left)
		local kit = page:Create("lt_lab_kit", Enum.GroupSide.Right)
		ui.enable = play:Switch("lt_enable", true, "\u{f011}")
		local settings = ui.enable:Gear("lt_settings")
		ui.meepoTrace = settings:Switch("lt_trace", true)
		ui.waves=play:Switch("lt_waves",true)
		ui.waves:ToolTip("lt_waves_tip")
		ui.waves:SetCallback(function()
			if ui.enable:Get() and Engine.IsInGame() and Heroes.GetLocal() and training() then waves(ui.waves:Get()) end
		end,false)
		ui.custom = settings:Switch("lt_custom", false, "\u{f013}")
		ui.version = settings:Input("lt_build", tostring(K.DEFAULT_BUILD), "\u{f121}")
		ui.custom:SetCallback(function() ui.version:Disabled(not ui.custom:Get()) end, true)
		local labels = {}
		for i, key in ipairs(choices) do labels[i] = "lt_lab_" .. key end
		ui.lab_choice = track(play:Combo("lt_lab_choice", labels, 0))
		ui.lab_start = play:Button("lt_lab_launch", function()
			local arc = selected() == "arc"
			begin(not arc)
		end)
		ui.lab_start:ToolTip("lt_lab_guide")
		ui.cancel = play:Button("lt_cancel", function() finish("lt_cancelled") end)
		ui.cancel:Visible(false)
		ui.status = play:Label("lt_ready", "\u{f05a}")
		ui.progress = kit:Label("lt_quick", "\u{f05a}")
		ui.progress:Visible(false)
		tracked_button(play, "lt_lab_apply", "\u{f04b}", function() scenario(selected()) end):ToolTip("lt_rally_tip")
		tracked_button(play, "lt_lab_off", "\u{f04d}", function() scenario("off") end)
		tracked_button(play, "lt_repeat", "\u{f01e}", function()
			if training(selected()) then request_server("respawn",selected()) end
		end):ToolTip("lt_repeat_tip")
		tracked_button(play, "lt_rounds", "\u{f080}", report)
		tracked_button(play, "lt_lab_respawn", "\u{f0e2}", function() request("respawn") end)
		tracked_button(play, "lt_lab_hold", "\u{f04c}", function() request("hold_allies") end)
		tracked_button(kit, "lt_lab_prepare", "\u{f0e7}", function() prepare_drill(selected()) end):ToolTip("lt_lab_detail")
		tracked_button(kit, "lt_personal", "\u{f007}", function()
			if not training() then return end
			if GameRules.IsPaused() then notify("lt_paused") return end
			start_kit(30, late)
		end):ToolTip("lt_personal_tip")
		local recipients_ui = { "lt_lab_follow", "Dark Willow", "Lina", "Earthshaker", "Legion Commander", "Queen of Pain", "Arc Warden" }
		ui.lab_recipient = track(kit:Combo("lt_lab_recipient", recipients_ui, 0))
		tracked_button(kit, "lt_lab_equip", "\u{f290}", function()
			local key = recipients[ui.lab_recipient:Get()] or selected()
			if key == "mixed" then notify("lt_lab_pick") return end
			request("give_" .. key, key)
		end):ToolTip("lt_lab_detail")
		tracked_button(kit, "lt_lab_all", "\u{f0c0}", function() request("give_items") end):ToolTip("lt_lab_detail")
		tracked_button(kit, "lt_lab_verify", "\u{f002}", verify):ToolTip("lt_verify_tip")
	end

end

local DL = { rows = {}, state = "idle" }
local function switches()
	return Menu.Find("General", "Main", "Dodger", "Main", "General", "Enable") or Menu.Find("General", "Main", "Safeguard", "Main", "General", "Enable"),
		Menu.Find("Heroes", "Hero List", "Meepo", "Main Settings", "mc_g_main", "mc_enable"),
		Menu.Find("Heroes", "Hero List", "Meepo", "Save", "mc_g_dodge", "mc_dodger")
end
local function roster()
	local main = Heroes.GetLocal()
	if not main or not Players.GetLocal() then return end
	local units, enemy = {}, nil
	local id = Player.GetPlayerID(Players.GetLocal())
	for _, h in ipairs(Heroes.GetAll()) do
		local name = NPC.GetUnitName(h)
		if name == "npc_dota_hero_bex" and Entity.GetTeamNum(h) ~= Entity.GetTeamNum(main) then
			if enemy then return end
			enemy = h
		elseif name == "npc_dota_hero_meepo" and Hero.GetPlayerID(h) == id then
			units[#units + 1] = h
		else return end
	end
	return enemy, units
end
local spells = {"bex_cosmic_horrors", "bex_eldritch_grasp", "bex_howling_mass"}
local modes = {"Umbrella", "Control", "OpenAI Five", "Both"}
local function distance2(a,b)
	return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
local function origin(h) return Entity.GetAbsOrigin(h) end
local function nativeName()
	if Menu.Find("General","Main","Dodger","Main","General","Enable") then return "Dodger" end
	return "Safeguard"
end
local function priorities()
	local root=db and db.dodger
	local list={}
	if not root then return list end
	for _,name in ipairs(spells) do
		local settings=root.custom_settings and root.custom_settings[name]
		if settings and settings.priority then
			local p=settings.priority
			list[name]={p[1],p[2],p[3]}
		end
	end
	return list
end
local function readPriority(p)
	local list={}
	for i=1,128 do
		if not p[i] then break end
		list[i]=p[i]
	end
	return list
end
local function writePriority(p,names)
	local length=#readPriority(p)
	for k,name in ipairs(names) do if p[k]~=name then p[k]=name end end
	for k=length,#names+1,-1 do p[k]=nil end
end
local function applyBex()
	local root=db and db.dodger
	if not root or not root.custom_settings or not root.global_priority then return false end
	for i=1,2 do
		local entry=root.custom_settings[spells[i]]
		if not entry or not entry.priority then return false end
	end
	for i=1,2 do
		local entry=root.custom_settings[spells[i]]
		local p=entry.priority
		local backup=db.lobby_dodger_restore
		if not backup.priorities then backup.priorities={} end
		local source=p[1] and p or root.global_priority
		local names=i==1 and {"by_move","item_blink","meepo_petrify"} or {"item_blink","meepo_petrify"}
		local seen={by_move=true,item_blink=true,meepo_petrify=true}
		for k=1,128 do
			local name=source[k]
			if not name then break end
			if not seen[name] then names[#names+1]=name seen[name]=true end
		end
		backup.priorities[spells[i]]={before=readPriority(p),applied=names}
		writePriority(p,names)

	end
	return true
end

local function profile()
	local n,o,d = switches()
	local c = Menu.Find("General","Main",nativeName(),"Main","Conditions","Chance of Dodge")
	local t = {bex=priorities(),native=tostring(n and n:Get()), ours=tostring(o and o:Get()), dodge=tostring(d and d:Get()), module=n and nativeName() or "missing", chance=c and c:Get()}
	for _,name in ipairs(spells) do
		local item = db and db.dodger and db.dodger.dangerous_values and db.dodger.dangerous_values[name]
		if item then t[name]=item.value end
	end
	return t
end
function DL.status()
	local t = profile()
	local p=db and db.dodger and db.dodger.global_priority
	if p then t.global={p[1],p[2],p[3],p[4],p[5]} end
		t.rows,t.state,t.round,t.last = DL.rows,DL.state,DL.round,DL.last
	if available() then
		local h = roster()
		t.map = Engine.GetLevelNameShort()
		t.paused = GameRules.IsPaused()
		if h then
			t.control = NPC.IsControllableByPlayer(h,Player.GetPlayerID(Players.GetLocal()))
			t.cd = {}
			for _,name in ipairs(spells) do
				local a = NPC.GetAbility(h,name)
				if a then
					t.cd[name]=Ability.GetCooldown(a)
					if name==spells[2] then
						t.grasp={flags=Ability.GetTargetFlags(a),team=Ability.GetTargetTeam(a),target=Ability.GetTargetType(a),cast=Ability.GetCastPoint(a,true),cost=Ability.GetManaCost(a),behavior=Ability.GetBehavior(a),mana=NPC.GetMana(h)}
					end
				end
			end
		end
	end
	return t
end
local function report(text)
	DL.state = text
	ui.dl_status:Name(text)
end
local function restore()
	local old = db and db.lobby_dodger_restore
	if not old then return end
	local n,o,d = switches()
	if not n or not o or not d then return end
	if old.priorities then
		local settings=db.dodger and db.dodger.custom_settings
		settings=settings or {}
		for name,saved in pairs(old.priorities) do
			local entry=settings[name]
			if entry and entry.priority then
				local current=readPriority(entry.priority)
				local same=#current==#saved.applied
				for i,value in ipairs(current) do
					if value~=saved.applied[i] then same=false break end
				end
				if same then writePriority(entry.priority,saved.before) end
			end
		end
	end
	if n:Get() == old.set_n then n:Set(old.n) end
	if d:Get() == old.set_d then d:Set(old.d) end
	if o:Get() == old.set_o then o:Set(old.o) end
	db.lobby_dodger_restore = nil
end
function DL.stop(reason)
	DL.job = nil
	restore()
	report(reason)
end
local function demo()
	return ui.enable:Get() and available() and Engine.GetLevelNameShort():sub(1,10) == "hero_demo_"
end
function DL.start(mode,spell,count,mainOnly,priority)
	if DL.job then return end
	if not demo() or GameRules.IsPaused() then report(L("dl_demo")) return end
	local h, units = roster()
	if not h or #units == 0 or not NPC.IsControllableByPlayer(h,Player.GetPlayerID(Players.GetLocal())) then
		report(L("dl_demo")) return
	end
	local n,o,d = switches()
	if not n or not o or not d or not db or db.lobby_dodger_restore then report(L("dl_missing")) return end
	local use_n, use_o = mode==1 or mode==4,mode>=3
	db.lobby_dodger_restore = {n=n:Get(),o=o:Get(),d=d:Get(),set_n=use_n,set_o=use_o,set_d=use_o}
	if priority and mode==1 and spell<=2 and not applyBex() then DL.stop(L("dl_missing")) return end
	DL.job = {verify=priority and mode==1 and spell<=2,mainOnly=mainOnly,h=h,units=units,spell=spells[spell],mode=mode,total=count,wait=GameRules.GetGameTime()+0.9,deadline=os.time()+math.max(180,count*150)}
	DL.round = 0
	o:Set(false)
	d:Set(use_o)
	n:Set(use_n)
	if use_o then o:Set(true) end
	report(modes[mode].." · "..L("dl_wait"))
end
local function readyUnit(u)
	return Entity.IsEntity(u) and Entity.IsAlive(u) and not Entity.IsDormant(u)
end
local function beginCast(j,now)
	local a=NPC.GetAbility(j.h,j.spell)
	if not a or Ability.GetLevel(a)==0 then DL.stop(L("dl_missing")) return end
	if not Ability.IsCastable(a,NPC.GetMana(j.h)) then
		j.wait=now+0.2
		report(string.format("%s · CD %.1f",modes[j.mode],Ability.GetCooldown(a)))
		return
	end
	local target,dist
	for _,u in ipairs(j.units) do
		if (not j.mainOnly or u==Heroes.GetLocal()) and readyUnit(u) and Entity.GetHealth(u) > Entity.GetMaxHealth(u)*0.55 then
			local gap=distance2(origin(j.h),origin(u))
			if not dist or gap<dist then dist,target=gap,u end
		end
	end
	local ult = j.spell==spells[3]
	local friendly=Ability.GetTargetTeam(a)==Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY
	local range=ult and 450 or math.min(friendly and 230 or 900,Ability.GetCastRange(a))
	if not target or dist>2400 or range<100 then DL.stop(L("dl_range")) return end
	if dist>range then
		if not j.approach then
			j.approach=now
			local p,q=origin(target),origin(j.h)
			local f=(range-90)/dist
			Player.PrepareUnitOrders(Players.GetLocal(),Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION,nil,
				Vector(p.x+(q.x-p.x)*f,p.y+(q.y-p.y)*f,p.z),nil,Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
				j.h,false,false,false,true,"dl_approach")
		elseif now-j.approach>9 then DL.stop(L("dl_range")) end
		return
	end
	j.approach=nil
	j.a,j.at,j.point,j.watch,j.confirmed,j.cast_at = a,now,origin(target),{},false,nil
	j.radius = Ability.GetLevelSpecialValueFor(a,"impact_radius",-1) or 0
	j.delay = Ability.GetLevelSpecialValueFor(a,"projectile_travel_time",-1) or 0
	j.mana = NPC.GetMana(j.h)
	j.friendly=friendly
	j.profile = profile()
	if j.verify then
		local order=j.profile.bex[j.spell] or {}
		local first=j.spell==spells[1] and 2 or 1
		if (first==2 and order[1]~="by_move") or order[first]~="item_blink" or order[first+1]~="meepo_petrify" then
			DL.stop(L("dl_missing"))
			return
		end
	end
	if j.mode==1 and j.profile[j.spell]==0 then DL.stop(L("dl_missing")) return end
	for _,u in ipairs(j.units) do
		if readyUnit(u) then
			local p=origin(u)
			local gap=distance2(p,j.point)
			local row={priority=table.concat(j.profile.bex[j.spell] or {}," > "),mode=modes[j.mode],spell=j.spell,trial=DL.round+1,unit=Entity.GetIndex(u),main=u==Heroes.GetLocal(),target=u==target,
				start=now,hp=Entity.GetHealth(u),gap=math.floor(gap),damage=0,orders=0,action="-",reaction=-1,control="-",movement=0}
			local dig=NPC.GetAbility(u,"meepo_petrify")
			local blink=NPC.GetItem(u,"item_blink",true) or NPC.GetItem(u,"item_swift_blink",true)
				or NPC.GetItem(u,"item_arcane_blink",true) or NPC.GetItem(u,"item_overwhelming_blink",true)
			row.dig_ready=dig and Ability.IsCastable(dig,NPC.GetMana(u)) or false
			row.blink_ready=blink and Ability.IsCastable(blink,NPC.GetMana(u)) or false
			j.watch[u]={p=p,row=row,low=row.hp,dig=dig,blink=blink}
		end
	end
	report(string.format("%s · %d/%d",modes[j.mode],DL.round+1,j.total))
	local targeted=(Ability.GetBehavior(a) & Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_UNIT_TARGET)~=0
	local kind=ult and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET or targeted and Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET or Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
	Player.PrepareUnitOrders(Players.GetLocal(),kind,
		targeted and (friendly and j.h or target) or nil,ult and Vector(0,0,0) or j.point,a,Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,j.h,false,false,false,true,"dl_bex")
end
local function react(w,action)
	if w.row.reaction<0 then
		w.row.reaction=math.floor((GameRules.GetGameTime()-w.row.start)*1000+0.5)
		w.row.action=action
	end
end
local MT = {}
do
    local S,previous,logger
    local function write(line)
        if not logger then logger=Logger("MeepoTrace") end
        logger:info("match="..tostring(S.match or "-").." "..line)
    end
    function MT.ready()
        if ui.meepoTrace and ui.meepoTrace:Get() then write("loaded v3 death_window=8") end
    end
    function MT.reset()
        S = {units={}, rows={}, total=0, next=0, roster=0, errors=0}
    end
    MT.reset()
    local function enabled()
        return ui.meepoTrace and ui.meepoTrace:Get() and Engine.IsInGame()
    end
    local function valid(u) return u and Entity.IsEntity(u) end
    local function label(u)
        if not valid(u) then return "-" end
        local n = Entity.IsNPC(u) and NPC.GetUnitName(u) or "entity"
        return (n or "?"):gsub("^npc_dota_hero_", "").."#"..Entity.GetIndex(u)
    end
    local function spell(a)
        return valid(a) and Entity.IsAbility(a) and Ability.GetName(a) or "-"
    end
    local function xy(p)
        return p and string.format("%.0f,%.0f",p.x,p.y) or "-"
    end
    local function remember(r,t,text)
        local q=r.history
        if not q then q={head=1,n=0} r.history=q end
        while q.n>0 and (q.n>=512 or q[q.head].t<t-8) do
            if q[q.head].t>=t-8 then q.lost=q[q.head].t end
            q[q.head]=nil
            q.head=q.head%512+1
            q.n=q.n-1
        end
        q[(q.head+q.n-1)%512+1]={t=t,text=text}
        q.n=q.n+1
    end
    local saves={meepo_poof="poof",meepo_petrify="dig",meepo_divided_we_stand="carry",
        meepo_fling_release="fling",meepo_megameepo="mega",item_tpscroll="tp",
        item_blink="blink",item_swift_blink="blink",item_overwhelming_blink="blink",item_arcane_blink="blink",
        item_disperser="disperser",item_black_king_bar="bkb"}
    local function availability(a,cd,mp)
        if Ability.IsHidden(a) then return "hidden" end
        if cd>0 then return string.format("cd%.2f",cd) end
        if Ability.GetLevel(a)==0 and not spell(a):find("^item_") then return "unlearned" end
        if (Ability.GetManaCost(a) or 0)>mp then return "mana" end
        return Ability.IsCastable(a,mp) and "castable" or "unavailable"
    end
    local function home(t)
        if S.home or t<(S.findHome or 0) then return end
        S.findHome=t+3
        for _,u in ipairs(NPCs.GetAll(Enum.UnitTypeFlags.TYPE_STRUCTURE) or {}) do
            if valid(u) and Entity.GetTeamNum(u)==Entity.GetTeamNum(S.main)
                and (NPC.GetUnitName(u) or ""):find("fountain",1,true) then
                local p=origin(u)
                S.home={x=p.x,y=p.y}
                break
            end
        end
    end
    local controls={"ROOTED","STUNNED","HEXED","SILENCED","MUTED","OUT_OF_GAME"}
    local function capture(r,t,h,p)
        local flags={}
        for _,k in ipairs(controls) do
            if NPC.HasState(r.u,Enum.ModifierState["MODIFIER_STATE_"..k]) then flags[#flags+1]=k end
        end
        for _,k in ipairs({"meepo_petrify","meepo_fling_held","meepo_fling_held_caster","teleporting"}) do
            if NPC.HasModifier(r.u,"modifier_"..k) then flags[#flags+1]=k end
        end
        local state=#flags>0 and table.concat(flags,",") or "-"
        local id=Entity.GetIndex(r.u)
        local x={at=t,id=id,h=h,max=Entity.GetMaxHealth(r.u),mp=r.mp,x=p.x,y=p.y,flags=state,
            dist=S.home and distance2(S.home,p),skills=r.avail,main=r.u==S.main}
        if not r.live or r.live.flags~=state or t>=(r.nextHP or 0) then
            remember(r,t,string.format("hp=%d/%d mp=%.0f xy=%s control=%s",h,x.max,x.mp,xy(p),state))
            r.nextHP=t+0.5
        end
        r.live=x
        local v=type(OpenAIFiveMeepoTelemetry)=="table" and OpenAIFiveMeepoTelemetry
        if x.main then
            S.config=type(v)=="table" and v.hero==id and v.match==S.match and v.at<=t and t-v.at<=0.35 and v or nil
        end
    end
    local function queueDeath(r,t)
        if not S.pending then
            local d={at=t,units={},config=S.config,kills={}}
            for _,other in pairs(S.units) do
                d.units[#d.units+1]={r=other,x=other.live,history=other.history,order=other.order,id=other.id}
            end
            S.pending=d
        end
        r.marked=true
        return S.pending
    end
    function MT.killed(data)
        local r=data and S.units[data.target]
        if not r or not enabled() or (r.marked and not S.pending) then return end
        local t=GameRules.GetGameTime()
        local d=queueDeath(r,t)
        d.kills[r]=string.format("at=%.3f killer=%s ability=%s",t,label(data.source),spell(data.ability))
    end
    function MT.dump()
        local d=S.pending
        if not d then return end
        S.pending=nil
        local v=d.config
        local group=string.format("DEATH at=%.3f ",d.at)
        local summary=group..(v and ("anchor="..v.anchor.." "..v.settings) or "anchor=unknown")
        local ok,native=pcall(function()
            local w=switches()
            return w and tostring(w:Get()) or "unknown"
        end)
        summary=summary.." umbrella_dodge="..(ok and native or "unknown")
        S.lastDeath=summary
        write(summary)
        local events={}
        for _,entry in ipairs(d.units) do
            local r,x,q=entry.r,entry.x,entry.history
            local id=tostring(entry.id or "?")
            if d.kills[r] then write(group.."kill_event #"..id.." "..d.kills[r]) end
            if x then
                local list={}
                for _,k in ipairs({"blink","poof","dig","carry","fling","tp","mega","disperser","bkb"}) do
                    list[#list+1]=k.."="..(x.skills[k] or "-")
                end
                local role=v and v.anchor==id and "assigned" or
                    (not v and not x.main and x.dist and x.dist<=410 and "candidate" or "-")
                local gap="-"
                for _,a in ipairs(d.units) do
                    if v and a.x and tostring(a.id)==v.anchor then gap=string.format("%.0f",distance2(x,a.x)) end
                end
                write(group..string.format("%s#%s sample=%.3f hp=%d/%d mp=%.0f xy=%s home=%s anchor=%s gap=%s control=%s ",
                    x.main and "main" or "clone",id,x.at,x.h,x.max,x.mp,xy(x),x.dist and string.format("%.0f",x.dist) or "?",role,gap,x.flags)
                    ..table.concat(list," ").." last="..(entry.order or "-"))
            else write(group.."#"..id.." no_live_sample") end
            if q then
                if q.lost and q.lost>=d.at-8 then write(group.."#"..id.." history_truncated") end
                for i=0,q.n-1 do
                    local e=q[(q.head+i-1)%512+1]
                    if e.t>=d.at-8 and e.t<=d.at then
                        events[#events+1]={t=e.t,line=string.format("%.3f #%s %s",e.t,id,e.text),seq=#events}
                    end
                end
            end
        end
        table.sort(events,function(a,b) return a.t<b.t or (a.t==b.t and a.seq<b.seq) end)
        local chunk=""
        for _,e in ipairs(events) do
            if #chunk+#e.line>720 then write(group.."history "..chunk) chunk="" end
            chunk=chunk..e.line.." | "
        end
        if #chunk>0 then write(group.."history "..chunk) end
    end

    local function emit(r,event,details)
        local u = r.u
        if not valid(u) then return end
        local line = string.format("t=%.3f %s#%d %s hp=%d/%d mp=%.0f xy=%s %s",
            GameRules.GetGameTime(),u==S.main and "main" or "clone",Entity.GetIndex(u),
            event,Entity.GetHealth(u),Entity.GetMaxHealth(u),NPC.GetMana(u),xy(origin(u)),details or "")
        if event~="damage" and event~="death" then
            remember(r,GameRules.GetGameTime(),event.." "..(details or ""))
        end
        S.total = S.total+1
        if #S.rows>=96 then table.remove(S.rows,1) end
        S.rows[#S.rows+1]=line
        write(line)
    end
    function MT.call(fn,...)
        local ok,err=pcall(fn,...)
        if not ok then
            S.errors=S.errors+1
            if S.errors<=3 then pcall(write,"error "..tostring(err)) end
        end
    end
    function MT.finish(reason)
        if S.main then
            MT.call(MT.dump)
            for _,r in pairs(S.units) do MT.call(MT.flush,r) end
            MT.call(write,"end reason="..reason.." events="..S.total.." errors="..S.errors)
            previous={lastDeath=S.lastDeath,match=S.match,rows=S.rows,total=S.total,errors=S.errors}
        end
        MT.reset()
    end
    function MT.status()
        local a=S.main and S or previous or S
        local last={}
        for i=math.max(1,#a.rows-11),#a.rows do last[#last+1]=a.rows[i] end
        return {enabled=ui.meepoTrace and ui.meepoTrace:Get(),active=S.main~=nil,last_death=a.lastDeath,match=a.match,total=a.total,errors=a.errors,last=last}
    end
    local function scan(r,a)
        if not valid(a) then return end
        local key=Entity.GetIndex(a)
        local x=r.skills[key]
        local phase,cd=Ability.IsInAbilityPhase(a),Ability.GetCooldown(a) or 0
        local age=Ability.SecondsSinceLastUse(a) or -1
        if not x or x.a~=a then
            x={a=a,name=spell(a),cd=cd,age=age,phase=false}
            r.skills[key]=x
        end
        local k=saves[x.name]
        if k then r.avail[k]=availability(a,cd,r.mp) end
        if phase~=x.phase then emit(r,phase and "phase_start" or "phase_end",x.name) end
        if cd>0 and (x.cd<=0 or cd>x.cd+0.15 or (age>=0 and age+0.1<x.age)) then
            emit(r,"cooldown",string.format("%s cd=%.2f since_use=%.3f",x.name,cd,age))
        end
        x.phase,x.cd,x.age=phase,cd,age
    end
    local function sample(r)
        local u=r.u
        if not valid(u) then return end
        local alive=Entity.IsAlive(u)
        local t=GameRules.GetGameTime()
        r.id=r.id or Entity.GetIndex(u)
        if alive~=r.alive then
            if r.alive and not alive and not r.marked then queueDeath(r,t) end
            if alive and r.alive==false then
                MT.dump()
                r.history,r.order,r.marked,r.live,r.last,r.nextHP=nil,nil,nil,nil,nil,nil
                r.hit,r.hitAt,r.dmg,r.count=nil,nil,nil,nil
            end
            emit(r,r.alive==nil and "join" or alive and "respawn" or "death")
            r.alive,r.skills,r.pos,r.hp=alive,{},nil,nil
        end
        if not alive then return end
        local p,h=origin(u),Entity.GetHealth(u)
        if r.pos and distance2(r.pos,p)>220 then emit(r,"jump","from="..xy(r.pos)) end
        if r.hp and h-r.hp>=120 then emit(r,"heal_delta","gain="..(h-r.hp)) end
        r.pos,r.hp=p,h
        r.mp,r.avail=NPC.GetMana(u),{}
        for i=0,7 do scan(r,NPC.GetAbilityByIndex(u,i)) end
        for i=0,5 do scan(r,NPC.GetItemByIndex(u,i)) end
        scan(r,NPC.GetItemByIndex(u,15))
        if h>0 and not r.marked then capture(r,t,h,p) end
    end
    function MT.tick()
        if not enabled() then
            if S.main then MT.finish("inactive") end
            return
        end
        local t=GameRules.GetGameTime()
        if t<S.next and t>S.next-0.2 then return end
        local main=Heroes.GetLocal()
        if (S.main and main~=S.main) or t<S.next-0.2 then MT.finish("changed") end
        S.next=t+0.08
        if not valid(main) or NPC.GetUnitName(main)~="npc_dota_hero_meepo" or NPC.IsIllusion(main) then return end
        if not S.main or t>=S.roster then
            local id=Hero.GetPlayerID(main)
            if not id or id<0 then return end
            local list={[main]=S.units[main] or {u=main}}
            for _,u in ipairs(Heroes.GetAll()) do
                if valid(u) and NPC.GetUnitName(u)=="npc_dota_hero_meepo" and NPC.IsMeepoClone(u)
                    and Hero.GetPlayerID(u)==id and not NPC.IsIllusion(u) then
                    list[u]=S.units[u] or {u=u}
                end
            end
            local match=tostring(GameRules.GetMatchID())
            if match~=S.match then
                S.match=match
                write("begin hero="..label(main))
            end
            S.main,S.units,S.roster=main,list,t+0.35
            MT.call(home,t)
        end
        for _,r in pairs(S.units) do
            if r.hit and t-r.hitAt>=0.25 then MT.flush(r) end
            MT.call(sample,r)
        end
        if S.pending and t-S.pending.at>=0.30 then MT.dump() end
    end
    local names={}
    for _,v in ipairs({"MOVE_TO_POSITION","MOVE_TO_TARGET","ATTACK_TARGET","ATTACK_MOVE","STOP","HOLD_POSITION","CAST_POSITION","CAST_TARGET","CAST_NO_TARGET","CAST_TOGGLE","CAST_TARGET_TREE"}) do
        local k=Enum.UnitOrder["DOTA_UNIT_ORDER_"..v]
        if k then names[k]=v end
    end
    function MT.order(d)
        local r=d and S.units[d.npc]
        if not r or not enabled() or (d.player and d.player~=Players.GetLocal()) then return end
        local action=names[d.order] or tostring(d.order)
        local a=spell(d.ability)
        local key=action.." "..a.." target="..label(d.target).." queue="..tostring(d.queue).." id="..tostring(d.identifier or "-"):sub(1,64)
        local t=GameRules.GetGameTime()
        r.order=string.format("%.3f %s point=%s",t,key,xy(d.position))
        if a=="-" and key==r.last and t-r.at<0.35 then return end
        r.last,r.at=key,t
        emit(r,"order",key.." point="..xy(d.position))
    end
    function MT.hurt(d)
        if not d then return end
        local src,dst=S.units[d.source],S.units[d.target]
        if not (src or dst) or not enabled() then return end
        if not dst and not (valid(d.target) and Entity.IsHero(d.target)) then return end
        local n=spell(d.ability)
        local r=dst or src
        local t=GameRules.GetGameTime()
        local key=(dst and "in " or "out ")..label(dst and (d.source or false) or (not dst and d.target)).." "..n
        if dst and valid(d.target) then
            remember(dst,t,string.format("%s dmg=%.1f hp_seen=%d/%d prev_sample=%s",key,d.damage or 0,
                Entity.GetHealth(d.target),Entity.GetMaxHealth(d.target),dst.live and tostring(dst.live.h) or "?"))
        end
        if r.hit and (r.hit~=key or t-r.hitAt>=0.25) then MT.flush(r) end
        r.hit,r.hitAt,r.dmg,r.count=key,r.hitAt or t,(r.dmg or 0)+(d.damage or 0),(r.count or 0)+1
    end
    function MT.flush(r)
        if not r.hit then return end
        emit(r,"damage",string.format("%s amount=%.1f hits=%d first=%.3f",r.hit,r.dmg,r.count,r.hitAt))
        r.hit,r.hitAt,r.dmg,r.count=nil,nil,nil,nil
    end
    function MT.mod(u,m,event)
        if not S.main or not m or not valid(u) or not Entity.IsHero(u) or not enabled() then return end
        local name=Modifier.GetName(m) or ""
        local r=S.units[u]
        if not r and not name:find("meepo_",1,true) and not name:find("sheepstick",1,true) then return end
        local caster=Modifier.GetCaster(m)
        if not r and not S.units[caster] then return end
        if not name:find("meepo_",1,true) then
            local match=false
            for _,k in ipairs({"stun","silence","hex","sheepstick","root","leash","teleport","ghost","ethereal","cyclone","orchid","bloodthorn","bex_","black_king_bar","disarm","invis"}) do
                if name:find(k,1,true) then match=true break end
            end
            if not match then return end
        end
        emit(r or S.units[caster],event,name.." target="..label(u).." caster="..label(caster))
    end
end
function script.OnEntityKilled(d)
    MT.call(MT.killed,d)
    Bots.death(d)
end
function script.OnModifierDestroy(u,m)
    MT.call(MT.mod,u,m,"mod_end")
end

function script.OnPrepareUnitOrders(d)
	MT.call(MT.order,d)
	local j=DL.job
	local w=j and j.watch and d and j.watch[d.npc]
	if w then
		local a=d.ability
		local action=a and Entity.IsEntity(a) and Ability.GetName(a) or tostring(d.order)
		w.row.orders=w.row.orders+1
		w.row.last=action
		react(w,action)
	end
	return true
end
function script.OnEntityHurt(d)
	MT.call(MT.hurt,d)
	local j=DL.job
	local w=j and j.watch and d and j.watch[d.target]
	if w and (d.source==j.h or d.ability==j.a) then
		w.row.damage=w.row.damage+(d.damage or 0)
		if d.ability==j.a then w.row.spell_damage=(w.row.spell_damage or 0)+(d.damage or 0) end
	end
end
function script.OnModifierCreate(u,mod)
	MT.call(MT.mod,u,mod,"mod_start")
	local j=DL.job
	local w=j and j.watch and j.watch[u]
	if w and mod then
		local name=Modifier.GetName(mod) or ""
		if name:find("bex_",1,true) then
			w.row.mod=name
			if not j.confirmed and name:find(j.spell,1,true) then j.confirmed,j.cast_at=true,GameRules.GetGameTime() end
		end
		if name:find("madness_debuff",1,true) or name:find("stunned",1,true) or name:find("rooted",1,true) then w.row.control=name end
		if name:find("meepo_petrify",1,true) then w.row.dig=true react(w,"Dig") end
	end
end
local function observe(j,now)
	local valid=Entity.IsEntity(j.a) and Entity.IsEntity(j.h)
	local phase=valid and Ability.IsInAbilityPhase(j.a)
	if phase and not j.phase then j.phase=now end
	if not j.confirmed and valid and (Ability.GetCooldown(j.a)>0 or NPC.GetMana(j.h)<j.mana-1 or (j.phase and not phase and now-j.phase>=math.max(0.05,Ability.GetCastPoint(j.a,true)-0.07))) then
		j.confirmed=true
		j.cast_at=now
	end
	for u,w in pairs(j.watch) do
		if readyUnit(u) then
			local p=origin(u)
			local r=w.row
			if (j.friendly or j.spell==spells[3]) and Entity.IsEntity(j.h) then
				local dist=math.floor(distance2(p,origin(j.h)))
				r.closest=math.min(r.closest or dist,dist)
			end
			w.low=math.min(w.low,Entity.GetHealth(u))
			if w.dig and r.dig_ready and Entity.IsEntity(w.dig) and (Ability.IsInAbilityPhase(w.dig) or Ability.GetCooldown(w.dig)>0) then
				r.dig=true
				react(w,"Dig")
			end
			if w.blink and r.blink_ready and Entity.IsEntity(w.blink) and Ability.GetCooldown(w.blink)>4 then
				r.blink=true
				react(w,"Blink")
			end
			local moved=distance2(w.p,p)
			if moved>12 then react(w,"move") end
			if w.prev and distance2(w.prev,p)>180 then r.jump=true end
			w.prev=p
			r.movement=math.max(r.movement,math.floor(moved))
			if j.cast_at and j.radius>0 and now>=j.cast_at+j.delay and not r.impact_gap then
				r.impact_gap=math.floor(distance2(j.point,p))
				r.outside=r.impact_gap>j.radius+NPC.GetHullRadius(u)
			end
		elseif Entity.IsEntity(u) and not Entity.IsAlive(u) then w.low=0 end
	end
	if not j.confirmed and now-j.at>2 then
		if not j.phase and not j.retry and readyUnit(j.h) then
			j.at,j.watch,j.retry,j.wait=nil,nil,true,now+1
			return
		end
		DL.stop(L("dl_failed"))
		return
	end
	if not j.cast_at or now-j.cast_at < ((j.friendly or j.spell==spells[3]) and 5 or 2.2) then return end
	local hits,monitored=0,0
	for _,w in pairs(j.watch) do
		local r=w.row
		r.loss=r.hp-w.low
		r.release=math.floor((j.cast_at-j.at)*1000+0.5)
		r.monitored=r.target or (j.radius>0 and r.gap<=j.radius+24)
		if j.friendly or j.spell==spells[3] then
			r.monitored=r.loss>0 or r.damage>0 or r.mod~=nil or r.dig==true or r.blink==true
		end
		if r.monitored then
			monitored=monitored+1
			if r.loss>0 or r.damage>0 or r.control~="-" then hits=hits+1 end
		end
		DL.rows[#DL.rows+1]=r
		if #DL.rows>500 then table.remove(DL.rows,1) end
	end
	DL.round=DL.round+1
	DL.last=j.profile
	local summary=string.format("%s %d/%d · %s %d/%d",modes[j.mode],DL.round,j.total,L("dl_hits"),hits,monitored)
	if monitored==0 then summary=modes[j.mode].." · "..L("dl_unverified") end
	ui.dl_result:Name(summary)
	local stat=DL.stats[j.mode]
	if stat.spell~=j.spell then stat.spell,stat.hits,stat.n=j.spell,0,0 end
	stat.hits,stat.n=stat.hits+hits,stat.n+monitored
	stat.label:Name(string.format("%s · %s · %d/%d",modes[j.mode],j.spell:sub(5),stat.hits,stat.n))
	j.watch,j.at,j.phase,j.retry=nil,nil,nil,nil
	if DL.round>=j.total then
		DL.stop(L("dl_done"))
	else
		j.wait=now+0.7
	end
end
function DL.tick()
	local j=DL.job
	if not j then return end
	if not demo() or os.time()>j.deadline or GameRules.IsPaused() then DL.stop(L("dl_stop")) return end
	if not j.at and Entity.IsEntity(j.h) and not Entity.IsAlive(j.h) then
		j.dead_since=j.dead_since or os.time()
		if os.time()-j.dead_since>30 then DL.stop(L("dl_demo")) else report("Bex · "..L("dl_wait")) end
		return
	end
	j.dead_since=nil
	if not j.at and (not readyUnit(j.h) or not NPC.IsControllableByPlayer(j.h,Player.GetPlayerID(Players.GetLocal()))) then
		DL.stop(L("dl_demo"))
		return
	end
	local now=GameRules.GetGameTime()
	if now<j.wait then return end
	local n,o,d=switches()
	if not n or not o or not d or n:Get()~=(j.mode==1 or j.mode==4) or o:Get()~=(j.mode>=3) or d:Get()~=(j.mode>=3) then
		DL.stop(L("dl_missing")) return
	end
	if j.at then observe(j,now) else beginCast(j,now) end
end
function DL.menu(tab)
	local page=tab:Create("Dodger Lab")
	local play=page:Create("dl_setup",Enum.GroupSide.Left)
	local results=page:Create("dl_results",Enum.GroupSide.Right)
	local mode=play:Combo("dl_mode",{"dl_native","dl_control","dl_ours","dl_both"},0)
	local spell=play:Combo("dl_spell",{"dl_cosmic","dl_grasp","dl_mass"},0)
	local priority=play:Switch("dl_priority",false)
	local mainOnly=play:Switch("dl_main",false)
	local count=play:Slider("dl_count",1,20,1)
	play:Button("dl_start",function() DL.start(mode:Get()+1,spell:Get()+1,count:Get(),mainOnly:Get(),priority:Get()) end):ToolTip("dl_hint")
	play:Button("dl_stop",function() DL.stop(L("dl_stop")) end)
	ui.dl_status=results:Label("dl_idle")
	ui.dl_result=results:Label("dl_results")
	DL.stats={}
	for i,k in ipairs({"dl_native","dl_control","dl_ours","dl_both"}) do
		DL.stats[i]={label=results:Label(k)}
	end
	results:Button("dl_clear",function()
		if DL.job then return end
		DL.rows,DL.last,DL.round={},nil,0
		for i,stat in ipairs(DL.stats) do
			stat.spell=nil
			stat.label:Name(modes[i])
		end
		ui.dl_result:Name(L("dl_results"))
		report(L("dl_idle"))
	end)
	results:Button("dl_csv",function()
		local keys={"mode","spell","priority","trial","unit","main","target","monitored","start","release","hp","gap","impact_gap","outside","reaction","orders","action","last","movement","jump","dig_ready","blink_ready","blink","dig","damage","spell_damage","loss","closest","mod","control"}
		Log.Write("[DodgerLab] "..table.concat(keys,","))
		for _,row in ipairs(DL.rows) do
			local cells={}
			for i,key in ipairs(keys) do cells[i]=row[key]==nil and "" or tostring(row[key]) end
			Log.Write("[DodgerLab] "..table.concat(cells,","))
		end
		report("CSV · debug.log · "..#DL.rows)
	end)
end

do
	local tab = UI.Create("Scripts", "Scripts", "Lobby Tests")
	tab:Icon("\u{f0c3}")
	Bots.lab_menu(tab)
	DL.menu(tab)
	ui.enable:SetCallback(function()
		local off = not ui.enable:Get()
		if off then
			if Bots.waves and Engine.IsInGame() and GameRules.GetMatchID()==Bots.waves and host_status().lab and host_status().local_host then
				Engine.ExecuteCommand("dota_creeps_no_spawning_disable")
				Bots.waves=nil
			end
			Bots.cancel_pending()
		end
		ui.lab_start:Disabled(off or launch.stage ~= "idle")
		for _, widget in ipairs(controls) do widget:Disabled(off) end
	end, true)
	show_launch()
end

function script.OnUpdate()
	MT.call(MT.tick)
	DL.tick()
	run_kit()
	Bots.check_gear()
	Bots.check_respawn()
end

function script.OnGameEnd()
	Bots.waves=nil
	Bots.rounds=nil
	Bots.cancel_pending()
	Bots.revive_status=nil
	lobby_cache={at=0,value=false}
	MT.call(MT.finish,"game_end")
	DL.stop(L("dl_idle"))
	Bots.funded = nil
	if launch.stage == "idle" then
		launch.result, launch.version = nil, nil
		show_launch()
	end
	job, result = nil, "idle"
	progress_view = { key = "lt_quick" }
	ui.progress:Visible(false)
	last_command = ""
end

function script.OnScriptsLoaded()
	MT.call(MT.ready)
	restore()
	if type(ai_bridge) ~= "table" or type(ai_bridge.tool) ~= "function" then return end
	ai_bridge.tool("lobby_tests_status", "Read practice panel status and last requested console command.", {}, function()
		local lab_inventory = Bots.lab_inventory()
		return {
			enabled = ui.enable:Get(),
			in_game = Engine.IsInGame(),
			practice = available(),
			meepo_trace = MT.status(), dodger_lab = DL.status(), lab = Bots.lab_status(), arc_inventory = lab_inventory and lab_inventory.arc, lab_inventory = lab_inventory, requested_mode = launch.mode,
			last_command = last_command,
			respawn_status = Bots.revive_status, rounds=Bots.rounds,gear_checks = Bots.checks, gear_active = Bots.gear and Bots.gear.active or false,
			cheats = ConVar.Find("sv_cheats") and ConVar.GetBool(ConVar.Find("sv_cheats")) or false,
			meepo_points = Engine.IsInGame() and Heroes.GetLocal() and Hero.GetAbilityPoints(Heroes.GetLocal()) or nil,
			meepo_blessing = Engine.IsInGame() and Heroes.GetLocal() and owns(Heroes.GetLocal(), "ultimate_scepter_2") or false,
			hero_level = Engine.IsInGame() and Heroes.GetLocal() and NPC.GetCurrentLevel(Heroes.GetLocal()) or nil, kit_status = result, target_level = job and job.target or nil,
			game_phase = Engine.IsInGame() and match_state() or nil,
			clock = Engine.IsInGame() and GameRules.GetDOTATime(true, true) or nil,
			gold = Engine.IsInGame() and Players.GetLocal() and Player.GetTotalGold(Players.GetLocal()) or nil,
			launch_stage = launch.stage, host = host_status(),
			launch_result = launch.result,
			lobby_api = check_packets(),
			in_lobby = Engine.IsInLobby(),
			client_version = client_version(),
			version_source = ui.custom:Get() and "manual" or "default",
		}
	end)
end

return script
