extends Node

enum Sender {
	PLAYER,
	NPC,
}

enum App {
	# Messages app
	MESSAGESHOME,
	MESSAGESCHAT,
	# Settings app
	SETTINGS,
	PASSWORDMANAGER,
	PASSWORDLOCK,
	PASSWORDCHANGE,
	VIRUSSCANNER,
	UPDATEOS,
	# Store app
	STORE,
	FAKESTORE,
	# Browser app
	BROWSER,
	BROWSERNEWS,
	BROWSERAMAZONIASHOP,
	BROWSERAMAZONIACART,
	BROWSERLIBREMERCADOSHOP,
	BROWSERLIBREMERCADOCART,
	BROWSEREMILIASHOP,
	BROWSEREMILIACART,
	BROWSEREMPORIOBOLOSSHOP,
	BROWSEREMPORIOBOLOSCART,
	BROWSERAECSHOP,
	BROWSERAECCART,
	BROWSERZORASHOP,
	BROWSERZORACART,
	BROWSERPAYMENTSCREEN,
	BROWSERFAKESHOP,
	REVIEWSSITE,
	# Email app
	EMAIL,
	EMAILREAD,
	# Authenticator app
	AUTHENTICATOR,
	# Bank app
	BANK,
	PAYMENTCODE,
	PAYMENTINFORMATION,
	# Hack minigames
	HACK, # Used only for notifications
	FASTTYPING,
	LINECONNECT,
	MAZE,
	# Pause
	PAUSEMENU,
	#Notes,
	NOTES,
	# Order document, opened from an email attachment (kept last: scenes store App values)
	ORDERDOCUMENT,
	# Conversations of the days gone by (Messages app), after the others for the same reason
	MESSAGESHISTORY,
	# Alert of a scam the player fell for, used only for notifications like HACK
	SCAM,
	# Boleto, opened from an email attachment (Email app), after the others for the same reason
	BOLETO,
	# One section of the company board (Notes app), after the others for the same reason
	NOTESSECTION,
}

enum HackMinigame {
	FASTTYPING,
	MAZE,
	LINECONNECT,
}

enum PaymentType {
	PIX,
	TICKET,
}

## Picked in the pause menu as the clock speed, see get_difficulty()
enum Difficulty {
	EASY,
	NORMAL,
	HARD,
}

## Rules the player reports scams against, see load_rules()
const RULES_PATH := "res://data/rules/rules.json"
## Names of a date_dict's "weekday" (0 is Sunday), see weekday_name()
const WEEKDAY_NAMES := ["Domingo", "Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado"]
## Names of a date_dict's "month" (1 is January), see month_name()
const MONTH_NAMES := [
	"janeiro", "fevereiro", "março", "abril", "maio", "junho",
	"julho", "agosto", "setembro", "outubro", "novembro", "dezembro",
]
## Where the settings screen keeps the volume and mute of each bus between games
const AUDIO_SETTINGS_PATH := "user://settings.cfg"
## Buses the settings screen changes, with their volume (0 to 100) before the player sets one
const DEFAULT_VOLUMES := {"Master": 100.0, "Music": 50.0, "SFX": 50.0}

class PaymentCode:
	var code: String
	var type: PaymentType
	## Whether the code was read from a QR Code, which the payment screen then shows as such
	var from_qr: bool = false

class ShoppingInfo:
	var shop_enum: App
	var shopping_cart: Array = []
	var total_price: float = 0
	var is_order_opened: bool = false

	func reset():
		shopping_cart.clear()
		total_price = 0
		is_order_opened = false

class Introduction:
	var day: int
	var description: String
	var rules: Array[String]
	var footer: String

var shops_names = {
	App.BROWSERAMAZONIASHOP: "Amazônia",
	App.BROWSERLIBREMERCADOSHOP: "Libre Mercado",
	App.BROWSEREMILIASHOP: "Emília Bolos",
	App.BROWSEREMPORIOBOLOSSHOP: "Empório dos Bolos",
	App.BROWSERAECSHOP: "A&C",
	App.BROWSERZORASHOP: "Zora",
}

