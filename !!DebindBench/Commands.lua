local _, Bench = ...;

--- `/debbench` opens and closes the window; `/debbench <name> ...` runs a subcommand a feature
--- registered with `AddCommand(name, help, run)`. `run` gets the rest of the line.
local commands = {};
local names = {};

function Bench.AddCommand(name, help, run)
    name = strlower(name);
    if (not commands[name]) then
        names[#names + 1] = name;
    end
    commands[name] = { help = help, run = run };
end

function Bench.Print(text)
    print("|cff33ff99Debind Bench|r " .. text);
end

local function PrintUsage()
    Bench.Print("/debbench: open or close the window");
    for i = 1, #names do
        Bench.Print("/debbench " .. names[i] .. ": " .. commands[names[i]].help);
    end
end

_G.SLASH_DEBBENCH1 = "/debbench";
SlashCmdList.DEBBENCH = function(line)
    local name, rest = strmatch(line or "", "^%s*(%S*)%s*(.-)%s*$");
    if (name == "") then
        Bench.ToggleWindow();
        return;
    end
    local command = commands[strlower(name)];
    if (command) then
        command.run(rest);
    else
        PrintUsage();
    end
end
