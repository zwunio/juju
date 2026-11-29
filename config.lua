local config_manager = {}

function config_manager.load(lib, target_group, tab_name)
	local menu              = lib["menu"]
	local flags             = lib["flags"]
	local create_connection = lib["create_connection"]
	local menu_references   = lib["menu_references"]

	local file_path = getgenv().custom_folder or "juju recode"
	local configs_dir = file_path .. "/configs"

	if not isfolder(file_path) then
		makefolder(file_path)
	end
	if not isfolder(configs_dir) then
		makefolder(configs_dir)
	end

	local config_list = target_group:create_panel_section(tab_name, "list", 1, false, true)
	menu_references["config_list"] = config_list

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
	end

	local config_manage = target_group:create_section(tab_name, "manage", 2)

	local config_name_box = config_manage:create_element({ ["name"] = "name" }, {
		["textbox"] = { ["flag"] = "!config_name_input", ["default"] = "" },
	})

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
		end
		refresh_list()
		menu.new_notification("deleted config: " .. name, 1)
	end)

	refresh_list()

	if menu["autoload"] and isfile(configs_dir .. "/" .. menu["autoload"] .. ".cfg") then
		task.defer(function()
			menu.load_config(menu["autoload"])
		end)
	end

	return {
		list = config_list,
		manage = config_manage,
		refresh = refresh_list,
	}
end

return config_manager