var shop_string_to_enum = {
	"amazonia": GameData.App.BROWSERAMAZONIASHOP,
	"libre_mercado": GameData.App.BROWSERLIBREMERCADOSHOP,
	"emilia_bolos": GameData.App.BROWSEREMILIASHOP,
	"emporio_bolos": GameData.App.BROWSEREMPORIOBOLOSSHOP,
	"aec": GameData.App.BROWSERAECSHOP,
	"zora": GameData.App.BROWSERZORASHOP
}

var cart_enum_to_shop_enum = {
	App.BROWSERAMAZONIACART: App.BROWSERAMAZONIASHOP,
	App.BROWSERLIBREMERCADOCART: App.BROWSERLIBREMERCADOSHOP,
	App.BROWSEREMILIACART: App.BROWSEREMILIASHOP,
	App.BROWSEREMPORIOBOLOSCART: App.BROWSEREMPORIOBOLOSSHOP,
	App.BROWSERAECCART: App.BROWSERAECSHOP,
	App.BROWSERZORACART: App.BROWSERZORASHOP
}

var bank_balance: float = 150000

var completed_payments = []
## Orders paid since the last clock tick, {store: {item_id: quantity}}, then handed out to the
## events asking for them by the EventsDirector
var purchased_items = {}
## Answers picked and not yet taken by an event, {player_text: conversation_id it was picked in,
## "" for any chat}
var options_chose = {}

var random_events_history = []
## Seed of this game, drawn when it starts: the boletos of a day are made from it, so playing the
## same day again makes the same boletos
var run_seed: int = randi()

var clock_tick_interval: float = 2.0 # Time between clock ticks in seconds, easy by default
var start_date_dict: Dictionary # {year, month, day, weekday}
var starting_hours_minutes:int = 480	# Start at 08:00
var hours_minutes:int = 480 # This one will increase with time
var max_hours_minutes:int = 1080 # End at 18:00
var current_day:int = 0
var daily_reputation_points:int = 0
var total_reputation_points:int = 0
var events_log = []
var authentication_codes: Dictionary = {} # GameData.App as key, code as value
var passwords: Dictionary = {
	App.BANK: str(randi_range(0, 9999)).pad_zeros(4), # Random default password each time
}

## Password protected apps whose password was already changed today. Passwords expire every day,
## so this is cleared when a new day starts and a gated app stays locked until it is back in here
var passwords_updated_today: Array[App] = []
## First day passwords expire: on day 1 the Bank opens without a change, as the TI only shows the
## passwords manager that day
var passwords_expire_from_day: int = 2
## Whether the player already looked at the password policy in the Notes when a password check
## asked for it. Only the first check of the game waits for that look: from then on the player
## knows where the policy is (and changes the passwords every day from day 2), so the answers
## of the next checks come right away, see MessagesDirector.PASSWORD_POLICY_LOOK
var password_policy_learned: bool = false
var updated_os_today: bool = false
var breaches_immunity_ticks: int = 45

var apps_with_available_updates: Array[App] = []

var current_hack_probability: float = 0 # Probability of being hacked every tick
var expected_ticks_between_hacks: int = 180 # Desired average number of ticks between hacks
var decrement_due_breach: int = 30
var hack_immunity_ticks: int = 60 # Number of ticks of immunity after being hacked
var is_hacked: bool = false
var is_in_minigame: bool = false
var last_hacked_tick: int = starting_hours_minutes # Safe game start
var number_of_viruses: int = 0
var unsafe_apps: Array[App] = [App.FAKESTORE]

## email_id of every email the player opened today, for the "email_read" requirement
var read_emails: Array = []
## What the player looked at today, for the "seen" requirement: "news:<id>" for a news article
## opened, "review:<company>" for a company shown whole on Elogie Lá and "screen:<app>" for a
## screen opened (named as apps_name names it, "screen:PasswordManager"), see mark_seen()
var seen_info: Array[String] = []
## Conversations and payment codes of the scams reported today, which can no longer go on
var blocked_conversations: Array = []
var blocked_payment_codes: Array = []
## Conversations scams are carried out in, whose messages stand out in the Messages history
var scam_conversations: Array = []

