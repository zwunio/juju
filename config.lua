--[[
	juju config manager
	===================

	USAGE
	-----
	local config_manager = loadstring(game:HttpGet("https://raw.githubusercontent.com/zwunio/juju/main/config.lua"))()

	local settings_group = menu.create_group("settings")
	settings_group:create_tab("configs")

	local configs = config_manager.load(lib, settings_group, "configs")

	-- ... create ALL your tabs / sections / elements here ...

	configs.autoload() -- optional: loads the autoload config right now (otherwise it runs automatically
	                   -- as soon as your script has finished creating the menu)

	WHAT YOU GET
	------------
	left   : the list of your configs (tap one to select it, the autoload one has a small marker)
	right  : "manage"   -> name, create new, save, load, delete, refresh
	         "autoload" -> shows the current autoload and lets you set / clear it

	RETURNED OBJECT
	---------------
	configs.refresh()            rebuild the list from the folder
	configs.save(name)           create / overwrite a config
	configs.load(name)           load a config
	configs.delete(name)         delete a config
	configs.set_autoload(name)   set the autoload config (nil clears it)
	configs.autoload()           apply the autoload config (only runs once, configs.autoload(true) forces it)

	OPTIONS (4th argument)
	----------------------
	{ autoload = false }         do not apply the autoload config automatically

	Configs are stored in  <custom_folder>/configs/<name>.cfg  and the autoload choice in
	<custom_folder>/data.dat  (the same place the ui itself reads it from on startup).
]]

local config_manager = {}

