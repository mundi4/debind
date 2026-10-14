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

--- `/debbench forget <name>` puts one feature back to its first state (`Bench.Forget`); with no
--- name it lists what can be forgotten. **There is no form that forgets everything**: the globals are
--- apart so that one feature can be emptied and the rest kept.
---
--- A rebuild is queued after, because a reload, which this stands in for, rebuilds too: a feature
--- Debind asks for a value (a period override) is otherwise still in force until something else
--- rebuilds.
Bench.AddCommand("forget", "put one feature's saved state back to its first state; with no name, list them", function(rest)
    local typed = strmatch(rest, "^(%S+)");
    local name = Bench.SavedName(typed);
    if (not name) then
        if (typed) then
            Bench.Print(format("nothing is saved under %q.", typed));
        end
        Bench.Print("saved: " .. table.concat(Bench.SavedNames(), ", "));
        return;
    end

    Bench.Forget(name);
    Bench.Refresh(name);
    if (Bench.debind) then
        Bench.debind.UpdateBindings(Bench.debind.Constants.REBUILD.EVERYTHING);
    end
    Bench.Print(format("%s is back to its first state.", name));
end);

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