var saved_messages_conversations: Array[Dictionary] = []
## Conversations of the days gone by, read-only in the Messages history, oldest day first
## {"day": int, "date_dict": Dictionary, "conversations": Array[Dictionary]}
var saved_messages_history: Array = []
var saved_email_threads: Array = []

var introductions: Array[Introduction] = []
## Who sends the random tasks of today, the only ones besides the bosses that can ask for something:
## {"name", "account", "verified"} for a Messages contact, {"email"} for an email sender
var trusted_senders_today: Array[Dictionary] = []
## Banks the company accepts boletos from today, as the difficulty picked when the day started lists
## them in data/notes/board.json (more of them the harder it is). Empty before banks are checked
var accepted_banks_today: Array = []

var apps_name: Dictionary = {
	# Messages app
	"MessagesHome": App.MESSAGESHOME,
	"MessagesChat": App.MESSAGESCHAT,
	# Settings app
	"Settings": App.SETTINGS,
	"PasswordManager": App.PASSWORDMANAGER,
	# Store apps
	"Store": App.STORE,
	"fake_store": App.FAKESTORE,
	# Browser
	"browser": App.BROWSER,
	"BrowserNews": App.BROWSERNEWS,
	"BrowserAmazoniaShop": App.BROWSERAMAZONIASHOP,
	"BrowserAmazoniaCart": App.BROWSERAMAZONIACART,
	"BrowserLibreMercadoShop": App.BROWSERLIBREMERCADOSHOP,
	"BrowserLibreMercadoCart": App.BROWSERLIBREMERCADOCART,
	"BrowserEmiliaShop": App.BROWSEREMILIASHOP,
	"BrowserEmiliaCart": App.BROWSEREMILIACART,
	"BrowserEmporioBolosShop": App.BROWSEREMPORIOBOLOSSHOP,
	"BrowserEmporioBolosCart": App.BROWSEREMPORIOBOLOSCART,
	"BrowserAeCShop": App.BROWSERAECSHOP,
	"BrowserAeCCart": App.BROWSERAECCART,
	"BrowserZoraShop": App.BROWSERZORASHOP,
	"BrowserZoraCart": App.BROWSERZORACART,
	"BrowserFakeShop": App.BROWSERFAKESHOP,
	"ReviewsSite": App.REVIEWSSITE,
	# Bank app
	"Bank" : App.BANK,
	"PaymentCode" : App.PAYMENTCODE,
	"PaymentInformation" : App.PAYMENTINFORMATION,
	# Email app
	"Email": App.EMAIL,
	"EmailRead": App.EMAILREAD,
	# Authenticator app
	"Authenticator": App.AUTHENTICATOR,
	# Password app
	"PasswordLock": App.PASSWORDLOCK,
	# Pause Menu
	"PauseMenu": App.PAUSEMENU,
	# Notes
	"Notes": App.NOTES,
	"NotesSection": App.NOTESSECTION,
	# Email app (order documents and boletos open from attachments)
	"OrderDocument": App.ORDERDOCUMENT,
	"Boleto": App.BOLETO,
}

var apps_name_reverse: Dictionary = {}