function config_manager.load(lib, target_group, tab_name, options)
	options = options or {}

	local menu              = lib["menu"]
	local flags             = lib["flags"]
	local create_connection = lib["create_connection"]
	local menu_references   = lib["menu_references"]
	local http_service      = game:GetService("HttpService")

	-- -----------------------------------------------------------------
	--  files
	-- -----------------------------------------------------------------

	local root        = getgenv().custom_folder or "juju recode"
	local configs_dir = root .. "/configs"
	local data_path   = root .. "/data.dat"

	if not isfolder(root) then
		makefolder(root)
	end
	if not isfolder(configs_dir) then
		makefolder(configs_dir)
	end

	local function path_of(name)
		return configs_dir .. "/" .. name .. ".cfg"
	end

	-- -----------------------------------------------------------------
	--  helpers
	-- -----------------------------------------------------------------

	local function notify(text, kind)
		menu.new_notification(text, kind or 1) -- 1 = success, 2 = alert, 3 = error
	end

	local function clean(name)
		if type(name) ~= "string" then
			return ""
		end
		name = name:gsub("^%s+", "")
		name = name:gsub("%s+$", "")
		return name
	end

	-- 1 - 32 characters, none of the characters that are not allowed in file names (and no dots)
	local function is_valid(name)
		return name ~= "" and #name <= 32 and not name:find('[/\\:%*%?"<>|%.]')
	end

	local function short(text, limit)
		limit = limit or 14
		if #text > limit then
			return text:sub(1, limit - 2) .. ".."
		end
		return text
	end

	-- the ui keeps the autoload choice (and its other settings) in data.dat; only touch the autoload key
	local function read_data()
		local ok, data = pcall(function()
			return http_service:JSONDecode(readfile(data_path))
		end)
		return (ok and type(data) == "table") and data or {}
	end

	local function set_autoload(name)
		local data = read_data()
		data["autoload"] = name -- nil removes the key
		pcall(writefile, data_path, http_service:JSONEncode(data))
		menu["autoload"] = name
	end

	-- -----------------------------------------------------------------
	--  interface
	-- -----------------------------------------------------------------

	-- left column: the list
	local config_list = target_group:create_panel_section(tab_name, "configs", 1, false, false)
	menu_references["config_list"] = config_list

	-- right column: manage + autoload (they size themselves and stack under each other)
	local manage = target_group:create_section(tab_name, "manage", 2)

	local name_box = manage:create_element(
		{ ["name"] = "name", ["tip"] = "type a name and press create" },
		{ ["textbox"] = { ["flag"] = "!config_name_input", ["default"] = "" } }
	)

	local function button(section, name, confirmation)
		return section:create_element({ ["name"] = name }, {
			["button"] = { ["confirmation"] = confirmation },
		})
	end

	local btn_create  = button(manage, "create new", false)
	local btn_save    = button(manage, "save selected", true)
	local btn_load    = button(manage, "load selected", false)
	local btn_delete  = button(manage, "delete selected", true)
	local btn_refresh = button(manage, "refresh list", false)

	local autoload_section = target_group:create_section(tab_name, "autoload", 2)

	local info_autoload = autoload_section:create_element({ ["name"] = "current" }, { ["info"] = {} })
	local btn_set       = button(autoload_section, "use selected", false)
	local btn_clear     = button(autoload_section, "clear autoload", false)

	-- -----------------------------------------------------------------
	--  list
	-- -----------------------------------------------------------------

	local function selected_name()
		local selected = config_list["selected"]
		return selected and selected["name"] or nil
	end

	local function update_info()
		local name = menu["autoload"]
		info_autoload:set_info("Text", (name and name ~= "") and short(name) or "none")
	end

	local function refresh()
		-- remove everything that is currently listed
		local elements = config_list["elements"]
		for i = #elements, 1, -1 do
			local element = elements[i]
			if element then
				config_list:remove_item(element["name"], false, true)
			end
		end

		local ok, names = pcall(menu.get_config_list)
		if not ok or type(names) ~= "table" then
			names = {}
		end

		table.sort(names, function(a, b)
			return a:lower() < b:lower()
		end)

		local icons = menu["icons"] -- { config = ..., autoload = ... } (exposed by the ui)

		for _, name in names do
			local item_icons = nil

			if icons then
				if menu["autoload"] == name then
					item_icons = { icons["autoload"], icons["config"] }
				else
					item_icons = { icons["config"] }
				end
			end

			config_list:add_item({ ["text"] = name, ["icons"] = item_icons })
		end

		update_info()
	end

	create_connection(config_list["on_selection_change"], function(name)
		if name then
			name_box:set_textbox(name)
		end
	end)

	-- -----------------------------------------------------------------
	--  actions
	-- -----------------------------------------------------------------

	local function save(name)
		name = clean(name)

		if not is_valid(name) then
			notify("invalid config name", 3)
			return false
		end

		local ok, err = pcall(menu.save_config, name)
		if not ok then
			warn("[config] save failed:", err)
			notify("could not save " .. short(name, 18), 3)
			return false
		end

		return true
	end

	local function load_config(name)
		name = clean(name)

		if not is_valid(name) or not isfile(path_of(name)) then
			notify("config not found", 3)
			return false
		end

		local ok, err = pcall(menu.load_config, name)
		if not ok then
			warn("[config] load failed:", err)
			notify("could not load " .. short(name, 18), 3)
			return false
		end

		return true
	end

	local function delete(name)
		name = clean(name)

		if not is_valid(name) or not isfile(path_of(name)) then
			notify("config not found", 3)
			return false
		end

		delfile(path_of(name))

		if menu["autoload"] == name then
			set_autoload(nil)
		end

		return true
	end

	local function require_selected()
		local name = selected_name()

		if not name then
			notify("select a config from the list first", 2)
		end

		return name
	end

	create_connection(btn_create["on_clicked"], function()
		local name = clean(flags["!config_name_input"])

		if not is_valid(name) then
			notify("invalid name (max 32 characters, no . / \\ : * ? \" < > |)", 3)
			return
		end

		if isfile(path_of(name)) then
			notify("'" .. short(name, 18) .. "' already exists, select it and press save", 2)
			return
		end

		if save(name) then
			refresh()
			notify("created config: " .. short(name, 18), 1)
		end
	end)

	create_connection(btn_save["on_clicked"], function()
		local name = require_selected()

		if name and save(name) then
			refresh()
			notify("saved config: " .. short(name, 18), 1)
		end
	end)

	create_connection(btn_load["on_clicked"], function()
		local name = require_selected()

		if name and load_config(name) then
			notify("loaded config: " .. short(name, 18), 1)
		end
	end)

	create_connection(btn_delete["on_clicked"], function()
		local name = require_selected()

		if name and delete(name) then
			refresh()
			notify("deleted config: " .. short(name, 18), 1)
		end
	end)

	create_connection(btn_refresh["on_clicked"], function()
		refresh()
		notify("config list refreshed", 1)
	end)

	create_connection(btn_set["on_clicked"], function()
		local name = require_selected()

		if not name then
			return
		end

		set_autoload(name)
		refresh()
		notify("autoload set to " .. short(name, 18), 1)
	end)

	create_connection(btn_clear["on_clicked"], function()
		if not menu["autoload"] then
			notify("no autoload config is set", 2)
			return
		end

		set_autoload(nil)
		refresh()
		notify("autoload cleared", 1)
	end)

	-- -----------------------------------------------------------------
	--  autoload
	-- -----------------------------------------------------------------

	local autoload_done = false

	local function run_autoload(force)
		if autoload_done and not force then
			return
		end
		autoload_done = true

		local name = menu["autoload"]

		if not name or name == "" then
			return
		end

		if not is_valid(name) or not isfile(path_of(name)) then
			notify("autoload config '" .. short(name, 18) .. "' was not found", 2)
			return
		end

		if load_config(name) then
			notify("autoloaded config: " .. short(name, 18), 1)
		end
	end

	refresh()

	-- run after the rest of the script has created its elements (a config can only fill what already exists)
	if options["autoload"] ~= false then
		task.defer(run_autoload)
	end

	return {
		["list"]         = config_list,
		["manage"]       = manage,
		["refresh"]      = refresh,
		["save"]         = save,
		["load"]         = load_config,
		["delete"]       = delete,
		["set_autoload"] = function(name)
			set_autoload(name)
			refresh()
		end,
		["autoload"]     = run_autoload,
	}
end

return config_manager
