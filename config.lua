local config_manager = {}

function config_manager.load(lib, target_group, tab_name)
	local menu              = lib["menu"]
	local flags             = lib["flags"]
	local create_connection = lib["create_connection"]
	local menu_references   = lib["menu_references"]

	local http_service = cloneref(game:GetService("HttpService"))
	local file_path = getgenv().custom_folder or "juju recode"
	local configs_dir = file_path .. "/configs"
	local data_file = file_path .. "/data.dat"

	if not isfolder(file_path) then
		makefolder(file_path)
	end
	if not isfolder(configs_dir) then
		makefolder(configs_dir)
	end

	local function save_data_file()
		local data = {
			["notifications"] = flags["!notifications"] ~= false,
			["favorites"] = menu["favorites"] or {},
			["theme"] = menu["theme"] or "",
			["hide_on_load"] = menu["hide_on_load"] or false,
			["autoload"] = menu["autoload"],
		}
		writefile(data_file, http_service:JSONEncode(data))
	end

	local config_list = target_group:create_panel_section(tab_name, "list", 1, false, true)
	menu_references["config_list"] = config_list

	local config_manage = target_group:create_section(tab_name, "manage", 2)

	local config_name_box = config_manage:create_element({ ["name"] = "name" }, {
		["textbox"] = { ["flag"] = "!config_name_input", ["default"] = "" },
	})

	local autoload_dropdown = config_manage:create_element({ ["name"] = "autoload config" }, {
		["dropdown"] = {
			["flag"] = "!autoload_config_select",
			["options"] = menu.get_config_list(),
			["default"] = menu["autoload"] and { menu["autoload"] } or {},
			["multi"] = false,
			["requires_one"] = false,
		},
	})

	local autoload_toggle = config_manage:create_element({ ["name"] = "autoload" }, {
		["toggle"] = {
			["flag"] = "!autoload_enabled",
			["default"] = menu["autoload"] ~= nil and menu["autoload"] ~= "",
		},
	})

	local syncing_autoload = false

	local function sync_autoload_state()
		if syncing_autoload then
			return
		end
		syncing_autoload = true

		local enabled = flags["!autoload_enabled"]
		local chosen = flags["!autoload_config_select"] and flags["!autoload_config_select"][1]

		if enabled and chosen and chosen ~= "" and isfile(configs_dir .. "/" .. chosen .. ".cfg") then
			menu["autoload"] = chosen
		else
			menu["autoload"] = nil
		end

		save_data_file()
		syncing_autoload = false
	end

	local function refresh_list()
		local elements = config_list["elements"]
		for i = #elements, 1, -1 do
			config_list:remove_item(elements[i]["name"], false, true)
		end

		local configs = menu.get_config_list()
		for _, cfg_name in ipairs(configs) do
			config_list:add_item({
				["text"] = cfg_name,
			})
		end

		autoload_dropdown:set_options(configs)

		if menu["autoload"] and isfile(configs_dir .. "/" .. menu["autoload"] .. ".cfg") then
			syncing_autoload = true
			autoload_dropdown:set_dropdown({ menu["autoload"] }, false, true)
			autoload_toggle:set_toggle(true)
			syncing_autoload = false
		elseif menu["autoload"] then
			menu["autoload"] = nil
			syncing_autoload = true
			autoload_dropdown:set_dropdown({}, false, true)
			autoload_toggle:set_toggle(false)
			syncing_autoload = false
			save_data_file()
		end
	end

	create_connection(autoload_toggle["on_toggle_change"], function(enabled)
		if syncing_autoload then
			return
		end
		if enabled then
			local chosen = flags["!autoload_config_select"] and flags["!autoload_config_select"][1]
			if not chosen or chosen == "" then
				local selected = config_list["selected"] and config_list["selected"]["name"]
				local first_cfg = menu.get_config_list()[1]
				chosen = selected or first_cfg
				if chosen then
					syncing_autoload = true
					autoload_dropdown:set_dropdown({ chosen }, false, true)
					syncing_autoload = false
				end
			end
		end
		sync_autoload_state()
	end)

	create_connection(autoload_dropdown["on_dropdown_change"], function(selected_tbl)
		if syncing_autoload then
			return
		end
		local chosen = selected_tbl and selected_tbl[1]
		if chosen and chosen ~= "" and not flags["!autoload_enabled"] then
			syncing_autoload = true
			autoload_toggle:set_toggle(true)
			syncing_autoload = false
		elseif (not chosen or chosen == "") and flags["!autoload_enabled"] then
			syncing_autoload = true
			autoload_toggle:set_toggle(false)
			syncing_autoload = false
		end
		sync_autoload_state()
	end)

	create_connection(config_list["on_selection_change"], function(selected_name)
		if selected_name then
			config_name_box:set_textbox(selected_name)
		end
	end)

	local function sanitize_name(raw)
		if type(raw) ~= "string" then
			return ""
		end
		return (raw:gsub("^%s+", ""):gsub("%s+$", ""))
	end

	local function is_valid_name(name)
		return name ~= "" and not name:find("[/\:%.]")
	end

	local btn_create = config_manage:create_element({ ["name"] = "create" }, {
		["button"] = { ["confirmation"] = false },
	})
	create_connection(btn_create["on_clicked"], function()
		local name = sanitize_name(flags["!config_name_input"])
		if not is_valid_name(name) then
			menu.new_notification("invalid config name", 3)
			return
		end

		if isfile(configs_dir .. "/" .. name .. ".cfg") then
			menu.new_notification("config '" .. name .. "' already exists", 2)
			return
		end

		menu.save_config(name)
		refresh_list()
		menu.new_notification("created config: " .. name, 1)
	end)

	local btn_save = config_manage:create_element({ ["name"] = "save" }, {
		["button"] = { ["confirmation"] = true },
	})
	create_connection(btn_save["on_clicked"], function()
		local selected = config_list["selected"] and config_list["selected"]["name"]
		local name = selected or sanitize_name(flags["!config_name_input"])

		if not is_valid_name(name) then
			menu.new_notification("select or enter a config name", 3)
			return
		end

		menu.save_config(name)
		refresh_list()
		menu.new_notification("saved config: " .. name, 1)
	end)

	local btn_load = config_manage:create_element({ ["name"] = "load" }, {
		["button"] = { ["confirmation"] = false },
	})
	create_connection(btn_load["on_clicked"], function()
		local selected = config_list["selected"] and config_list["selected"]["name"]
		local name = selected or sanitize_name(flags["!config_name_input"])

		if not is_valid_name(name) or not isfile(configs_dir .. "/" .. name .. ".cfg") then
			menu.new_notification("config not found", 3)
			return
		end

		menu.load_config(name)
		menu.new_notification("loaded config: " .. name, 1)
	end)

	local btn_delete = config_manage:create_element({ ["name"] = "delete" }, {
		["button"] = { ["confirmation"] = true },
	})
	create_connection(btn_delete["on_clicked"], function()
		local selected = config_list["selected"] and config_list["selected"]["name"]
		local name = selected or sanitize_name(flags["!config_name_input"])
		local path = configs_dir .. "/" .. name .. ".cfg"

		if not is_valid_name(name) or not isfile(path) then
			menu.new_notification("config not found", 3)
			return
		end

		delfile(path)
		if menu["autoload"] == name then
			menu["autoload"] = nil
			syncing_autoload = true
			autoload_dropdown:set_dropdown({}, false, true)
			autoload_toggle:set_toggle(false)
			syncing_autoload = false
			save_data_file()
		end
		refresh_list()
		menu.new_notification("deleted config: " .. name, 1)
	end)

	refresh_list()

	if menu["autoload"] and isfile(configs_dir .. "/" .. menu["autoload"] .. ".cfg") then
		task.defer(function()
			pcall(function()
				menu.load_config(menu["autoload"])
			end)
			pcall(function()
				menu.new_notification("autoloaded config: " .. menu["autoload"], 1)
			end)
		end)
	end

	return {
		list = config_list,
		manage = config_manage,
		refresh = refresh_list,
	}
end

return config_manager