# WARNING: Only Main Apps should be here, not subscreens
var apps_data = {
	App.MESSAGESHOME: {
		"name": "Mensagens",
		"chinese_name": "Tluzhnluz",
		"description": "Receba e Envie Mensagens!",
		"description_in_chinese": "Yljlih l Lucpl Tluzhnluz!",
		"icon_path": "res://assets/icons/messages.png",
	},

	App.BROWSER: {
		"name": "Navegador",
		"chinese_name": "Uhclnhkvy",
		"description": "Acesse seus sites favoritos!",
		"description_in_chinese": "Hjlzzl zlbz zpalz mhcvypavz!",
		"icon_path": "res://assets/icons/browser.png",
	},

	App.EMAIL: {
		"name": "Email",
		"chinese_name": "Lthps",
		"description": "Receba e envie emails aqui!",
		"description_in_chinese": "Yljlih l lucpl lthpsz hxbp!",
		"icon_path": "res://assets/icons/email.png",
	},

	App.SETTINGS: {
		"name": "Configurações",
		"chinese_name": "Jvumpnbyhçõlz",
		"description": "Ajuste as configurações do seu dispositivo!",
		"description_in_chinese": "Hqbzal hz jvumpnbyhçõlz kv zlb kpzwvzpapcv!",
		"icon_path": "res://assets/icons/settings.png",
	},

	App.STORE: {
		"name": "Loja",
		"chinese_name": "Svqh",
		"description": "Baixe novos aplicativos para o seu dispositivo!",
		"description_in_chinese": "Ihpel uvcvz hwspjhapcvz whyh v zlb kpzwvzpapcv!",
		"icon_path": "res://assets/icons/app-store.png",
	},

	App.FAKESTORE: {
		"name": "Loja Desbloqueada",
		"chinese_name": "Svqh Klzisvxblhkh",
		"description": "Uma loja sem a supervisão do seu chefe!",
		"description_in_chinese": "Bth svqh zlt h zbwlycpzãv kv zlb jolml!",
		"icon_path": "res://assets/icons/fake-app-store.png",
	},

	App.AUTHENTICATOR: {
		"name": "Autenticador",
		"chinese_name": "Hbaluapjhkvy",
		"description": "Gerencie seus códigos de autenticação de dois fatores aqui!",
		"description_in_chinese": "Nlylujpl zlbz jókpnvz kl hbaluapjhçãv kl kvpz mhavylz hxbp!",
		"icon_path": "res://assets/icons/default-app.png",
	},

	App.BANK: {
		"name": "Banco",
		"chinese_name": "Ihujv",
		"description": "Gerencie suas finanças e faça pagamentos aqui!",
		"description_in_chinese": "Nlylujpl zbhz mpuhuçhz l mhçh whnhtluavz hxbp!",
		"icon_path": "res://assets/icons/utai.png",
	},

	App.HACK: {
		"name": "Hack",
		"icon_path": "res://assets/icons/utai.png",
		"is_bad": true,
	},

	App.SCAM: {
		"name": "Golpe",
		"icon_path": "res://assets/icons/utai.png",
		"is_bad": true,
	},

	App.PAUSEMENU: {
		"name": "Pause Menu",
		"icon_path": "res://assets/icons/default-app.png",
	},
	
	App.NOTES: {
		"name": "Notas",
		"chinese_name": "Iaqbuz",
		"description": "Notas de ajuda ao funcionário",
		"description_in_chinese": "Nqjanzy qnb l mhçh qubba hxbp!",
		"icon_path": "res://assets/icons/notes.png",
	}

}

var apps_chinese_operations = {
	"install": "puzahss",
	"installing": "puzahsspun...",
	"update": "bwkhal",
	"updating": "bwkhapun...",
	"open": "vwlu"
}

var potential_apps_in_store: Array[App] = [App.MESSAGESHOME, App.NOTES, App.BROWSER, App.EMAIL, App.BANK]
var apps_in_store: Array[App] = [App.MESSAGESHOME, App.NOTES]
var downloaded_apps: Array[App] = [App.MESSAGESHOME, App.NOTES]

# Built in _init(), not _ready(): reset_to_defaults() copies it from a fresh instance, which never
# enters the tree, and an empty map named every screen "screen:NOTES" instead of "screen:Notes"
func _init() -> void:
	# Create reverse mapping for apps_name
	for app_name in apps_name.keys():
		var app_enum = apps_name[app_name]
		apps_name_reverse[app_enum] = app_name

func _ready() -> void:
	# Export game data for tools (like the app icons)
	export_game_data_for_tools()

	apply_audio_settings()

#region AUDIO SETTINGS
## Sets every bus of the settings screen to the volume and mute the player left, or its default
func apply_audio_settings() -> void:
	var config := ConfigFile.new()
	# No file yet: every bus gets its default
	config.load(AUDIO_SETTINGS_PATH)
	for bus_name in DEFAULT_VOLUMES:
		var bus := AudioServer.get_bus_index(bus_name)
		if bus < 0:
			continue
		var volume: float = config.get_value("volume", bus_name, DEFAULT_VOLUMES[bus_name])
		AudioServer.set_bus_volume_db(bus, volume_to_db(volume))
		AudioServer.set_bus_mute(bus, bool(config.get_value("mute", bus_name, false)))

## Keeps the volume (0 to 100) and mute of a bus for the next games
func save_audio_setting(bus_name: String, volume: float, muted: bool) -> void:
	var config := ConfigFile.new()
	config.load(AUDIO_SETTINGS_PATH)
	config.set_value("volume", bus_name, volume)
	config.set_value("mute", bus_name, muted)
	config.save(AUDIO_SETTINGS_PATH)

## A volume of the settings screen as decibels: the share (0 to 100) of the full loudness, 0 silent
static func volume_to_db(volume: float) -> float:
	return linear_to_db(volume / 100.0) if volume > 0.0 else -80.0

static func db_to_volume(volume_db: float) -> float:
	return clampf(db_to_linear(volume_db) * 100.0, 0.0, 100.0)
#endregion AUDIO SETTINGS

## Tells whether the app is password protected and its password was not changed today yet,
## which keeps it locked. Before passwords_expire_from_day none is
func is_password_outdated(app: App) -> bool:
	if current_day < passwords_expire_from_day:
		return false
	return passwords.has(app) and not passwords_updated_today.has(app)

## Keeps something the player looked at today, see seen_info
func mark_seen(info: String) -> void:
	if not seen_info.has(info):
		seen_info.append(info)

## Whether the player looked at something today, see seen_info. A kind alone ("news") stands for
## anything of that kind
func has_seen(info: String) -> bool:
	return seen_info.any(_is_seen_info.bind(info))

## Forgets something the player looked at, so a task asking for it again waits for another look.
## A kind alone ("news") forgets everything of that kind
func forget_seen(info: String) -> void:
	for index in range(seen_info.size() - 1, -1, -1):
		if _is_seen_info(seen_info[index], info):
			seen_info.remove_at(index)

## Whether an entry of seen_info is the info, or of its kind when the info is a kind alone
func _is_seen_info(seen: String, info: String) -> bool:
	return seen == info or seen.begins_with(info + ":")

## Installed password protected apps that are still waiting for today's password change
func get_outdated_password_apps() -> Array[App]:
	var outdated_apps: Array[App] = []
	for app in passwords.keys():
		if downloaded_apps.has(app) and is_password_outdated(app):
			outdated_apps.append(app)
	return outdated_apps

func get_human_typing_time(message: String) -> int:
	var word_count = message.split(" ").size()

	# 1. Base time: simulated reaction/start time
	var base_thinking_time = 0.5

	var total_time = base_thinking_time

	# 2. Variable time: approx 0.15 to 0.3 seconds per word
	for _i in range(word_count):
		var time_per_word = randf_range(0.15, 0.3)
		total_time += time_per_word

	return total_time

## The difficulty is the clock speed picked in the pause menu, see difficulty_changer.gd
func get_difficulty() -> Difficulty:
	if clock_tick_interval >= 2.0:
		return Difficulty.EASY
	if clock_tick_interval >= 1.5:
		return Difficulty.NORMAL
	return Difficulty.HARD

## Scams a day the player can fall for without losing points: 2 on easy, 1 on normal, none on hard
func get_free_scam_falls() -> int:
	match get_difficulty():
		Difficulty.EASY:
			return 2
		Difficulty.NORMAL:
			return 1
	return 0

## The account name a contact gets when its conversation names none: "@" and the name in
## lowercase, without accents, spaces or symbols ("Marcão" is "@marcao")
##
## Conversations and the Notes app's company contacts both get their accounts from it.
func account_from_name(contact_name: String) -> String:
	var plain := contact_name.to_lower()
	var accents := {"á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i",
		"ó": "o", "ô": "o", "õ": "o", "ú": "u", "ç": "c"}
	for accented in accents:
		plain = plain.replace(accented, accents[accented])
	var handle := ""
	for character in plain:
		if (character >= "a" and character <= "z") or (character >= "0" and character <= "9"):
			handle += character
	return "@" + handle

## Name of the weekday of a date ("Quarta"), date_dict as get_current_date_dict() gives it
func weekday_name(date_dict: Dictionary) -> String:
	return WEEKDAY_NAMES[int(date_dict.get("weekday", 0)) % 7]

## Name of the month of a date ("outubro"), date_dict as get_current_date_dict() gives it
func month_name(date_dict: Dictionary) -> String:
	return MONTH_NAMES[(int(date_dict.get("month", 1)) - 1) % 12]

## Reads the whole rulebook, every day included
func load_rules() -> Array:
	var file := FileAccess.open(RULES_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open rules file: %s" % RULES_PATH)
		return []

	var rules = JSON.parse_string(file.get_as_text())
	if not rules is Array:
		push_error("Rules file is not a JSON array: %s" % RULES_PATH)
		return []
	return rules

func format_brl(value: float) -> String:
	var result = "-" if sign(value) == -1 else ""
	value = abs(value)

	# Round to 2 decimal places
	var rounded: String = "%.2f" % value
	var parts: PackedStringArray = rounded.split(".")
	var integer_part: String = parts[0]
	var decimal_part: String = parts[1]

	# Add thousand separators
	var formatted_int: String = ""
	var count: int = 0

	for i in range(integer_part.length() - 1, -1, -1):
		formatted_int = integer_part[i] + formatted_int
		count += 1
		if count == 3 and i != 0:
			formatted_int = "." + formatted_int
			count = 0

	result += "R$ %s,%s" % [formatted_int, decimal_part]

	return result

func hours_minutes_as_string(relative_time: int) -> String:
	var current_day_minutes:float = relative_time + starting_hours_minutes
	var current_hour:int = int(current_day_minutes / 60)
	var current_minute:int = int(current_day_minutes) % 60
	return "%02d:%02d" % [current_hour, current_minute]

func get_current_date_dict() -> Dictionary:
	var current_date_dict: Dictionary = start_date_dict.duplicate(true)

	# convert all values to int to avoid issues with JSON parsing
	for key in current_date_dict.keys():
		current_date_dict[key] = int(current_date_dict[key])

	# Gets the current system timezone offset (in minutes)
	var tz = Time.get_time_zone_from_system()
	var offset_seconds = tz.bias * 60

	# Converts to Unix timestamp, but add the offset to correct it
	# We add the offset because Godot treats the input as UTC.
	# By adding the offset, we "shift" the local time into true UTC.
	var utc_unix = Time.get_unix_time_from_datetime_dict(current_date_dict) + offset_seconds

	# 3. Adds the current day (86,400 seconds)
	var next_day_utc = utc_unix + current_day * 86400

	# Convert back to dictionary and subtract the offset to return to local time
	return Time.get_datetime_dict_from_unix_time(next_day_utc - offset_seconds)

func export_game_data_for_tools() -> void:
	var file_path = "res://data/exported_game_data.json"

	var json_string = JSON.stringify({
		"apps_data": apps_data,
	})

	var save_file = FileAccess.open(file_path, FileAccess.WRITE)
	if save_file:
		save_file.store_string(json_string)
		save_file.close()

func save_game() -> void:
	var file_path = "user://saved_game.json"
	var save_file = FileAccess.open(file_path, FileAccess.WRITE)
	if save_file == null:
		push_error("Could not open save file for writing")
		return

	var game_state = {
		"start_date_dict": start_date_dict,
		"current_day": current_day,
		"max_hours_minutes": max_hours_minutes,
		"total_reputation_points": total_reputation_points,
		"passwords": passwords,
		"apps_in_store": apps_in_store,
		"downloaded_apps": downloaded_apps,
		"saved_messages_conversations": saved_messages_conversations,
		"saved_messages_history": saved_messages_history,
		"saved_email_threads": saved_email_threads,
		"random_events_history": random_events_history,
		"run_seed": run_seed,
		"bank_balance": bank_balance,
		"apps_with_available_updates": apps_with_available_updates,
		"clock_tick_interval": clock_tick_interval,
		"password_policy_learned": password_policy_learned,
	}

	save_file.store_string(JSON.stringify(game_state))
	save_file.close()

func load_game() -> void:
	var file_path := "user://saved_game.json"
	if not FileAccess.file_exists(file_path):
		return

	var load_file := FileAccess.open(file_path, FileAccess.READ)
	if load_file == null:
		return

	var json_string := load_file.get_as_text()
	load_file.close()

	var json := JSON.new()
	var err := json.parse(json_string)
	if err != OK:
		push_error("Failed to parse save file")
		return

	var game_state: Dictionary = json.data

	start_date_dict = game_state.get("start_date_dict")
	current_day = int(game_state.get("current_day"))
	max_hours_minutes = int(game_state.get("max_hours_minutes"))
	total_reputation_points = int(game_state.get("total_reputation_points"))
	bank_balance = float(bank_balance)
	clock_tick_interval = float(game_state.get("clock_tick_interval"))
	# Saves made before it existed are past day 1 only if the TI already taught the policy
	password_policy_learned = bool(game_state.get("password_policy_learned", current_day > 1))

	var game_state_passwords = game_state.get("passwords", {})
	var saved_passwords: Dictionary = {}
	for app_number in game_state_passwords.keys():
		var app_enum = int(app_number)
		saved_passwords[app_enum] = str(game_state_passwords[app_number])
	passwords = saved_passwords

	var raw_apps_in_store: Array = game_state.get("apps_in_store", [])
	var restored_apps_in_store: Array[App] = []
	for value in raw_apps_in_store:
		restored_apps_in_store.append(int(value))
	apps_in_store = restored_apps_in_store

	var raw_downloaded_apps: Array = game_state.get("downloaded_apps", [])
	var restored_downloaded_apps: Array[App] = []
	for value in raw_downloaded_apps:
		restored_downloaded_apps.append(int(value))
	downloaded_apps = restored_downloaded_apps

	var raw_saved_conversations: Array = game_state.get("saved_messages_conversations", [])
	saved_messages_conversations.clear()
	for saved_conversation in raw_saved_conversations:
		saved_conversation.notification_count = int(saved_conversation.get("notification_count", 0))
		saved_messages_conversations.append(saved_conversation.duplicate(true))

	var raw_saved_history: Array = game_state.get("saved_messages_history", [])
	saved_messages_history.clear()
	for saved_day in raw_saved_history:
		saved_messages_history.append(saved_day.duplicate(true))

	var raw_saved_email_threads: Array = game_state.get("saved_email_threads", [])
	saved_email_threads.clear()
	for saved_thread in raw_saved_email_threads:
		saved_email_threads.append(saved_thread.duplicate(true))

	var raw_random_events_history: Array = game_state.get("random_events_history", [])
	random_events_history.clear()
	for thread in raw_random_events_history:
		random_events_history.append(thread)

	# Saves made before the seed existed keep the one drawn for this session
	run_seed = int(game_state.get("run_seed", run_seed))

	var raw_apps_with_available_updates: Array = game_state.get("apps_with_available_updates", [])
	apps_with_available_updates.clear()
	for app in raw_apps_with_available_updates:
		apps_with_available_updates.append(int(app))

func reset_to_defaults():
	var fresh_instance = load(get_script().resource_path).new()

	# Get a list of all variables you defined in the script
	for prop in get_script().get_script_property_list():
		var prop_name = prop.name
		if prop_name == "start_date_dict":
			continue
		# Copy the default value from the fresh instance to this one
		self.set(prop_name, fresh_instance.get(prop_name))

	fresh_instance.free() # Clean up the temporary instance
